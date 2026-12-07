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

// Un crédito solo vale si llega pronto: pasado este tiempo el cliente ya no está frente a la máquina
// y daría agua a otra persona. El firmware usa el mismo plazo (CREDIT_TTL_S en config.h).
export const CREDIT_TTL_MS = 5 * 60 * 1000;
// Margen para que el módulo termine de dar los pulsos y avise.
const CONFIRM_GRACE_MS = 60 * 1000;

// Motivos de "por resolver". La app los explica (payment_screen.dart): si cambian aquí, cambian allá.
const CENTS_REASON = "centavos por devolver";
const LATE_REASON = "aviso de pago llegó tarde";
const NOT_SENT_REASON = "no se pudo enviar al módulo";
const UNCONFIRMED_REASON = "entrega sin confirmar";
const NOT_DELIVERED_REASON = "el módulo no lo entregó";

export type Outcome = "acreditada" | "pendiente_mqtt" | "duplicado" | "por_resolver" | "ignorado";

export async function handlePaymentReceived(data: unknown, opts: { signed?: boolean; reconciled?: boolean } = {}): Promise<Outcome> {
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

  // Si este pago ya se recuperó consultando a pey (con otro identificador), no se acredita de nuevo.
  if (!opts.reconciled) {
    const twin = await prisma.payment.findFirst({
      where: { ...samePayment(mod.id, amount, datePaid), transactionId: { not: transactionId }, raw: { path: ["reconciled"], equals: true } },
      select: { transactionId: true },
    });
    if (twin) {
      console.warn("webhook de un pago ya recuperado: pey usa identificadores distintos", transactionId, twin.transactionId);
      return "duplicado";
    }
  }

  const pesos = Math.floor(amount);
  const hasCents = Math.round((amount - pesos) * 100) !== 0;
  const inRange = pesos >= mod.minPesos && pesos <= mod.maxPesos;
  const late = Date.now() - datePaid.getTime() > CREDIT_TTL_MS;
  let reason: string | null = null;
  if (!mod.active) reason = "módulo desvinculado";
  else if (!inRange) reason = "monto fuera de rango";
  else if (late) reason = LATE_REASON;
  else if (hasCents) reason = CENTS_REASON;

  const creditPesos = mod.active && inRange && !late ? pesos : 0;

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
        raw: (opts.reconciled ? { ...(data as object), reconciled: true } : data) as Prisma.InputJsonValue,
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
    detail: opts.signed ? "Webhook codi.qr.payment_received · firma verificada" : opts.reconciled ? "Recuperado consultando a pey: no llegó el aviso" : "Registrado sin webhook de pey",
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

/** El mismo pago visto por dos caminos: mismo módulo, mismo monto y misma hora (±2 s). */
export function samePayment(moduleId: string, amount: number, datePaid: Date) {
  return {
    moduleId,
    isTest: false,
    amount: new Prisma.Decimal(amount.toFixed(2)),
    datePaid: { gte: new Date(datePaid.getTime() - 2000), lte: new Date(datePaid.getTime() + 2000) },
  };
}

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
  datePaid: Date;
}): Promise<boolean> {
  const startedAt = Date.now();
  let publishedAt = 0;
  try {
    await publishCredit(payment.moduleId, {
      folio: payment.folio,
      pesos: payment.creditPesos,
      transactionId: payment.transactionId,
      at: Math.floor(payment.datePaid.getTime() / 1000),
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
    where: {
      status: "PAGADA",
      creditPesos: { gt: 0 },
      createdAt: { lt: new Date(Date.now() - 5000) },
      datePaid: { gt: new Date(Date.now() - CREDIT_TTL_MS) },
    },
    orderBy: { createdAt: "asc" },
    take: 50,
  });
  let done = 0;
  for (const p of pending) if (await deliverCredit(p)) done++;
  return done;
}

/** Avisa al dueño y a la demo de que un pago cambió. */
async function announce(transactionId: string) {
  const p = await prisma.payment.findUnique({
    where: { transactionId },
    include: { module: { select: { ownerId: true, name: true } } },
  });
  if (!p) return null;
  if (!p.isTest) emitToOwner(p.module.ownerId, "payment", paymentDto(p, p.module.name));
  emitToDemo(p.moduleId, "payment", publicPaymentDto(p));
  return p;
}

/** Lo que no se confirmó a tiempo pasa a "por resolver", para que el dueño se entere. */
export async function sweepUnconfirmed(now = Date.now()): Promise<number> {
  const recent = { gt: new Date(now - 24 * 3600 * 1000) };
  const stale = [
    { status: "PAGADA" as const, reason: NOT_SENT_REASON, before: now - CREDIT_TTL_MS },
    { status: "ACREDITADA" as const, reason: UNCONFIRMED_REASON, before: now - CREDIT_TTL_MS - CONFIRM_GRACE_MS },
  ];
  let moved = 0;
  for (const s of stale) {
    const rows = await prisma.payment.findMany({
      where: { status: s.status, creditPesos: { gt: 0 }, createdAt: recent, datePaid: { lt: new Date(s.before) } },
      select: { id: true, transactionId: true, moduleId: true, folio: true },
      take: 50,
    });
    for (const r of rows) {
      const res = await prisma.payment.updateMany({ where: { id: r.id, status: s.status }, data: { status: "POR_RESOLVER", reason: s.reason } });
      if (res.count === 0) continue;
      moved++;
      logDemo(r.moduleId, { source: "servidor", level: "warn", message: "Pago por resolver", detail: s.reason, folio: r.folio });
      await announce(r.transactionId);
    }
  }
  return moved;
}

/** El módulo avisa cómo terminó un crédito: ACREDITADA -> ENTREGADA, o "por resolver" si no lo entregó. */
export async function handleDeliveryResult(moduleId: string, r: { transactionId: string; ok: boolean }) {
  // moduleId viene del tópico (la ACL de Mosquitto impide escribir en el de otro módulo).
  const mine = { transactionId: r.transactionId, moduleId };
  const waiting = [
    { status: "ACREDITADA" as const },
    { status: "POR_RESOLVER" as const, reason: { in: [UNCONFIRMED_REASON, NOT_SENT_REASON] } },
  ];

  if (!r.ok) {
    const res = await prisma.payment.updateMany({
      where: { ...mine, OR: [...waiting, { status: "PAGADA" }, { status: "POR_RESOLVER", reason: CENTS_REASON, deliveredAt: null }] },
      data: { status: "POR_RESOLVER", reason: NOT_DELIVERED_REASON, creditPesos: 0 },
    });
    if (res.count === 0) return;
    logDemo(moduleId, { source: "modulo", level: "warn", message: "El módulo no entregó el crédito", detail: "El pago queda por resolver." });
    await announce(r.transactionId);
    return;
  }

  const before = await prisma.payment.findFirst({ where: mine, select: { isTest: true } });
  if (!before) return;
  const res = await prisma.payment.updateMany({
    where: { ...mine, OR: waiting },
    data: { status: "ENTREGADA", reason: before.isTest ? "cobro de prueba" : null, deliveredAt: new Date() },
  });
  if (res.count === 0) {
    // Pago con centavos: sigue por resolver (falta devolverlos), pero queda anotado que el crédito salió.
    await prisma.payment.updateMany({ where: { ...mine, reason: CENTS_REASON, deliveredAt: null }, data: { deliveredAt: new Date() } });
    return;
  }
  const p = await announce(r.transactionId);
  if (p) {
    const secs = p.deliveredAt ? ((p.deliveredAt.getTime() - p.createdAt.getTime()) / 1000).toFixed(1) : null;
    logDemo(p.moduleId, { source: "modulo", level: "ok", message: `Pulsos entregados: $${p.creditPesos} de crédito`, detail: p.isTest ? "Prueba del técnico, sin cobro" : secs ? `${secs} s desde el aviso de pey` : undefined, folio: p.folio, channel: `chidopago/${p.moduleId}/orden/resultado`, payload: { folio: p.folio, transactionId: mask(p.transactionId), ok: true } });
    publishEvent(p.moduleId, {
      type: "entregada",
      folio: p.folio,
      pesos: p.creditPesos,
      deliverMs: p.deliveredAt ? p.deliveredAt.getTime() - p.createdAt.getTime() : undefined,
      at: new Date().toISOString(),
    });
  }
}
