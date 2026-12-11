import type { Appointment, Module, User } from "@prisma/client";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { prisma } from "./payments.js";

export const PROBLEMS = ["pago_sin_agua", "pantalla", "internet", "otro"] as const;
const ACCEPT_MINUTES = 20;

type Full = Appointment & {
  module: Module;
  owner: Pick<User, "businessName" | "businessNumber">;
  tech: Pick<User, "name" | "businessName" | "phone"> | null;
};
const include = {
  module: true,
  owner: { select: { businessName: true, businessNumber: true } },
  tech: { select: { name: true, businessName: true, phone: true } },
} as const;

async function pendingPayments(moduleId: string) {
  return prisma.payment.count({ where: { moduleId, status: "POR_RESOLVER", isTest: false } });
}

export async function appointmentDto(a: Full) {
  return {
    id: a.id,
    moduleId: a.moduleId,
    moduleName: a.module.location || a.module.name,
    businessName: a.owner.businessName,
    businessNumber: a.owner.businessNumber,
    problem: a.problem,
    details: a.details ?? "",
    windowStart: a.windowStart.toISOString(),
    windowEnd: a.windowEnd.toISOString(),
    status: a.status,
    createdAt: a.createdAt.toISOString(),
    assignedAt: a.assignedAt?.toISOString() ?? null,
    acceptedAt: a.acceptedAt?.toISOString() ?? null,
    acceptBy: a.acceptBy?.toISOString() ?? null,
    techName: a.tech ? a.tech.name || a.tech.businessName : null,
    techPhone: a.tech?.phone ?? null,
    pendingPayments: await pendingPayments(a.moduleId),
  };
}

/** Técnico con menos citas abiertas (reparto parejo; aún no hay zonas). */
async function freeTech(): Promise<string | null> {
  const techs = await prisma.user.findMany({
    where: { role: "TECH" },
    select: { id: true, appointmentsTech: { where: { status: { in: ["ASIGNADA", "ACEPTADA"] } }, select: { id: true } } },
  });
  if (techs.length === 0) return null;
  techs.sort((a, b) => a.appointmentsTech.length - b.appointmentsTech.length);
  return techs[0]!.id;
}

const createBody = z.object({
  moduleId: z.string().min(1).max(32),
  problem: z.enum(PROBLEMS),
  details: z.string().trim().max(300).optional(),
  windowStart: z.coerce.date(),
  windowEnd: z.coerce.date(),
  replaces: z.string().optional(),
});
const idParams = z.object({ id: z.string().min(1).max(40) });

export const ownerAppointments: FastifyPluginAsync = async (app) => {
  app.get("/appointments", async (req) => {
    const rows = await prisma.appointment.findMany({ where: { ownerId: req.user.sub }, include, orderBy: { createdAt: "desc" }, take: 30 });
    return Promise.all(rows.map(appointmentDto));
  });

  app.get("/appointments/:id", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const a = await prisma.appointment.findFirst({ where: { id, ownerId: req.user.sub }, include });
    if (!a) return reply.code(404).send({ error: "cita no encontrada" });
    return appointmentDto(a);
  });

  app.post("/appointments", async (req, reply) => {
    const b = createBody.parse(req.body);
    const uid = req.user.sub;
    const m = await prisma.module.findFirst({ where: { id: b.moduleId, ownerId: uid } });
    if (!m) return reply.code(404).send({ error: "módulo no encontrado" });
    if (b.windowEnd <= b.windowStart || b.windowStart.getTime() < Date.now() - 60_000) return reply.code(400).send({ error: "el horario no es válido" });
    const open = await prisma.appointment.findFirst({ where: { moduleId: m.id, status: { in: ["ASIGNADA", "ACEPTADA"] }, ...(b.replaces ? { id: { not: b.replaces } } : {}) } });
    if (open) return reply.code(409).send({ error: "este módulo ya tiene una cita abierta" });
    if (b.replaces) {
      await prisma.appointment.updateMany({ where: { id: b.replaces, ownerId: uid, status: { in: ["ASIGNADA", "ACEPTADA"] } }, data: { status: "CANCELADA" } });
    }
    const techId = await freeTech();
    const now = new Date();
    const a = await prisma.appointment.create({
      data: {
        moduleId: m.id,
        ownerId: uid,
        problem: b.problem,
        details: b.details || null,
        windowStart: b.windowStart,
        windowEnd: b.windowEnd,
        techId,
        assignedAt: techId ? now : null,
        acceptBy: techId ? new Date(now.getTime() + ACCEPT_MINUTES * 60_000) : null,
      },
      include,
    });
    return reply.code(201).send(await appointmentDto(a));
  });

  // El dueño confirma que ya se arregló.
  app.post("/appointments/:id/resolve", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const r = await prisma.appointment.updateMany({ where: { id, ownerId: req.user.sub, status: { in: ["ASIGNADA", "ACEPTADA"] } }, data: { status: "RESUELTA", resolvedAt: new Date() } });
    if (r.count === 0) return reply.code(404).send({ error: "cita no encontrada" });
    return appointmentDto(await prisma.appointment.findUniqueOrThrow({ where: { id }, include }));
  });
};

export const techAppointments: FastifyPluginAsync = async (app) => {
  app.get("/appointments", async (req) => {
    const rows = await prisma.appointment.findMany({
      where: { techId: req.user.sub, status: { in: ["ASIGNADA", "ACEPTADA"] } },
      include,
      orderBy: { windowStart: "asc" },
    });
    return Promise.all(rows.map(appointmentDto));
  });

  app.post("/appointments/:id/accept", async (req, reply) => {
    const { id } = idParams.parse(req.params);
    const r = await prisma.appointment.updateMany({ where: { id, techId: req.user.sub, status: "ASIGNADA" }, data: { status: "ACEPTADA", acceptedAt: new Date() } });
    if (r.count === 0) return reply.code(404).send({ error: "cita no encontrada" });
    return appointmentDto(await prisma.appointment.findUniqueOrThrow({ where: { id }, include }));
  });
};
