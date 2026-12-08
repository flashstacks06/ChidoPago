import mqtt from "mqtt";
import { config } from "./config.js";

// "online" | "offline" (retained): si no es "online", los módulos quitan el QR y muestran "solo monedas".
const SERVER_TOPIC = "chidopago/servidor/estado";
const BEAT_MS = 15_000;

const client = mqtt.connect(config.MQTT_URL, {
  username: config.MQTT_USERNAME,
  password: config.MQTT_PASSWORD,
  clientId: "chidopago-backend",
  clean: false, // sesión persistente
  reconnectPeriod: 2000,
  keepalive: BEAT_MS / 1000, // si el proceso se cae o se cuelga, el broker publica el testamento en ~23 s
  will: { topic: SERVER_TOPIC, payload: Buffer.from("offline"), qos: 1, retain: true },
});

client.on("error", (e) => console.error("mqtt error", e.message));

/** Suscribe ahora si ya hay conexión, y en cada reconexión: la conexión puede ganarle al arranque del servidor. */
function subscribe(topic: string, qos: 0 | 1) {
  const run = () => client.subscribe(topic, { qos });
  client.on("connect", run);
  if (client.connected) run();
}

/** Anuncia a los módulos si el servidor puede cobrar. `check` falla (o no responde) cuando no puede, p. ej. sin base
 *  de datos: el webhook de pey no se podría guardar. Llamar cuando el servidor ya atiende HTTP. */
export function startHeartbeat(check: () => Promise<unknown>): void {
  let state = "offline";
  const publish = () => {
    if (client.connected) client.publish(SERVER_TOPIC, state, { qos: 1, retain: true });
  };
  const beat = async () => {
    const timeout = new Promise((_, reject) => setTimeout(() => reject(new Error("sin respuesta")), 5000).unref());
    const next = await Promise.race([check(), timeout]).then(
      () => "online",
      (e) => (console.error("el servidor no puede cobrar:", e.message), "offline"),
    );
    if (next === state) return;
    state = next;
    publish();
  };
  client.on("connect", publish); // al reconectar: el testamento dejó "offline"
  void beat();
  setInterval(beat, BEAT_MS).unref();
}

export function publishCredit(
  moduleId: string,
  /** at: hora del pago en segundos Unix; el módulo descarta créditos viejos. */
  msg: { folio: number; pesos: number; transactionId: string; at: number },
): Promise<void> {
  return new Promise((resolve, reject) => {
    client.publish(
      `chidopago/${moduleId}/orden/pagada`,
      JSON.stringify(msg),
      { qos: 1 },
      (err) => (err ? reject(err) : resolve()),
    );
  });
}

/** Suscribe a chidopago/+/estado (LWT de cada módulo) y avisa si está en línea. */
export function onModuleState(cb: (moduleId: string, online: boolean) => void) {
  subscribe("chidopago/+/estado", 1);
  client.on("message", (topic, payload) => {
    const m = /^chidopago\/([^/]+)\/estado$/.exec(topic);
    if (m) cb(m[1], payload.toString().trim() === "online");
  });
}

export interface ModuleConfigMsg {
  version: number;
  name: string;
  qr: string | null;
  minPesos: number;
  maxPesos: number;
  /** Monedero: ancho y separación del pulso en ms, y si el contacto es NC. El módulo ignora lo que quede fuera de rango. */
  pulseOnMs: number;
  pulseOffMs: number;
  coinNc: boolean;
  /** Pantalla: logo monocromo 48x48 en base64 (null = el genérico), color "#RRGGBB" y subtítulo. */
  logo: string | null;
  accent: string;
  tagline: string | null;
  /** Modo oscuro automático: activo y horas de inicio y fin (0-23, hora local). */
  darkAuto: boolean;
  darkFrom: number;
  darkTo: number;
  /** Solo en un módulo desvinculado: borra sus credenciales y queda "solo monedas". */
  unlinked?: true;
}

/** El mensaje de config de un módulo, siempre armado igual (alta, cambios del técnico, reintentos). */
export function moduleConfigMsg(m: {
  active: boolean;
  configVersion: number;
  name: string;
  qrString: string | null;
  minPesos: number;
  maxPesos: number;
  pulseOnMs: number;
  pulseOffMs: number;
  coinNc: boolean;
  logo: string | null;
  accent: string;
  tagline: string | null;
  darkAuto: boolean;
  darkFrom: number;
  darkTo: number;
}): ModuleConfigMsg {
  return {
    version: m.configVersion,
    name: m.name,
    qr: m.qrString,
    minPesos: m.minPesos,
    maxPesos: m.maxPesos,
    pulseOnMs: m.pulseOnMs,
    pulseOffMs: m.pulseOffMs,
    coinNc: m.coinNc,
    logo: m.logo,
    accent: m.accent,
    tagline: m.tagline,
    darkAuto: m.darkAuto,
    darkFrom: m.darkFrom,
    darkTo: m.darkTo,
    ...(m.active ? {} : { unlinked: true as const }),
  };
}

/** Config retained: el módulo la recibe al conectar y la guarda. Solo se aplica si `version` es mayor. */
export function publishConfig(moduleId: string, cfg: ModuleConfigMsg): Promise<void> {
  return new Promise((resolve, reject) => {
    client.publish(`chidopago/${moduleId}/config`, JSON.stringify(cfg), { qos: 1, retain: true }, (err) =>
      err ? reject(err) : resolve(),
    );
  });
}

/** Diagnóstico que publica cada módulo cada minuto (señal, tiempo encendido). */
export function onModuleDiag(
  cb: (moduleId: string, d: { rssi?: number; up?: number; heap?: number; minheap?: number; fw?: string; rst?: string }) => void,
) {
  subscribe("chidopago/+/diag", 0);
  client.on("message", (topic, payload) => {
    const m = /^chidopago\/([^/]+)\/diag$/.exec(topic);
    if (!m) return;
    try {
      const j = JSON.parse(payload.toString());
      const num = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v : undefined);
      const word = (v: unknown) => (typeof v === "string" && /^[\w.-]{1,16}$/.test(v) ? v : undefined);
      cb(m[1], { rssi: num(j.rssi), up: num(j.up), heap: num(j.heap), minheap: num(j.minheap), fw: word(j.fw), rst: word(j.rst) });
    } catch {
      console.error("diag con JSON inválido", topic);
    }
  });
}

/** Resultado de entrega que publica el módulo: {transactionId, ok}. */
export function onModuleResult(cb: (moduleId: string, r: { transactionId: string; ok: boolean }) => void) {
  subscribe("chidopago/+/orden/resultado", 1);
  client.on("message", (topic, payload) => {
    const m = /^chidopago\/([^/]+)\/orden\/resultado$/.exec(topic);
    if (!m) return;
    try {
      const j = JSON.parse(payload.toString());
      if (typeof j.transactionId === "string" && typeof j.ok === "boolean") cb(m[1], j);
    } catch {
      console.error("resultado con JSON inválido", topic);
    }
  });
}

export interface ModuleEvent {
  type: "acreditada" | "entregada";
  folio: number;
  pesos: number;
  /** Solo en "entregada": ms desde que el servidor recibió el aviso de pey hasta el último pulso. */
  deliverMs?: number;
  at: string;
}

/** Evento retained para consumidores externos (p. ej. el texto sobre el video de la Jetson). Sin esperar el ack. */
export function publishEvent(moduleId: string, ev: ModuleEvent): void {
  client.publish(`chidopago/${moduleId}/eventos`, JSON.stringify(ev), { qos: 1, retain: true }, (err) => {
    if (err) console.error("no se pudo publicar el evento", moduleId, err.message);
  });
}
