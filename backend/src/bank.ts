import type { User } from "@prisma/client";
import type { FastifyBaseLogger } from "fastify";
import { z } from "zod";
import { prisma } from "./payments.js";
import { getBankAccount, PeyError, registerBankAccount } from "./pey.js";
import { emitToOwner } from "./realtime.js";

// Cuenta de banco de cada negocio: pey la registra en Banxico (hasta 5 días hábiles). Sin cuenta ACTIVE no se
// crean QRs para ese negocio, para que su dinero nunca caiga en otra cuenta. La CLABE completa no se guarda aquí.

/** Dígito verificador de la CLABE (pesos 3-7-1 sobre los primeros 17). */
export function validClabe(clabe: string): boolean {
  if (!/^\d{18}$/.test(clabe)) return false;
  const sum = [...clabe.slice(0, 17)].reduce((s, d, i) => s + ((Number(d) * [3, 7, 1][i % 3]) % 10), 0);
  return (10 - (sum % 10)) % 10 === Number(clabe[17]);
}

export const bankBody = z
  .object({
    holder: z.string().trim().min(1).max(255),
    clabe: z.string().refine(validClabe, "CLABE inválida"),
    entity: z.enum(["PERSON", "BUSINESS"]),
    taxId: z.string().trim().toUpperCase().max(13).optional(),
  })
  .refine((b) => !b.taxId || b.taxId.length === (b.entity === "PERSON" ? 13 : 12), "RFC inválido");

export const bankReady = (u: Pick<User, "bankAccountId" | "bankStatus">) => u.bankStatus === "ACTIVE" && !!u.bankAccountId;

export const NOT_READY = "la cuenta de banco de este negocio todavía no está activa";

export function bankDto(u: User) {
  return {
    status: u.bankAccountId ? (u.bankStatus ?? "PENDING") : "NONE",
    holder: u.bankHolder,
    last4: u.clabeLast4,
    error: u.bankError,
  };
}

export type RegisterResult = { ok: true; user: User } | { ok: false; status: number; error: string };

export async function registerBank(userId: string, body: z.infer<typeof bankBody>, log: FastifyBaseLogger): Promise<RegisterResult> {
  const user = await prisma.user.findUniqueOrThrow({ where: { id: userId } });
  if (user.role !== "OWNER") return { ok: false, status: 403, error: "solo para negocios" };
  // Se aparta antes de llamar a pey (dos envíos a la vez no crean dos cuentas). Solo se puede registrar si no hay
  // cuenta o si la anterior falló: cambiar una activa dejaría los QR ya creados pagando a la cuenta vieja.
  const claim = await prisma.user.updateMany({
    where: {
      id: userId,
      OR: [{ bankStatus: null }, { bankStatus: "ERROR" }, { bankAccountId: null, bankCheckedAt: { lt: new Date(Date.now() - 60_000) } }],
    },
    data: { bankStatus: "PENDING", bankAccountId: null, bankError: null, bankCheckedAt: new Date() },
  });
  if (claim.count !== 1) return { ok: false, status: 409, error: "ya tienes una cuenta registrada" };

  let account;
  try {
    account = await registerBankAccount({
      alias: user.businessName,
      name: body.holder,
      clabe: body.clabe,
      entity: body.entity,
      ...(body.taxId ? { taxId: body.taxId } : {}),
    });
  } catch (e) {
    await prisma.user.update({ where: { id: userId }, data: { bankStatus: null } });
    // El mensaje de pey puede repetir la CLABE: solo se registra el código.
    const code = e instanceof PeyError ? e.status : 0;
    log.error({ code }, "pey no registró la cuenta de banco");
    if (code === 400) return { ok: false, status: 422, error: "pey rechazó los datos: revisa la CLABE y que tu banco tenga CoDi" };
    return { ok: false, status: 502, error: "no se pudo registrar la cuenta en pey; intenta de nuevo" };
  }

  const saved = await prisma.user.update({
    where: { id: userId },
    data: { bankAccountId: account.id, bankStatus: account.codiStatus, bankHolder: body.holder, clabeLast4: body.clabe.slice(-4) },
  });
  log.info({ business: saved.businessNumber, status: account.codiStatus }, "cuenta de banco registrada");
  return { ok: true, user: saved };
}

/** Pregunta a pey cómo va una cuenta que aún no está activa. Como mucho una vez cada 30 s por negocio. */
export async function refreshBank(user: User, log: FastifyBaseLogger): Promise<User> {
  if (!user.bankAccountId || user.bankStatus === "ACTIVE") return user;
  if (user.bankCheckedAt && Date.now() - user.bankCheckedAt.getTime() < 30_000) return user;
  try {
    await prisma.user.update({ where: { id: user.id }, data: { bankCheckedAt: new Date() } });
    const account = await getBankAccount(user.bankAccountId);
    const updated = await prisma.user.update({
      where: { id: user.id },
      data: { bankStatus: account.codiStatus, bankError: account.errorMessage?.slice(0, 200) ?? null },
    });
    if (updated.bankStatus !== user.bankStatus) emitToOwner(user.id, "bank", { status: updated.bankStatus });
    return updated;
  } catch (e) {
    log.warn({ err: e }, "no se pudo consultar la cuenta de banco en pey");
    return user; // se muestra el último estado conocido
  }
}

/** Webhook `bank.account.updated`: pey solo lo manda cuando la cuenta queda ACTIVE. */
export async function handleBankUpdated(bankAccountId: string): Promise<"activated" | "unknown"> {
  const owners = await prisma.user.findMany({ where: { bankAccountId }, select: { id: true } });
  if (!owners.length) return "unknown";
  await prisma.user.updateMany({ where: { bankAccountId }, data: { bankStatus: "ACTIVE", bankError: null } });
  for (const o of owners) emitToOwner(o.id, "bank", { status: "ACTIVE" });
  return "activated";
}
