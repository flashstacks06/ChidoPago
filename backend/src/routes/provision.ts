import rateLimit from "@fastify/rate-limit";
import type { FastifyPluginAsync } from "fastify";
import { z } from "zod";
import { redeemEnrollment } from "../provision.js";

// Sin sesión: lo llama el módulo (no tiene cuenta). Se protege con el pase de un solo uso que le dio un técnico por BLE.
const body = z.object({ deviceUid: z.string().regex(/^[0-9a-f]{12}$/), token: z.string().min(20).max(64) });

export const provisionRoutes: FastifyPluginAsync = async (app) => {
  await app.register(rateLimit, { max: 10, timeWindow: "1 minute" });
  app.post("/redeem", async (req, reply) => {
    const b = body.parse(req.body);
    const r = await redeemEnrollment(b.deviceUid, b.token, req.log);
    if (!r.ok) return reply.code(r.status).send({ error: r.error });
    return { id: r.id, secret: r.secret };
  });
};
