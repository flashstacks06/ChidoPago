// Registro público de la demo: eventos reales del módulo DEMO_MODULE_ID, ya filtrados.
// Nunca meter aquí ids de pey, transactionId, IPs, datos del dueño ni texto de errores.
// Vive en memoria; al arrancar se rellena con los últimos pagos guardados.
import { config } from "./config.js";
import { emitToDemo } from "./realtime.js";

export type LogSource = "pey" | "servidor" | "mqtt" | "modulo";
export type LogLevel = "ok" | "info" | "warn";

export interface LogEntry {
  id: number;
  at: string;
  source: LogSource;
  level: LogLevel;
  message: string;
  detail?: string;
  folio?: number;
  /** Mensaje real, solo campos permitidos y con los identificadores recortados (ver mask). */
  payload?: Record<string, string | number | boolean>;
  /** Cabecera del bloque: tipo de evento de pey o tópico MQTT. */
  channel?: string;
  /** Reconstruido desde la base de datos tras un reinicio. */
  history?: boolean;
}

const events: LogEntry[] = [];
let seq = 0;

/** Deja ver que el identificador existe sin publicarlo completo. */
export function mask(v: unknown): string {
  const s = String(v ?? "");
  return s.length > 8 ? `${s.slice(0, 4)}…${s.slice(-2)}` : "…";
}

export function logDemo(moduleId: string, e: Omit<LogEntry, "id" | "at"> & { at?: Date }) {
  if (!config.DEMO_MODULE_ID || moduleId !== config.DEMO_MODULE_ID) return;
  const entry: LogEntry = { ...e, id: ++seq, at: (e.at ?? new Date()).toISOString() };
  events.push(entry);
  if (events.length > 200) events.shift();
  emitToDemo(moduleId, "log", entry);
}

export function demoLog(): LogEntry[] {
  return [...events].sort((a, b) => a.at.localeCompare(b.at) || a.id - b.id);
}

// ---- Tiempo hasta que el broker confirmó el crédito (no se guarda en la base) ----
const published = new Map<number, number>();

export function notePublished(folio: number, ms: number) {
  published.set(folio, ms);
  if (published.size > 100) published.delete(published.keys().next().value!);
}

export const publishMsFor = (folio: number): number | null => published.get(folio) ?? null;

// ---- Telemetría del módulo de demo: últimas 60 muestras (una por minuto) ----
export interface Sample {
  at: string;
  rssi?: number;
  up?: number;
  heap?: number;
  minheap?: number;
  fw?: string;
  rst?: string;
}

const samples: Sample[] = [];

export function addSample(moduleId: string, d: Omit<Sample, "at">) {
  if (!config.DEMO_MODULE_ID || moduleId !== config.DEMO_MODULE_ID) return;
  const s: Sample = { at: new Date().toISOString(), ...d };
  samples.push(s);
  if (samples.length > 60) samples.shift();
  emitToDemo(moduleId, "diag", s);
}

export const demoSamples = (): Sample[] => [...samples];
