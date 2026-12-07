import { z } from "zod";

// Pantalla del módulo: la editan el técnico (cualquiera) y el dueño (solo las suyas).
// Logo: bitmap de 1 bit, 48x48, filas de 6 bytes (MSB primero). El módulo lo dibuja en el color de acento.
export const LOGO_BYTES = 48 * 6;
export const displayBody = z.object({
  logo: z.string().max(600).nullable().refine((v) => v === null || (/^[A-Za-z0-9+/]+={0,2}$/.test(v) && Buffer.from(v, "base64").length === LOGO_BYTES), "logo inválido"),
  accent: z.string().regex(/^#[0-9A-Fa-f]{6}$/),
  tagline: z.string().trim().max(40).nullable(),
  darkAuto: z.boolean().default(false),
  darkFrom: z.number().int().min(0).max(23).default(20),
  darkTo: z.number().int().min(0).max(23).default(6),
});
