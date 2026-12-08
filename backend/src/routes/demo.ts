import rateLimit from "@fastify/rate-limit";
import type { FastifyPluginAsync } from "fastify";
import { createReadStream } from "node:fs";
import { readFile, stat } from "node:fs/promises";
import QRCode from "qrcode";
import { config } from "../config.js";
import { publicPaymentDto } from "../dto.js";
import { demoLog, demoSamples } from "../eventlog.js";
import { prisma } from "../payments.js";

const page = readFile(new URL("../../public/demo.html", import.meta.url), "utf8");

// APK de la app para Android (no va en git; se copia a public/ antes de desplegar).
const apk = new URL("../../public/chidopago.apk", import.meta.url);

// Página pública. Solo lectura y solo del módulo DEMO_MODULE_ID.
export const demoRoutes: FastifyPluginAsync = async (app) => {
  await app.register(rateLimit, { max: 60, timeWindow: "1 minute" });

  app.get("/", async (_req, reply) => {
    reply.header("Cache-Control", "no-cache").type("text/html; charset=utf-8");
    return page;
  });

  app.get("/chidopago.apk", { config: { rateLimit: { max: 10, timeWindow: "1 minute" } } }, async (_req, reply) => {
    const info = await stat(apk).catch(() => null);
    if (!info) return reply.code(404).send({ error: "la app no está disponible por ahora" });
    reply.header("Content-Length", info.size).header("Content-Disposition", 'attachment; filename="chidopago.apk"');
    return reply.type("application/vnd.android.package-archive").send(createReadStream(apk));
  });

  // El registro vive ahora en la página principal.
  app.get("/logs", async (_req, reply) => reply.redirect("/demo#registro"));

  app.get("/logs.json", async (_req, reply) => {
    reply.header("Cache-Control", "no-store");
    return { events: demoLog(), samples: demoSamples() };
  });

  app.get("/state", async (_req, reply) => {
    const id = config.DEMO_MODULE_ID;
    const mod = id ? await prisma.module.findUnique({ where: { id } }) : null;
    if (!mod) return reply.code(404).send({ error: "demo no disponible" });
    const payments = await prisma.payment.findMany({
      where: { moduleId: mod.id },
      orderBy: { folio: "desc" },
      take: 10,
      select: { folio: true, amount: true, status: true, datePaid: true, createdAt: true, deliveredAt: true, isTest: true },
    });
    const qrSvg = mod.active && mod.qrString
      ? await QRCode.toString(mod.qrString, { type: "svg", margin: 1, errorCorrectionLevel: "L" })
      : null;
    reply.header("Cache-Control", "no-store");
    return {
      module: { name: mod.name, tagline: mod.tagline, accent: mod.accent, online: mod.online, minPesos: mod.minPesos, maxPesos: mod.maxPesos, qrSvg },
      payments: payments.map(publicPaymentDto),
      youtubeId: config.DEMO_YOUTUBE_ID ?? null,
      videoUrl: config.DEMO_VIDEO_URL ?? null,
    };
  });
};
