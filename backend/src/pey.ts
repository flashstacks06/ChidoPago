import { config } from "./config.js";

export interface PeyQr {
  id: string;
  qrString: string;
  qrImage?: string;
}

/** Marca de "la cuenta CoDi ligada a la API key" (la de ChidoPago) cuando no hay PEY_BANK_ACCOUNT_ID. */
export const KEY_ACCOUNT = "default";

/** QR fijo: amount 0 (el pagador escribe el monto), sin expiración. */
export async function createFixedQr(concept: string, bankAccountId: string | undefined): Promise<PeyQr> {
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
      ...(bankAccountId && bankAccountId !== KEY_ACCOUNT ? { bankAccountId } : {}),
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

export interface PeyBankAccount {
  id: string;
  codiStatus: "PENDING" | "PROCESSING" | "ACTIVE" | "ERROR";
  errorMessage?: string;
}

export class PeyError extends Error {
  constructor(path: string, readonly status: number) {
    super(`pey ${path} respondió ${status}`);
  }
}

async function bankRequest(path: string, init?: RequestInit): Promise<PeyBankAccount> {
  const res = await fetch(`${config.PEY_API_BASE}${path}`, {
    ...init,
    headers: { Authorization: `Bearer ${config.PEY_API_KEY}`, "Content-Type": "application/json" },
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new PeyError("/bank-account", res.status);
  return (await res.json()) as PeyBankAccount;
}

export const registerBankAccount = (body: { alias: string; name: string; clabe: string; entity: "PERSON" | "BUSINESS"; taxId?: string }) =>
  bankRequest("/bank-account", { method: "POST", body: JSON.stringify(body) });

export const getBankAccount = (id: string) => bankRequest(`/bank-account/${encodeURIComponent(id)}`);
