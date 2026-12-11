import type { Module, Payment } from "@prisma/client";
import { publishMsFor } from "./eventlog.js";

// México no tiene horario de verano desde 2022: CDMX es UTC-6 todo el año.
const CDMX_OFFSET_MS = 6 * 3600 * 1000;

export function startOfTodayCdmx(now = new Date()): Date {
  const local = new Date(now.getTime() - CDMX_OFFSET_MS);
  local.setUTCHours(0, 0, 0, 0);
  return new Date(local.getTime() + CDMX_OFFSET_MS);
}

const DAY_MS = 24 * 60 * 60 * 1000;

/** Lo cobrado ayer y el mejor día de los 30 anteriores a hoy (días de CDMX); la app los usa para llenar el garrafón. */
export function dayReferences(rows: { datePaid: Date; amount: unknown }[], now = new Date()): { yesterday: number; best30: number } {
  const today = startOfTodayCdmx(now).getTime();
  const byDay = new Map<number, number>();
  for (const r of rows) {
    const t = r.datePaid.getTime();
    if (t >= today || t < today - 30 * DAY_MS) continue;
    const day = Math.floor((today - t - 1) / DAY_MS); // 0 = ayer
    byDay.set(day, (byDay.get(day) ?? 0) + Number(r.amount));
  }
  return { yesterday: byDay.get(0) ?? 0, best30: Math.max(0, ...byDay.values()) };
}

export function hourCdmx(d: Date): number {
  return new Date(d.getTime() - CDMX_OFFSET_MS).getUTCHours();
}

type PaymentLike = Pick<Payment, "folio" | "amount" | "creditPesos" | "status" | "reason" | "datePaid" | "moduleId">;
type PublicPaymentLike = Pick<Payment, "folio" | "amount" | "status" | "datePaid" | "createdAt" | "deliveredAt" | "isTest">;

export function paymentDto(p: PaymentLike, moduleName?: string) {
  return {
    folio: p.folio,
    moduleId: p.moduleId,
    module: moduleName,
    amount: Number(p.amount),
    creditPesos: p.creditPesos,
    status: p.status,
    reason: p.reason,
    datePaid: p.datePaid.toISOString(),
  };
}

export function moduleDto(
  m: Module,
  stat?: { total: number; count: number },
  lastPaymentAt?: Date | null,
) {
  return {
    id: m.id,
    name: m.name,
    location: m.location ?? "",
    online: m.online,
    statusAt: m.statusAt?.toISOString() ?? null,
    lastPaymentAt: lastPaymentAt?.toISOString() ?? null,
    minPesos: m.minPesos,
    maxPesos: m.maxPesos,
    active: m.active,
    todayTotal: stat?.total ?? 0,
    todayPayments: stat?.count ?? 0,
  };
}

/** Lo único que ve el público en la demo: sin motivo interno, sin ids, sin datos del dueño. */
export function publicPaymentDto(p: PublicPaymentLike) {
  return {
    folio: p.folio,
    amount: Number(p.amount),
    status: p.status,
    isTest: p.isTest,
    datePaid: p.datePaid.toISOString(),
    // Del banco al servidor. pey da la hora del pago en segundos: es aproximado.
    receiveMs: p.isTest ? null : Math.max(0, p.createdAt.getTime() - p.datePaid.getTime()),
    publishMs: publishMsFor(p.folio),
    // Desde que el servidor recibió el aviso de pey hasta que el módulo terminó los pulsos.
    deliverMs: p.deliveredAt ? p.deliveredAt.getTime() - p.createdAt.getTime() : null,
  };
}
