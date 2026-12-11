import { bankBody, bankDto, refreshBank, registerBank } from "../bank.js";
import rateLimit from "@fastify/rate-limit";
import { displayBody } from "../display.js";
import { moduleConfigMsg, publishConfig } from "../mqtt.js";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { dayReferences, hourCdmx, moduleDto, paymentDto, startOfTodayCdmx } from "../dto.js";
import { ownerAppointments } from "../appointments.js";
import { prisma } from "../payments.js";
import { emitToOwner } from "../realtime.js";

// Todas las consultas se filtran por el dueño del JWT (nunca por un id que mande el cliente).
const profileDto = (u: { email: string; name: string | null; businessName: string; businessNumber: string; role: string }) => ({
  email: u.email,
  name: u.name ?? "",
  businessName: u.businessName,
  businessNumber: u.businessNumber,
  role: u.role,
});

export const meRoutes: FastifyPluginAsync = async (app) => {
  // Sin límite general: solo lo usa la ruta que llama a pey para registrar una cuenta.
  await app.register(rateLimit, { global: false });

  app.addHook("onRequest", async (req, reply) => {
    try {
      await req.jwtVerify();
    } catch {
      return reply.code(401).send({ error: "no autorizado" });
    }
  });

  await app.register(ownerAppointments);

  // Quién es: la app decide con el rol qué pantallas muestra (dueño o técnico).
  app.get("/profile", async (req) => {
    const u = await prisma.user.findUniqueOrThrow({ where: { id: req.user.sub } });
    return profileDto(u);
  });

  const nameBody = z.object({ name: z.string().trim().min(1).max(40) });
  app.put("/profile", async (req) => {
    const { name } = nameBody.parse(req.body);
    return profileDto(await prisma.user.update({ where: { id: req.user.sub }, data: { name } }));
  });

  // Cuenta de banco del negocio y cómo va su registro en pey.
  app.get("/bank", async (req) => {
    const u = await prisma.user.findUniqueOrThrow({ where: { id: req.user.sub } });
    return bankDto(await refreshBank(u, req.log));
  });

  app.post("/bank", { config: { rateLimit: { max: 5, timeWindow: "1 hour" } } }, async (req, reply) => {
    const r = await registerBank(req.user.sub, bankBody.parse(req.body), req.log);
    if (!r.ok) return reply.code(r.status).send({ error: r.error });
    return reply.code(201).send(bankDto(r.user));
  });

  app.get("/today", async (req) => {
    const uid = req.user.sub;
    const user = await prisma.user.findUniqueOrThrow({ where: { id: uid } });
    const start = startOfTodayCdmx();
    const [agg, toResolve, past] = await Promise.all([
      prisma.payment.aggregate({
        where: { module: { ownerId: uid }, isTest: false, datePaid: { gte: startOfTodayCdmx() }, status: { not: "REEMBOLSADA" } },
        _sum: { amount: true },
        _count: true,
      }),
      prisma.payment.count({ where: { module: { ownerId: uid }, status: "POR_RESOLVER" } }),
      prisma.payment.findMany({
        where: { module: { ownerId: uid }, isTest: false, status: { not: "REEMBOLSADA" }, datePaid: { gte: new Date(start.getTime() - 30 * 24 * 60 * 60 * 1000), lt: start } },
        select: { datePaid: true, amount: true },
      }),
    ]);
    const total = Number(agg._sum.amount ?? 0);
    const { yesterday, best30 } = dayReferences(past);
    return {
      business: user.businessName,
      businessNumber: user.businessNumber,
      // Se actualiza en segundo plano; si cambia, la app recibe el evento "bank" y recarga.
      bankStatus: (void refreshBank(user, req.log), bankDto(user).status),
      total,
      count: agg._count,
      average: agg._count ? Math.round((total / agg._count) * 100) / 100 : 0,
      toResolve,
      yesterday,
      best30,
    };
  });

  app.get("/modules", async (req) => {
    const uid = req.user.sub;
    const mods = await prisma.module.findMany({ where: { ownerId: uid }, orderBy: { createdAt: "asc" } });
    const where = { module: { ownerId: uid }, isTest: false, status: { not: "REEMBOLSADA" as const } };
    const [today, last] = await Promise.all([
      prisma.payment.groupBy({
        by: ["moduleId"],
        where: { ...where, datePaid: { gte: startOfTodayCdmx() } },
        _sum: { amount: true },
        _count: true,
      }),
      prisma.payment.groupBy({ by: ["moduleId"], where, _max: { datePaid: true } }),
    ]);
    const todayBy = new Map(today.map((r) => [r.moduleId, { total: Number(r._sum.amount ?? 0), count: r._count }]));
    const lastBy = new Map(last.map((r) => [r.moduleId, r._max.datePaid]));
    return mods.map((m) => moduleDto(m, todayBy.get(m.id), lastBy.get(m.id)));
  });

  app.get("/modules/:id", async (req, reply) => {
    const { id } = z.object({ id: z.string() }).parse(req.params);
    const m = await prisma.module.findFirst({ where: { id, ownerId: req.user.sub } });
    if (!m) return reply.code(404).send({ error: "módulo no encontrado" });
    const payments = await prisma.payment.findMany({
      where: { moduleId: id, isTest: false, datePaid: { gte: startOfTodayCdmx() }, status: { not: "REEMBOLSADA" } },
      select: { amount: true, datePaid: true },
    });
    const total = payments.reduce((s, p) => s + Number(p.amount), 0);
    // 8 barras: horas 7..14 (hora de CDMX), normalizadas a 0..1.
    const counts = Array.from({ length: 8 }, (_, i) => payments.filter((p) => hourCdmx(p.datePaid) === 7 + i).length);
    const max = Math.max(1, ...counts);
    const lastPayment = await prisma.payment.findFirst({ where: { moduleId: id, isTest: false }, orderBy: { datePaid: "desc" }, select: { datePaid: true } });
    return {
      ...moduleDto(m, { total, count: payments.length }, lastPayment?.datePaid),
      qrActive: m.active && !!m.peyQrId,
      qrString: m.active ? m.qrString : null,
      concept: m.name,
      logo: m.logo,
      accent: m.accent,
      tagline: m.tagline,
      darkAuto: m.darkAuto,
      darkFrom: m.darkFrom,
      darkTo: m.darkTo,
      hourly: counts.map((c) => c / max),
    };
  });

  const idParams = z.object({ id: z.string().min(1).max(32) });
  const mine = async (id: string, uid: string) => prisma.module.findFirst({ where: { id, ownerId: uid }, select: { id: true } });

  // El dueño le pone nombre de ubicación a su módulo (vacío = quitarlo).
  const locationBody = z.object({ location: z.string().trim().max(30) });
  app.put("/modules/:id/location", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const { location } = locationBody.parse(req.body);
    if (!(await mine(id, req.user.sub))) return reply.code(404).send({ error: "módulo no encontrado" });
    await prisma.module.update({ where: { id }, data: { location: location || null } });
    return { location };
  });

  // El dueño cambia logo, color, subtítulo y modo oscuro de SU módulo; se publica como la del técnico.
  app.put("/modules/:id/display", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const b = displayBody.parse(req.body);
    if (!(await mine(id, req.user.sub))) return reply.code(404).send({ error: "módulo no encontrado" });
    const mod = await prisma.module.update({
      where: { id },
      data: { logo: b.logo, accent: b.accent.toUpperCase(), tagline: b.tagline || null, darkAuto: b.darkAuto, darkFrom: b.darkFrom, darkTo: b.darkTo, configVersion: { increment: 1 } },
    });
    req.log.info({ by: req.user.sub, module: id, configVersion: mod.configVersion }, "pantalla cambiada por el dueño");
    const configPublished = await publishConfig(mod.id, moduleConfigMsg(mod)).then(
      () => true,
      (e) => {
        req.log.error(e, "no se pudo publicar la config");
        return false;
      },
    );
    return { logo: mod.logo, accent: mod.accent, tagline: mod.tagline, darkAuto: mod.darkAuto, darkFrom: mod.darkFrom, darkTo: mod.darkTo, configPublished };
  });

  const listQuery = z.object({
    module: z.string().optional(),
    status: z.enum(["PAGADA", "ACREDITADA", "ENTREGADA", "POR_RESOLVER", "REEMBOLSADA", "ENTREGADA_MANUAL"]).optional(),
    before: z.coerce.number().int().positive().optional(), // folio: paginación por cursor
    limit: z.coerce.number().int().min(1).max(100).default(50),
  });

  app.get("/payments", async (req) => {
    const q = listQuery.parse(req.query);
    const rows = await prisma.payment.findMany({
      where: {
        module: { ownerId: req.user.sub },
        isTest: false,
        ...(q.module && { moduleId: q.module }),
        ...(q.status && { status: q.status }),
        ...(q.before && { folio: { lt: q.before } }),
      },
      orderBy: { folio: "desc" },
      take: q.limit + 1,
      include: { module: { select: { name: true, location: true } } },
    });
    const page = rows.slice(0, q.limit);
    return {
      items: page.map((p) => paymentDto(p, p.module.location || p.module.name)),
      nextBefore: rows.length > q.limit ? page[page.length - 1].folio : null,
    };
  });

  const folioParams = z.object({ folio: z.coerce.number().int().positive() });

  // Detalle de un pago del dueño (la línea de tiempo de la pantalla "Por resolver").
  app.get("/payments/:folio", async (req, reply) => {
    const { folio } = folioParams.parse(req.params);
    const p = await prisma.payment.findFirst({
      where: { folio, isTest: false, module: { ownerId: req.user.sub } },
      include: { module: { select: { name: true, location: true, minPesos: true, maxPesos: true } } },
    });
    if (!p) return reply.code(404).send({ error: "pago no encontrado" });
    return {
      ...paymentDto(p, p.module.location || p.module.name),
      transactionId: p.transactionId,
      receivedAt: p.createdAt.toISOString(),
      deliveredAt: p.deliveredAt?.toISOString() ?? null,
      minPesos: p.module.minPesos,
      maxPesos: p.module.maxPesos,
    };
  });

  // El dueño cierra un pago "por resolver": ya le dio su agua (ENTREGADA_MANUAL) o ya hizo
  // el reembolso por SPEI (REEMBOLSADA). pey no tiene API de reembolsos: esto solo lo registra.
  const resolveBody = z.object({ action: z.enum(["entregado", "reembolsado"]) });
  const TARGET = { entregado: "ENTREGADA_MANUAL", reembolsado: "REEMBOLSADA" } as const;

  app.post("/payments/:folio/resolve", async (req, reply) => {
    const { folio } = folioParams.parse(req.params);
    const { action } = resolveBody.parse(req.body);
    const target = TARGET[action];
    const where = { folio, isTest: false, module: { ownerId: req.user.sub } };

    const res = await prisma.payment.updateMany({ where: { ...where, status: "POR_RESOLVER" }, data: { status: target } });
    const p = await prisma.payment.findFirst({ where, include: { module: { select: { name: true, location: true } } } });
    if (!p) return reply.code(404).send({ error: "pago no encontrado" });
    // Si ya estaba resuelto de la misma forma, repetir la petición no falla (idempotente).
    if (res.count === 0 && p.status !== target) {
      return reply.code(409).send({ error: "este pago ya no está por resolver" });
    }
    if (res.count > 0) emitToOwner(req.user.sub, "payment", paymentDto(p, p.module.location || p.module.name));
    return paymentDto(p, p.module.location || p.module.name);
  });
};
