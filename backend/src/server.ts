import cors from "@fastify/cors";
import jwt from "@fastify/jwt";
import Fastify from "fastify";
import { z } from "zod";
import { config } from "./config.js";
import { handleDeliveryResult, prisma, retryPendingCredits, sweepUnconfirmed } from "./payments.js";
import { retireModule } from "./provision.js";
import { reconcileAll } from "./reconcile.js";
import { onModuleDiag, onModuleResult, onModuleState, startHeartbeat } from "./mqtt.js";
import { addSample, logDemo } from "./eventlog.js";
import { emitToDemo, emitToOwner, initRealtime } from "./realtime.js";
import { adminRoutes } from "./routes/admin.js";
import { authRoutes } from "./routes/auth.js";
import { demoRoutes } from "./routes/demo.js";
import { meRoutes } from "./routes/me.js";
import { provisionRoutes } from "./routes/provision.js";
import { techRoutes } from "./routes/tech.js";
import { webhookRoutes } from "./routes/webhook.js";

// Detrás de Caddy: sin trustProxy todas las peticiones parecen de la misma IP y comparten el límite.
const app = Fastify({ logger: true, trustProxy: "loopback, uniquelocal" });
const origins = config.CORS_ORIGINS.split(",").map((s) => s.trim()).filter(Boolean);

// Debe registrarse ANTES de las rutas: los plugins heredan el manejador al crearse.
app.setErrorHandler((err, _req, reply) => {
  if (err instanceof z.ZodError) return reply.code(400).send({ error: err.flatten() });
  if ((err as any).statusCode && (err as any).statusCode < 500) return reply.send(err);
  app.log.error(err);
  reply.code(500).send({ error: "error interno" });
});

await app.register(cors, { origin: origins });
await app.register(jwt, { secret: config.JWT_SECRET, sign: { expiresIn: "30d" } });

app.get("/health", async () => ({ ok: true }));
await app.register(webhookRoutes);
await app.register(authRoutes, { prefix: "/auth" });
await app.register(meRoutes, { prefix: "/me" });
await app.register(techRoutes, { prefix: "/tech" });
await app.register(provisionRoutes, { prefix: "/provision" });
await app.register(adminRoutes, { prefix: "/admin" });
await app.register(demoRoutes, { prefix: "/demo" });

initRealtime(
  app.server,
  (token) => {
    try {
      return (app.jwt.verify(token) as { sub: string }).sub;
    } catch {
      return null;
    }
  },
  origins,
);

let lastOnline: boolean | undefined; // del módulo de demo: el estado retained se repite al reconectar
// Estado en línea del módulo: payload "online" | "offline" en chidopago/<id>/estado (LWT).
onModuleState(async (id, online) => {
  try {
    const statusAt = new Date();
    const r = await prisma.module.updateMany({ where: { id }, data: { online, statusAt } });
    if (r.count === 0) return;
    if (online) await retireModule(id, true, app.log); // desvinculado mientras estaba apagado
    const m = await prisma.module.findUnique({ where: { id }, select: { ownerId: true } });
    emitToOwner(m?.ownerId, "module", { id, online, statusAt: statusAt.toISOString() });
    emitToDemo(id, "module", { online });
    if (id === config.DEMO_MODULE_ID && online !== lastOnline) {
      lastOnline = online;
      logDemo(id, { source: "modulo", level: online ? "ok" : "warn", message: online ? "Módulo en línea" : "Módulo sin conexión" });
    }
  } catch (e) {
    app.log.error(e, "no se pudo guardar el estado del módulo");
  }
});

onModuleDiag(addSample);
onModuleResult((id, r) => {
  handleDeliveryResult(id, r).catch((e) => app.log.error(e, "no se pudo guardar el resultado de entrega"));
});

// Tras un reinicio el registro está vacío: se rellena con los últimos pagos guardados.
if (config.DEMO_MODULE_ID) {
  const id = config.DEMO_MODULE_ID;
  const last = await prisma.payment
    .findMany({ where: { moduleId: id }, orderBy: { folio: "desc" }, take: 10 })
    .catch((e) => (app.log.error(e, "sin historial para la demo"), []));
  for (const p of last.reverse()) {
    const done = p.status === "ENTREGADA" || p.status === "ENTREGADA_MANUAL";
    logDemo(id, {
      source: "servidor",
      level: done ? "ok" : "info",
      message: `${p.isTest ? "Crédito de prueba del técnico" : "Pago"} de $${Number(p.amount).toFixed(2)} · ${p.status.toLowerCase().replace(/_/g, " ")}`,
      folio: p.folio,
      at: p.createdAt,
      history: true,
    });
  }
}

setInterval(() => {
  retryPendingCredits().catch((e) => app.log.error(e, "reintento falló"));
  sweepUnconfirmed().catch((e) => app.log.error(e, "no se pudo revisar lo no confirmado"));
}, 15_000).unref();

if (config.RECONCILE_SECONDS > 0) {
  setInterval(() => {
    reconcileAll().catch((e) => app.log.error(e, "no se pudo conciliar con pey"));
  }, config.RECONCILE_SECONDS * 1000).unref();
}

await app.listen({ port: config.PORT, host: "0.0.0.0" });
startHeartbeat(() => prisma.$queryRaw`SELECT 1`);
