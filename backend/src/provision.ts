import { Prisma } from "@prisma/client";
import { createHash, randomBytes } from "node:crypto";
import type { FastifyBaseLogger } from "fastify";
import { bankReady, NOT_READY, refreshBank } from "./bank.js";
import { config } from "./config.js";
import { setMqttUser } from "./mosquittoUsers.js";
import { moduleConfigMsg, publishConfig } from "./mqtt.js";
import { prisma } from "./payments.js";
import { createFixedQr } from "./pey.js";

export const ENROLL_TTL_MS = 10 * 60 * 1000;
const RETIRE_MS = 5000; // lo que se le da al módulo para recibir el aviso antes de quitarle la clave
const hashToken = (t: string) => createHash("sha256").update(t).digest("hex");

/** Avisa a un módulo desvinculado (config retained) y, si está conectado, le quita la clave poco después.
 *  Si está apagado la conserva hasta que vuelva: sin ella nunca recibiría el aviso. Con esa clave solo alcanza sus
 *  propios temas, y el servidor ya no le acredita nada. */
export async function retireModule(moduleId: string, online: boolean, log: FastifyBaseLogger): Promise<void> {
  const mod = await prisma.module.findUnique({ where: { id: moduleId } });
  // Los de credenciales fijas (sin deviceUid) no se desvinculan.
  if (!mod || mod.active || !mod.deviceUid) return;
  await publishConfig(mod.id, moduleConfigMsg(mod));
  if (!online) return;
  setTimeout(async () => {
    try {
      // Pudo volver a vincularse mientras tanto: entonces su clave nueva no se toca.
      const now = await prisma.module.findUnique({ where: { id: moduleId }, select: { active: true } });
      if (now && !now.active) await setMqttUser(config.MOSQUITTO_PASSWD_FILE, moduleId, randomBytes(24).toString("hex"));
    } catch (e) {
      log.error(e, "no se pudo quitar la clave del módulo desvinculado");
    }
  }, RETIRE_MS).unref();
}

export type ClaimResult = { ok: true; token: string; expiresAt: Date } | { ok: false; status: number; error: string };

/** Un técnico autoriza vincular el módulo `deviceUid` al negocio. Devuelve el pase que la app le pasa al módulo por BLE. */
export async function createEnrollment(techId: string, deviceUid: string, businessNumber: string, log: FastifyBaseLogger): Promise<ClaimResult> {
  const owner = await prisma.user.findUnique({ where: { businessNumber } });
  if (!owner || owner.role !== "OWNER") return { ok: false, status: 404, error: "número de negocio no existe" };
  if (!bankReady(await refreshBank(owner, log))) return { ok: false, status: 409, error: NOT_READY };
  const token = randomBytes(24).toString("base64url");
  const expiresAt = new Date(Date.now() + ENROLL_TTL_MS);
  // Un solo pase vigente por módulo: el nuevo anula los anteriores.
  await prisma.enrollment.deleteMany({ where: { deviceUid, usedAt: null } });
  await prisma.enrollment.create({ data: { tokenHash: hashToken(token), deviceUid, ownerId: owner.id, techId, expiresAt } });
  return { ok: true, token, expiresAt };
}

export type RedeemResult =
  | { ok: true; id: string; secret: string; configPublished: boolean }
  | { ok: false; status: number; error: string };

async function nextModuleId(): Promise<string> {
  const rows = await prisma.module.findMany({ where: { id: { startsWith: "cp-" } }, select: { id: true } });
  const max = rows.reduce((m, r) => (/^cp-\d{4}$/.test(r.id) ? Math.max(m, Number(r.id.slice(3))) : m), 0);
  return `cp-${String(max + 1).padStart(4, "0")}`;
}

/** El módulo canjea su pase y recibe id y secreto MQTT nuevos (solo a él, una vez). */
export async function redeemEnrollment(deviceUid: string, token: string, log: FastifyBaseLogger): Promise<RedeemResult> {
  if (!config.MOSQUITTO_PASSWD_FILE) return { ok: false, status: 503, error: "vinculación no disponible" };
  const bad = { ok: false, status: 403, error: "pase inválido o vencido" } as const;
  const enr = await prisma.enrollment.findUnique({ where: { tokenHash: hashToken(token) } });
  if (!enr || enr.usedAt || enr.deviceUid !== deviceUid || enr.expiresAt < new Date()) return bad;
  // Se consume antes de hacer nada más: un pase no se canjea dos veces ni en paralelo.
  const used = await prisma.enrollment.updateMany({ where: { id: enr.id, usedAt: null }, data: { usedAt: new Date() } });
  if (used.count !== 1) return bad;

  const owner = await prisma.user.findUnique({ where: { id: enr.ownerId } });
  if (!owner) return { ok: false, status: 404, error: "negocio no existe" };
  if (!bankReady(owner)) return { ok: false, status: 409, error: NOT_READY };

  const existing = await prisma.module.findUnique({ where: { deviceUid } });
  const secret = randomBytes(24).toString("hex");
  const name = owner.businessName.slice(0, 40);

  let qr: { id: string; qrString: string } | null = null;
  if (!existing || existing.ownerId !== owner.id || !existing.qrString) {
    try {
      qr = await createFixedQr(name, owner.bankAccountId!); // pey no permite borrar QRs: solo se crea uno si hace falta
    } catch (e) {
      log.error(e, "no se pudo crear el QR en pey");
      return { ok: false, status: 502, error: "no se pudo crear el QR en pey; vuelve a intentar" };
    }
  }

  // Apariencia de ESA purificadora: la del módulo más reciente del dueño; si es su primero, la de fábrica.
  // Al cambiar de dueño no se hereda nada del anterior.
  const sibling = await prisma.module.findFirst({
    where: { ownerId: owner.id, NOT: { deviceUid } },
    orderBy: { createdAt: "desc" },
    select: { logo: true, accent: true, tagline: true, darkAuto: true, darkFrom: true, darkTo: true },
  });
  const look = sibling ?? { logo: null, accent: "#0277BD", tagline: null, darkAuto: false, darkFrom: 20, darkTo: 6 };
  const newOwner = !!existing && existing.ownerId !== owner.id;

  let mod;
  for (let i = 0; ; i++) {
    try {
      mod = existing
        ? await prisma.module.update({
            where: { id: existing.id },
            data: { ownerId: owner.id, active: true, configVersion: { increment: 1 }, ...(newOwner ? { ...look, location: null } : {}), ...(qr ? { name, peyQrId: qr.id, qrString: qr.qrString } : {}) },
            include: { owner: { select: { businessNumber: true, businessName: true } } },
          })
        : await prisma.module.create({
            data: { ...look, id: await nextModuleId(), name, ownerId: owner.id, deviceUid, peyQrId: qr!.id, qrString: qr!.qrString },
            include: { owner: { select: { businessNumber: true, businessName: true } } },
          });
      break;
    } catch (e) {
      if (!existing && i < 3 && e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") continue; // id ocupado a la vez
      throw e;
    }
  }

  await setMqttUser(config.MOSQUITTO_PASSWD_FILE, mod.id, secret);
  const configPublished = await publishConfig(mod.id, moduleConfigMsg(mod)).then(
    () => true,
    (e) => {
      log.error(e, "no se pudo publicar la config");
      return false;
    },
  );
  log.info({ module: mod.id, owner: owner.businessNumber, by: enr.techId, relinked: !!existing }, "módulo vinculado");
  return { ok: true, id: mod.id, secret, configPublished };
}
