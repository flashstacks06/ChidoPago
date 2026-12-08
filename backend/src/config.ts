import { z } from "zod";

const schema = z.object({
  PORT: z.coerce.number().default(3000),
  DATABASE_URL: z.string().min(1),
  PEY_API_BASE: z.string().url().default("https://api.pey.mx"),
  PEY_API_KEY: z.string().min(1),
  // Opcional: si falta, pey usa la cuenta CoDi ligada a la API key.
  PEY_BANK_ACCOUNT_ID: z.string().optional().transform((v) => v || undefined),
  PEY_WEBHOOK_SECRET: z.string().min(1),
  // Cada cuántos segundos se buscan en pey pagos cuyo webhook no llegó. 0 = no buscar.
  RECONCILE_SECONDS: z.coerce.number().int().min(0).default(60),
  MQTT_URL: z.string().min(1),
  MQTT_USERNAME: z.string().min(1),
  MQTT_PASSWORD: z.string().min(1),
  JWT_SECRET: z.string().min(32),
  CORS_ORIGINS: z.string().default(""), // lista separada por comas
  // Página pública de demo (opcional): módulo que muestra, transmisión y video.
  DEMO_MODULE_ID: z.string().optional(),
  // Vacías (docker compose las pasa así si no están en .env) cuentan como ausentes.
  DEMO_YOUTUBE_ID: z.preprocess((v) => v || undefined, z.string().regex(/^[A-Za-z0-9_-]{6,20}$/).optional()),
  DEMO_VIDEO_URL: z.preprocess((v) => v || undefined, z.string().url().startsWith("https://").optional()),
  ADMIN_TOKEN: z.string().min(16),
  // Archivo de contraseñas de Mosquitto (montado desde el servidor). Sin él no se pueden vincular módulos nuevos.
  MOSQUITTO_PASSWD_FILE: z.string().optional().transform((v) => v || undefined),
});

export const config = schema.parse(process.env);
