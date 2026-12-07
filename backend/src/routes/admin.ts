import { Prisma } from "@prisma/client";
import argon2 from "argon2";
import { randomBytes, randomInt, timingSafeEqual } from "node:crypto";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { config } from "../config.js";
import { prisma } from "../payments.js";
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
