import { config } from "./config.js";

export interface PeyQr {
  id: string;
  qrString: string;
  qrImage?: string;
}

/** QR fijo: amount 0 (el pagador escribe el monto), sin expiración. */
export async function createFixedQr(concept: string): Promise<PeyQr> {
  const res = await fetch(`${config.PEY_API_BASE}/codi/qr`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${config.PEY_API_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      amount: 0,
      expiration: 0,
      concept: concept.slice(0, 40),
      ...(config.PEY_BANK_ACCOUNT_ID ? { bankAccountId: config.PEY_BANK_ACCOUNT_ID } : {}),
      generateImage: false,
    }),
  });
  if (!res.ok) {
    throw new Error(`pey /codi/qr respondió ${res.status}: ${await res.text()}`);
  }
  return (await res.json()) as PeyQr;
}

export interface PeyTransaction {
  id: string;
  status: "PENDING" | "PAID";
  amount: number;
  datePaid?: number; // segundos Unix
}

/** Las 20 transacciones más recientes de un QR. Sirve para recuperar webhooks perdidos. */
export async function listQrTransactions(codiQrId: string): Promise<PeyTransaction[]> {
  const res = await fetch(`${config.PEY_API_BASE}/transaction/codi/qr/${encodeURIComponent(codiQrId)}`, {
    headers: { Authorization: `Bearer ${config.PEY_API_KEY}` },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`pey /transaction/codi/qr respondió ${res.status}`);
  const body = (await res.json()) as { items?: PeyTransaction[] };
  return Array.isArray(body.items) ? body.items : [];
}
