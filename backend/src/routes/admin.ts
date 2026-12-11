import { Prisma } from "@prisma/client";
import argon2 from "argon2";
import { randomBytes, randomInt, timingSafeEqual } from "node:crypto";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { config } from "../config.js";
import { prisma } from "../payments.js";
import { bankReady, NOT_READY, refreshBank } from "../bank.js";
import { moduleConfigMsg, publishConfig } from "../mqtt.js";
import { createFixedQr, getBankAccount, KEY_ACCOUNT } from "../pey.js";
import { createModuleSchema, createModuleWithQr } from "../modules.js";

function validToken(header: string | undefined): boolean {
  const a = Buffer.from(header ?? "");
  const b = Buffer.from(`Bearer ${config.ADMIN_TOKEN}`);
  return a.length === b.length && timingSafeEqual(a, b);
}

export const adminRoutes: FastifyPluginAsync = async (app) => {
  app.addHook("onRequest", async (req, reply) => {
    if (!validToken(req.headers.authorization)) return reply.code(401).send({ error: "no autorizado" });
  });

  // Crea el módulo y su QR fijo en pey. Con businessNumber, aparece solo en la app del dueño.
  app.post("/modules", async (req, reply) => {
    const r = await createModuleWithQr(createModuleSchema.parse(req.body), req.log);
    if (!r.ok) return reply.code(r.status).send({ error: r.error });
    const { owner: _owner, ...mod } = r.module;
    return reply.code(201).send({ ...mod, configPublished: r.configPublished });
  });

  // QR nuevo para un módulo que ya existe, en la cuenta que hoy le toca: la de su dueño o, sin dueño, la de ChidoPago.
  // Sirve al pasar de la cuenta de pruebas a la real: el QR viejo sigue cobrando a la cuenta con la que se creó.
  // pey no deja borrar QRs: el viejo queda vivo, pero sus pagos ya no se acreditan (ningún módulo tiene ese id).
  app.post("/modules/:id/qr", async (req, reply) => {
    const { id } = z.object({ id: z.string().min(1).max(32) }).parse(req.params);
    const mod = await prisma.module.findUnique({ where: { id }, include: { owner: true } });
    if (!mod) return reply.code(404).send({ error: "módulo no existe" });
    let bankAccountId = config.PEY_BANK_ACCOUNT_ID;
    if (mod.owner) {
      const owner = await refreshBank(mod.owner, req.log);
      if (!bankReady(owner)) return reply.code(409).send({ error: NOT_READY });
      bankAccountId = owner.bankAccountId!;
    }
    let qr;
    try {
      qr = await createFixedQr(mod.name, bankAccountId);
    } catch (e) {
      req.log.error(e, "no se pudo crear el QR en pey");
      return reply.code(502).send({ error: "no se pudo crear el QR en pey; intenta de nuevo" });
    }
    const updated = await prisma.module.update({
      where: { id },
      data: { peyQrId: qr.id, qrString: qr.qrString, configVersion: { increment: 1 } },
    });
    const configPublished = await publishConfig(updated.id, moduleConfigMsg(updated)).then(
      () => true,
      (e) => {
        req.log.error(e, "no se pudo publicar la config");
        return false;
      },
    );
    req.log.info({ module: id }, "QR del módulo renovado");
    return { id, configPublished };
  });

  // Asigna a un negocio una cuenta que ya existe en pey. Sin `bankAccountId` usa la de ChidoPago
  // (PEY_BANK_ACCOUNT_ID, o la ligada a la API key): es para el negocio de la demo, que se creó antes de pedir cuenta.
  const assignBank = z.object({ businessNumber: z.string().regex(/^CP-\d{5}$/), bankAccountId: z.string().min(1).max(40).optional() });
  app.post("/bank-account", async (req, reply) => {
    const b = assignBank.parse(req.body);
    const owner = await prisma.user.findUnique({ where: { businessNumber: b.businessNumber } });
    if (!owner || owner.role !== "OWNER") return reply.code(404).send({ error: "número de negocio no existe" });
    const own = config.PEY_BANK_ACCOUNT_ID ?? KEY_ACCOUNT;
    const id = b.bankAccountId ?? own;
    // La cuenta propia puede venir del portal de pey y no verse por la API: se da por activa.
    const status = id === own ? "ACTIVE" : (await getBankAccount(id)).codiStatus;
    await prisma.user.update({ where: { id: owner.id }, data: { bankAccountId: id, bankStatus: status, bankError: null, bankHolder: null, clabeLast4: null } });
    return { businessNumber: b.businessNumber, status };
  });

  // Crea una cuenta de técnico con contraseña aleatoria. La contraseña se devuelve UNA vez: no se guarda en claro.
  // Solo se alcanza por el túnel SSH (como el resto de /admin).
  const createTech = z.object({ email: z.string().email().max(120).transform((e) => e.toLowerCase()) });
  app.post("/technicians", async (req, reply) => {
    const { email } = createTech.parse(req.body);
    const password = randomBytes(12).toString("base64url");
    const passwordHash = await argon2.hash(password);
    for (let i = 0; i < 5; i++) {
      try {
        const u = await prisma.user.create({
          data: { email, passwordHash, role: "TECH", businessName: "Técnico ChidoPago", businessNumber: `TC-${randomInt(10000, 100000)}` },
        });
        return reply.code(201).send({ email: u.email, password });
      } catch (e) {
        if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") {
          const target = JSON.stringify(e.meta?.target ?? "");
          if (target.includes("email")) return reply.code(409).send({ error: "correo ya registrado" });
          continue; // colisión del número: reintentar
        }
        throw e;
      }
    }
    throw new Error("no se pudo generar el número del técnico");
  });
};
