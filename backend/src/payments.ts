import { Prisma, PrismaClient } from "@prisma/client";
import { z } from "zod";
import { paymentDto, publicPaymentDto } from "./dto.js";
import { logDemo, mask, notePublished } from "./eventlog.js";
import { publishCredit, publishEvent } from "./mqtt.js";
import { emitToDemo, emitToOwner } from "./realtime.js";

export const prisma = new PrismaClient();

// ASUNCIÓN: amount viene en pesos (puede traer decimales). Verificar con un pago real de $0.01.
const paymentSchema = z.object({
  amount: z.coerce.number().positive(),
  codiQrId: z.string().min(1),
  transactionId: z.string().min(1),
  // pey manda timestamp Unix en segundos (verificado con un pago real); si fuera ms o ISO también se acepta.
  datePaid: z
    .union([z.number(), z.string()])
    .transform(parseDatePaid)
    .refine((d) => !Number.isNaN(d.getTime()), "datePaid inválido"),
});

function parseDatePaid(v: number | string): Date {
  const n = typeof v === "number" ? v : Number(v);
  if (Number.isFinite(n) && String(v).trim() !== "") {
    return new Date(n < 1e11 ? n * 1000 : n);
  }
  return new Date(v);
}

export type Outcome = "acreditada" | "pendiente_mqtt" | "duplicado" | "por_resolver" | "ignorado";

export async function handlePaymentReceived(data: unknown, opts: { signed?: boolean } = {}): Promise<Outcome> {
  const p = paymentSchema.safeParse(data);
  if (!p.success) {
    console.error("payload de pago inválido", p.error.flatten());
    return "ignorado";
  }
  const { amount, codiQrId, transactionId, datePaid } = p.data;

  const mod = await prisma.module.findUnique({ where: { peyQrId: codiQrId } });
  if (!mod) {
    console.error("codiQrId sin módulo", codiQrId);
    return "ignorado";
  }

  const pesos = Math.floor(amount);
  const hasCents = Math.round((amount - pesos) * 100) !== 0;
  let reason: string | null = null;
  if (!mod.active) reason = "módulo desvinculado";
  else if (pesos < mod.minPesos || pesos > mod.maxPesos) reason = "monto fuera de rango";
  else if (hasCents) reason = CENTS_REASON;

  const creditPesos = mod.active && pesos >= mod.minPesos && pesos <= mod.maxPesos ? pesos : 0;

  let payment;
  try {
    payment = await prisma.payment.create({
      data: {
        transactionId,
        moduleId: mod.id,
        amount: new Prisma.Decimal(amount.toFixed(2)),
        creditPesos,
        status: creditPesos > 0 ? "PAGADA" : "POR_RESOLVER",
        reason,
        datePaid,
        raw: data as Prisma.InputJsonValue,
      },
    });
  } catch (e) {
    if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") {
      logDemo(mod.id, { source: "servidor", level: "info", message: "Aviso repetido descartado", detail: "Ese pago ya estaba registrado; no se acredita dos veces." });
      return "duplicado";
    }
    throw e;
  }

  logDemo(mod.id, {
    source: "pey",
    level: "info",
    message: `Pago de $${amount.toFixed(2)} recibido`,
    detail: opts.signed ? "Webhook codi.qr.payment_received · firma verificada" : "Registrado sin webhook de pey",
    folio: payment.folio,
    channel: opts.signed ? "codi.qr.payment_received" : undefined,
    payload: { amount, codiQrId: mask(codiQrId), transactionId: mask(transactionId), datePaid: datePaid.toISOString() },
  });
  if (reason) logDemo(mod.id, { source: "servidor", level: "warn", message: "Pago por resolver", detail: reason, folio: payment.folio });

  emitToOwner(mod.ownerId, "payment", paymentDto(payment, mod.name));
  emitToDemo(mod.id, "payment", publicPaymentDto(payment));

  if (creditPesos === 0) return "por_resolver";

  const ok = await deliverCredit(payment);
  if (!ok) return "pendiente_mqtt";
  return reason === CENTS_REASON ? "por_resolver" : "acreditada";
}

const CENTS_REASON = "centavos por devolver";

/** Publica el crédito por MQTT. Si sale bien, marca ACREDITADA (o POR_RESOLVER si hay centavos).
 *  Si falla, deja el pago en PAGADA para que el reintento lo recoja. El módulo debe
 *  deduplicar por transactionId, porque un reintento puede repetir el mensaje. */
export async function deliverCredit(payment: {
  id: string;
  folio: number;
  moduleId: string;
  creditPesos: number;
  transactionId: string;
  reason: string | null;
}): Promise<boolean> {
  const startedAt = Date.now();
  let publishedAt = 0;
  try {
    await publishCredit(payment.moduleId, {
      folio: payment.folio,
      pesos: payment.creditPesos,
      transactionId: payment.transactionId,
    });
    publishedAt = Date.now();
  } catch (e) {
    console.error("fallo MQTT, queda PAGADA", payment.transactionId, (e as Error).message);
    logDemo(payment.moduleId, { source: "mqtt", level: "warn", message: "No se pudo enviar el crédito", detail: "Se reintenta automáticamente.", folio: payment.folio });
    return false;
  }
  const updated = await prisma.payment.update({
    where: { id: payment.id },
    data: { status: payment.reason === CENTS_REASON ? "POR_RESOLVER" : "ACREDITADA" },
    include: { module: { select: { ownerId: true, name: true } } },
  });
  // Desde que se registró el pago hasta el PUBACK del broker.
  notePublished(updated.folio, Math.max(0, publishedAt - (updated.createdAt?.getTime() ?? startedAt)));
  logDemo(updated.moduleId, { source: "mqtt", level: "info", message: `Crédito ${updated.isTest ? "de prueba " : ""}de $${updated.creditPesos} enviado al módulo`, detail: "Confirmado por el broker · QoS 1", folio: updated.folio, channel: `chidopago/${updated.moduleId}/orden/pagada`, payload: { folio: updated.folio, pesos: updated.creditPesos, transactionId: mask(updated.transactionId) } });
  // Los cobros de prueba del técnico no se avisan al dueño; la demo pública sí los muestra.
  if (!updated.isTest) emitToOwner(updated.module.ownerId, "payment", paymentDto(updated, updated.module.name));
  emitToDemo(updated.moduleId, "payment", publicPaymentDto(updated));
  publishEvent(updated.moduleId, { type: "acreditada", folio: updated.folio, pesos: updated.creditPesos, at: new Date().toISOString() });
  return true;
}

/** Reintenta los pagos que se quedaron en PAGADA (MQTT caído). */
export async function retryPendingCredits(): Promise<number> {
  const pending = await prisma.payment.findMany({
    where: { status: "PAGADA", creditPesos: { gt: 0 }, createdAt: { lt: new Date(Date.now() - 5000) } },
    orderBy: { createdAt: "asc" },
    take: 50,
  });
  let done = 0;
  for (const p of pending) if (await deliverCredit(p)) done++;
  return done;
}

/** El módulo avisa que terminó de dar los pulsos: ACREDITADA -> ENTREGADA. */
export async function handleDeliveryResult(moduleId: string, r: { transactionId: string; ok: boolean }) {
  if (!r.ok) {
    console.error("el módulo reportó fallo de entrega", moduleId, r.transactionId);
    logDemo(moduleId, { source: "modulo", level: "warn", message: "El módulo reportó un fallo de entrega" });
    return;
  }
  // moduleId viene del tópico (la ACL de Mosquitto impide escribir en el de otro módulo).
  const res = await prisma.payment.updateMany({
    where: { transactionId: r.transactionId, moduleId, status: "ACREDITADA" },
    data: { status: "ENTREGADA", deliveredAt: new Date() },
  });
  if (res.count === 0) return;
  const p = await prisma.payment.findUnique({
    where: { transactionId: r.transactionId },
    include: { module: { select: { ownerId: true, name: true } } },
  });
  if (p) {
    const secs = p.deliveredAt ? ((p.deliveredAt.getTime() - p.createdAt.getTime()) / 1000).toFixed(1) : null;
    logDemo(p.moduleId, { source: "modulo", level: "ok", message: `Pulsos entregados: $${p.creditPesos} de crédito`, detail: p.isTest ? "Prueba del técnico, sin cobro" : secs ? `${secs} s desde el aviso de pey` : undefined, folio: p.folio, channel: `chidopago/${p.moduleId}/orden/resultado`, payload: { folio: p.folio, transactionId: mask(p.transactionId), ok: true } });
    if (!p.isTest) emitToOwner(p.module.ownerId, "payment", paymentDto(p, p.module.name));
    emitToDemo(p.moduleId, "payment", publicPaymentDto(p));
    publishEvent(p.moduleId, {
      type: "entregada",
      folio: p.folio,
      pesos: p.creditPesos,
      deliverMs: p.deliveredAt ? p.deliveredAt.getTime() - p.createdAt.getTime() : undefined,
      at: new Date().toISOString(),
    });
  }
}
