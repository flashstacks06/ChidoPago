import argon2 from "argon2";
import { randomInt } from "node:crypto";
import rateLimit from "@fastify/rate-limit";
import { Prisma } from "@prisma/client";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { prisma } from "../payments.js";

declare module "@fastify/jwt" {
  interface FastifyJWT {
    payload: { sub: string };
    user: { sub: string };
  }
}

const credentials = z.object({
  email: z.string().email().max(120).transform((e) => e.toLowerCase()),
  password: z.string().min(8).max(200),
});
const registerBody = credentials.extend({ businessName: z.string().min(1).max(40) });

// Hash falso para igualar el tiempo de respuesta cuando el correo no existe.
const dummyHash = await argon2.hash("no-existe-este-usuario");

export const authRoutes: FastifyPluginAsync = async (app) => {
  await app.register(rateLimit, { max: 10, timeWindow: "1 minute" });

  const session = (id: string, u: { email: string; businessName: string; businessNumber: string; role: "OWNER" | "TECH" }) => ({
    token: app.jwt.sign({ sub: id }),
    user: { email: u.email, businessName: u.businessName, businessNumber: u.businessNumber, role: u.role },
  });

  app.post("/register", async (req, reply) => {
    const b = registerBody.parse(req.body);
    const passwordHash = await argon2.hash(b.password);
    for (let i = 0; i < 5; i++) {
      const businessNumber = `CP-${randomInt(10000, 100000)}`;
      try {
        const u = await prisma.user.create({
          data: { email: b.email, passwordHash, businessName: b.businessName, businessNumber },
        });
        return reply.code(201).send(session(u.id, u));
      } catch (e) {
        if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") {
          const target = String((e.meta as any)?.target ?? "");
          if (target.includes("email")) return reply.code(409).send({ error: "correo ya registrado" });
          continue; // colisión de businessNumber: reintentar con otro
        }
        throw e;
      }
    }
    throw new Error("no se pudo generar número de negocio");
  });

  app.post("/login", async (req, reply) => {
    const b = credentials.parse(req.body);
    const u = await prisma.user.findUnique({ where: { email: b.email } });
    const ok = await argon2.verify(u?.passwordHash ?? dummyHash, b.password);
    if (!u || !ok) return reply.code(401).send({ error: "correo o contraseña incorrectos" });
    return session(u.id, u);
  });
};
