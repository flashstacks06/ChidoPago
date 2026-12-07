import { pbkdf2Sync, randomBytes } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";

// Usuarios MQTT de los módulos: líneas `usuario:$7$20000$<sal>$<hash>` en el archivo de contraseñas de Mosquitto
// (mismo formato que `mosquitto_passwd`: PBKDF2-HMAC-SHA512). El servidor tiene una regla que le
// manda SIGHUP al broker cuando el archivo cambia. La ACL (`pattern readwrite chidopago/%u/#`) ya limita a cada
// usuario a su propio tema, así que no hace falta tocarla.

const ITER = 20000; // el que usa este broker (verificado contra el hash de cp-0001)

export function mosquittoHash(password: string, salt = randomBytes(12)): string {
  const h = pbkdf2Sync(password, salt, ITER, 64, "sha512");
  return `$7$${ITER}$${salt.toString("base64")}$${h.toString("base64")}`;
}

/** Devuelve el contenido del archivo con el usuario puesto (o reemplazado). Pura, para poder probarla. */
export function withUser(content: string, user: string, password: string): string {
  if (!/^[a-z0-9-]{3,32}$/.test(user)) throw new Error("usuario MQTT inválido");
  const lines = content.split("\n").filter((l) => l.trim() && !l.startsWith(`${user}:`));
  lines.push(`${user}:${mosquittoHash(password)}`);
  return lines.join("\n") + "\n";
}

let chain: Promise<unknown> = Promise.resolve(); // una escritura a la vez

/** Crea o reemplaza el usuario. Escribe en el mismo archivo (mismo inodo): está montado como archivo suelto en el contenedor. */
export function setMqttUser(file: string | undefined, user: string, password: string): Promise<void> {
  if (!file) return Promise.reject(new Error("MOSQUITTO_PASSWD_FILE no está configurado"));
  const run = async () => {
    const current = await readFile(file, "utf8");
    await writeFile(file, withUser(current, user, password));
  };
  const p = chain.then(run, run);
  chain = p.catch(() => undefined);
  return p;
}
