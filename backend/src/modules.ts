import { Prisma } from "@prisma/client";
import type { FastifyBaseLogger } from "fastify";
import { z } from "zod";
import { bankReady, NOT_READY, refreshBank } from "./bank.js";
import { config } from "./config.js";
import { moduleConfigMsg, publishConfig } from "./mqtt.js";
import { prisma } from "./payments.js";
import { createFixedQr } from "./pey.js";

// Estos ids son usuarios MQTT con permisos propios (deploy/mosquitto/acl): un módulo no puede llamarse así.
const RESERVED_IDS = new Set(["backend", "jetson", "servidor"]);

export const createModuleSchema = z
  .object({
    id: z.string().regex(/^[a-z0-9-]{3,32}$/).refine((id) => !RESERVED_IDS.has(id), "id reservado"),
    name: z.string().trim().min(1).max(40),
    businessNumber: z.string().regex(/^CP-\d{5}$/).optional(), // dueño al que se vincula
    minPesos: z.number().int().min(1).optional(),
    maxPesos: z.number().int().min(1).optional(),
  })
  .refine((b) => (b.minPesos ?? 1) <= (b.maxPesos ?? 200), "el mínimo no puede ser mayor que el máximo");

export type CreateModuleInput = z.infer<typeof createModuleSchema>;

const withOwner = { owner: { select: { businessNumber: true, businessName: true } } } as const;

export type CreateModuleResult =
  | { ok: true; module: Prisma.ModuleGetPayload<{ include: typeof withOwner }>; configPublished: boolean }
  | { ok: false; status: number; error: string };

/** Alta de un módulo: crea su QR fijo en pey, lo guarda y publica su config. Con businessNumber aparece solo en la app del dueño.
 *  Todo lo que puede fallar sin efectos (id repetido, negocio inexistente) se revisa ANTES de llamar a pey:
 *  pey no tiene endpoint para borrar un QR, así que no se crea uno que luego no se pueda usar. */
export async function createModuleWithQr(input: CreateModuleInput, log: FastifyBaseLogger): Promise<CreateModuleResult> {
  const { businessNumber, ...body } = input;
  if (await prisma.module.findUnique({ where: { id: body.id }, select: { id: true } })) {
    return { ok: false, status: 409, error: "ese número de módulo ya existe" };
  }
  let ownerId: string | undefined;
  // Sin negocio (solo desde /admin, para la demo) cobra en la cuenta de ChidoPago.
  let bankAccountId = config.PEY_BANK_ACCOUNT_ID;
  if (businessNumber) {
    let owner = await prisma.user.findUnique({ where: { businessNumber } });
    if (!owner) return { ok: false, status: 404, error: "número de negocio no existe" };
    owner = await refreshBank(owner, log);
    if (!bankReady(owner)) return { ok: false, status: 409, error: NOT_READY };
    ownerId = owner.id;
    bankAccountId = owner.bankAccountId!;
  }

  let qr;
  try {
    qr = await createFixedQr(body.name, bankAccountId);
  } catch (e) {
    log.error(e, "no se pudo crear el QR en pey");
    return { ok: false, status: 502, error: "no se pudo crear el QR en pey; intenta de nuevo" };
  }

  let mod;
  try {
    mod = await prisma.module.create({
      data: { ...body, ownerId, peyQrId: qr.id, qrString: qr.qrString },
      include: withOwner,
    });
  } catch (e) {
    if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === "P2002") {
      return { ok: false, status: 409, error: "ese número de módulo ya existe" };
    }
    throw e;
  }
  // Si MQTT falla el módulo ya existe; se avisa para reintentar la publicación.
  const configPublished = await publishConfig(mod.id, moduleConfigMsg(mod)).then(
    () => true,
    (e) => {
      log.error(e, "no se pudo publicar la config");
      return false;
    },
  );
  return { ok: true, module: mod, configPublished };
}
