import type { Server as HttpServer } from "node:http";
import { Server } from "socket.io";
import { config } from "./config.js";

let io: Server | undefined;

/** Cada dueño entra a su sala con su JWT; solo recibe eventos de sus módulos. */
export function initRealtime(
  http: HttpServer,
  userIdFromToken: (token: string) => string | null,
  origins: string[],
) {
  io = new Server(http, { cors: { origin: origins } });
  io.use((socket, next) => {
    const token = socket.handshake.auth?.token;
    const uid = typeof token === "string" ? userIdFromToken(token) : null;
    if (!uid) return next(new Error("no autorizado"));
    socket.data.uid = uid;
    next();
  });
  io.on("connection", (socket) => {
    socket.join(`owner:${socket.data.uid}`);
  });
  // Namespace público de solo lectura para la demo: sin login, recibe únicamente los
  // eventos ya saneados del módulo de demo (ver emitLive).
  io.of("/demo");
}

export function emitToOwner(ownerId: string | null | undefined, event: string, data: unknown) {
  if (ownerId) io?.to(`owner:${ownerId}`).emit(event, data);
}

/** Aviso a la página pública, solo si el módulo es el de demo. `data` ya debe venir saneado. */
export function emitToDemo(moduleId: string, event: string, data: unknown) {
  if (config.DEMO_MODULE_ID && moduleId === config.DEMO_MODULE_ID) io?.of("/demo").emit(event, data);
}
