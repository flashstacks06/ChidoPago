import rateLimit from "@fastify/rate-limit";
import type { Module } from "@prisma/client";
import { randomBytes } from "node:crypto";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { config } from "../config.js";
import { displayBody } from "../display.js";
import { moduleDto, publicPaymentDto } from "../dto.js";
import { createModuleSchema, createModuleWithQr } from "../modules.js";
import { techAppointments } from "../appointments.js";
import { moduleConfigMsg, publishConfig } from "../mqtt.js";
import { deliverCredit, prisma } from "../payments.js";
import { createEnrollment, retireModule } from "../provision.js";
import { emitToDemo, emitToOwner } from "../realtime.js";

// Mismos límites que el firmware (coin_settings.h): él descarta lo que quede fuera.
const COIN_MIN_MS = 20;
const COIN_MAX_MS = 1000;

const idParams = z.object({ id: z.string().min(1).max(32) });
const testBody = z.object({ pesos: z.number().int().min(1).max(500) });
const coinBody = z.object({
  onMs: z.number().int().min(COIN_MIN_MS).max(COIN_MAX_MS),
  offMs: z.number().int().min(COIN_MIN_MS).max(COIN_MAX_MS),
  nc: z.boolean(),
});

type WithOwner = Module & { owner: { businessNumber: string; businessName: string } | null };
const withOwner = { owner: { select: { businessNumber: true, businessName: true } } } as const;

function techModuleDto(m: WithOwner) {
  return {
    ...moduleDto(m),
    businessNumber: m.owner?.businessNumber ?? null,
    businessName: m.owner?.businessName ?? null,
    configVersion: m.configVersion,
    pulseOnMs: m.pulseOnMs,
    pulseOffMs: m.pulseOffMs,
    coinNc: m.coinNc,
    logo: m.logo,
    accent: m.accent,
    tagline: m.tagline,
    darkAuto: m.darkAuto,
    darkFrom: m.darkFrom,
    darkTo: m.darkTo,
  };
}

// Cuentas de técnico (role TECH). Cualquier técnico puede operar cualquier módulo: no hay asignación.
export const techRoutes: FastifyPluginAsync = async (app) => {
  await app.register(rateLimit, { max: 60, timeWindow: "1 minute" });

  app.addHook("onRequest", async (req, reply) => {
    try {
      await req.jwtVerify();
    } catch {
      return reply.code(401).send({ error: "no autorizado" });
    }
    const u = await prisma.user.findUnique({ where: { id: req.user.sub }, select: { role: true } });
    if (u?.role !== "TECH") return reply.code(403).send({ error: "solo para técnicos" });
  });

  // Vincular un módulo de fábrica a un negocio: devuelve el pase que la app le escribe al módulo por BLE.
  const claimBody = z.object({ deviceUid: z.string().regex(/^[0-9a-f]{12}$/), businessNumber: z.string().regex(/^CP-\d{5}$/) });
  await app.register(techAppointments);

  app.post("/modules/claim", { config: { rateLimit: { max: 10, timeWindow: "1 minute" } } }, async (req, reply) => {
    const b = claimBody.parse(req.body);
    const r = await createEnrollment(req.user.sub, b.deviceUid, b.businessNumber, req.log);
    if (!r.ok) return reply.code(r.status).send({ error: r.error });
    req.log.info({ by: req.user.sub, deviceUid: b.deviceUid, business: b.businessNumber }, "pase de vinculación");
    return reply.code(201).send({ token: r.token, expiresAt: r.expiresAt });
  });

  app.get("/modules", async () => {
    const mods = await prisma.module.findMany({ orderBy: { createdAt: "asc" }, include: withOwner });
    return mods.map(techModuleDto);
  });

  // Alta de un módulo nuevo (el módulo ya viene flasheado con su id y su secreto MQTT). Crea un QR real en pey,
  // por eso el límite es bajo.
  app.post("/modules", { config: { rateLimit: { max: 10, timeWindow: "1 minute" } } }, async (req, reply) => {
    const input = createModuleSchema.parse(req.body);
    // Sin negocio, el QR cobraría en la cuenta de ChidoPago: eso solo se permite desde /admin.
    if (!input.businessNumber) return reply.code(400).send({ error: "falta el número de negocio del cliente" });
    const r = await createModuleWithQr(input, req.log);
    if (!r.ok) return reply.code(r.status).send({ error: r.error });
    req.log.info({ by: req.user.sub, module: r.module.id, business: r.module.owner?.businessNumber ?? null }, "alta de módulo");
    return reply.code(201).send({ ...techModuleDto(r.module), configPublished: r.configPublished });
  });

  // Desvincular: el QR deja de acreditar, el módulo recibe el aviso y pierde su clave. El historial se conserva y solo un
  // técnico con el módulo en la mano puede vincularlo otra vez.
  app.post("/modules/:id/unlink", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const mod = await prisma.module.findUnique({ where: { id } });
    if (!mod) return reply.code(404).send({ error: "módulo no encontrado" });
    // Los de credenciales fijas (sin deviceUid) no se podrían volver a vincular desde la app.
    if (!mod.deviceUid) return reply.code(409).send({ error: "este módulo tiene credenciales fijas; no se puede desvincular desde la app" });
    if (!config.MOSQUITTO_PASSWD_FILE) return reply.code(503).send({ error: "desvincular no está disponible" });
    await prisma.module.update({ where: { id }, data: { active: false, qrString: null, online: false, configVersion: { increment: 1 } } });
    // Si falla el aviso, se reintenta cuando el módulo vuelva a conectarse (server.ts).
    await retireModule(id, mod.online, req.log).catch((e) => req.log.error(e, "no se pudo avisar al módulo desvinculado"));
    req.log.info({ by: req.user.sub, module: id }, "módulo desvinculado");
    emitToOwner(mod.ownerId, "module", { id, active: false });
    return { id, active: false };
  });

  // Cobro de prueba: pasa por el mismo camino que un pago real (crédito por MQTT, pulsos, resultado)
  // pero no toca pey. Queda marcado isTest: no cuenta en las cifras del dueño.
  app.post("/modules/:id/test-charge", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const { pesos } = testBody.parse(req.body);
    const mod = await prisma.module.findUnique({ where: { id } });
    if (!mod) return reply.code(404).send({ error: "módulo no encontrado" });
    if (!mod.active) return reply.code(409).send({ error: "el módulo está desvinculado" });
    // Con el módulo apagado el crédito se encolaría y saldría días después, al volver la luz.
    if (!mod.online) return reply.code(409).send({ error: "el módulo no está en línea" });
    if (pesos < mod.minPesos || pesos > mod.maxPesos) {
      return reply.code(400).send({ error: `el monto debe estar entre $${mod.minPesos} y $${mod.maxPesos}` });
    }
    const payment = await prisma.payment.create({
      data: {
        transactionId: `prueba-${randomBytes(6).toString("hex")}`,
        moduleId: mod.id,
        amount: pesos,
        creditPesos: pesos,
        status: "PAGADA",
        reason: "cobro de prueba",
        isTest: true,
        datePaid: new Date(),
        raw: { test: true, by: req.user.sub },
      },
    });
    req.log.info({ by: req.user.sub, module: mod.id, pesos, folio: payment.folio }, "cobro de prueba");
    emitToDemo(mod.id, "payment", publicPaymentDto(payment));
    const delivered = await deliverCredit(payment);
    // Si MQTT falla queda PAGADA y el reintento periódico lo recoge.
    return reply.code(201).send({ folio: payment.folio, pesos, status: delivered ? "ACREDITADA" : "PAGADA" });
  });

  // Pantalla del módulo (logo, color, subtítulo): igual que el monedero, se guarda, sube la versión y se publica.
  app.put("/modules/:id/display", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const b = displayBody.parse(req.body);
    const exists = await prisma.module.findUnique({ where: { id }, select: { id: true } });
    if (!exists) return reply.code(404).send({ error: "módulo no encontrado" });
    const mod = await prisma.module.update({
      where: { id },
      data: { logo: b.logo, accent: b.accent.toUpperCase(), tagline: b.tagline || null, darkAuto: b.darkAuto, darkFrom: b.darkFrom, darkTo: b.darkTo, configVersion: { increment: 1 } },
      include: withOwner,
    });
    req.log.info({ by: req.user.sub, module: id, accent: mod.accent, hasLogo: !!mod.logo, configVersion: mod.configVersion }, "pantalla del módulo");
    const configPublished = await publishConfig(mod.id, moduleConfigMsg(mod)).then(
      () => true,
      (e) => {
        req.log.error(e, "no se pudo publicar la config");
        return false;
      },
    );
    return { ...techModuleDto(mod), configPublished };
  });

  // Ajustes del monedero por internet: se guardan, suben la versión y se publican en el config retained.
  // El módulo los aplica al recibirlos (o al reconectar si estaba sin internet).
  app.put("/modules/:id/coin", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const b = coinBody.parse(req.body);
    const exists = await prisma.module.findUnique({ where: { id }, select: { id: true } });
    if (!exists) return reply.code(404).send({ error: "módulo no encontrado" });
    const mod = await prisma.module.update({
      where: { id },
      data: { pulseOnMs: b.onMs, pulseOffMs: b.offMs, coinNc: b.nc, configVersion: { increment: 1 } },
      include: withOwner,
    });
    req.log.info({ by: req.user.sub, module: id, ...b, configVersion: mod.configVersion }, "ajustes del monedero");
    const configPublished = await publishConfig(mod.id, moduleConfigMsg(mod)).then(
      () => true,
      (e) => {
        req.log.error(e, "no se pudo publicar la config");
        return false;
      },
    );
    return { ...techModuleDto(mod), configPublished };
  });
};
