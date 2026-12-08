import type { FastifyPluginAsync } from "fastify";
import { Webhook } from "standardwebhooks";
import { handleBankUpdated } from "../bank.js";
import { config } from "../config.js";
import { handlePaymentReceived } from "../payments.js";

// Plugin encapsulado: solo aquí el JSON llega como texto crudo (necesario para la firma).
export const webhookRoutes: FastifyPluginAsync = async (app) => {
  app.addContentTypeParser("application/json", { parseAs: "string" }, (_req, body, done) => done(null, body));
  const wh = new Webhook(config.PEY_WEBHOOK_SECRET);

  app.post("/webhooks/pey", async (req, reply) => {
    let event: any;
    try {
      event = wh.verify(req.body as string, {
        "webhook-id": String(req.headers["webhook-id"] ?? ""),
        "webhook-timestamp": String(req.headers["webhook-timestamp"] ?? ""),
        "webhook-signature": String(req.headers["webhook-signature"] ?? ""),
      });
    } catch {
      return reply.code(401).send({ error: "firma inválida" });
    }
    // ASUNCIÓN: el evento puede venir como {type, data:{...}} o plano. Verificar con un webhook real.
    const data = event.data ?? event;
    if (event.type === "bank.account.updated") return { outcome: await handleBankUpdated(String(data.bankAccountId ?? "")) };
    if (event.type && event.type !== "codi.qr.payment_received") return { ignored: true };
    return { outcome: await handlePaymentReceived(data, { signed: true }) };
  });
};
