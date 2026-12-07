import { handlePaymentReceived, prisma, samePayment } from "./payments.js";
import { listQrTransactions } from "./pey.js";

// Si un webhook se pierde, el pago sigue en pey: se consulta cada QR activo y se registra lo que falte.
// La documentación de pey no dice si el `id` de esta lista es el `transactionId` del webhook, así que además
// del id se compara monto y hora, para no acreditar dos veces.

// Se le da tiempo al webhook a llegar primero.
const WEBHOOK_HEAD_START_MS = 60_000;
const LOOKBACK_MS = 24 * 3600 * 1000;
const warned = new Set<string>();

export async function reconcileModule(mod: { id: string; peyQrId: string; createdAt: Date }, now = Date.now()): Promise<number> {
  let recovered = 0;
  for (const t of (await listQrTransactions(mod.peyQrId)).reverse()) {
    if (t.status !== "PAID" || !t.datePaid || !t.id || !(t.amount > 0)) continue;
    const datePaid = new Date(t.datePaid * 1000);
    const age = now - datePaid.getTime();
    if (age < WEBHOOK_HEAD_START_MS || age > LOOKBACK_MS || datePaid < mod.createdAt) continue;
    if (await prisma.payment.findUnique({ where: { transactionId: t.id }, select: { id: true } })) continue;
    if (await prisma.payment.findFirst({ where: samePayment(mod.id, t.amount, datePaid), select: { id: true } })) {
      if (!warned.has(t.id)) console.warn("pey: el id de la lista no es el transactionId del webhook", t.id);
      warned.add(t.id);
      continue;
    }
    const outcome = await handlePaymentReceived(
      { amount: t.amount, codiQrId: mod.peyQrId, transactionId: t.id, datePaid: t.datePaid },
      { reconciled: true },
    );
    console.warn("pago recuperado sin webhook", mod.id, t.id, outcome);
    recovered++;
  }
  return recovered;
}

let running = false;

export async function reconcileAll(): Promise<void> {
  if (running) return;
  running = true;
  try {
    const mods = await prisma.module.findMany({ where: { active: true, peyQrId: { not: null } }, select: { id: true, peyQrId: true, createdAt: true } });
    for (const m of mods) {
      await reconcileModule({ ...m, peyQrId: m.peyQrId! }).catch((e) => console.error("no se pudo consultar a pey", m.id, (e as Error).message));
      await new Promise((r) => setTimeout(r, 500)); // pey limita las llamadas
    }
  } finally {
    running = false;
  }
}
