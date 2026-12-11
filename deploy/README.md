# Despliegue (DigitalOcean, Docker Compose)

Caddy (HTTPS) · backend · Postgres · Mosquitto (TLS 8883). Es una plantilla: el servidor de producción actual usa un `docker-compose.yml` propio, con MQTT solo por 8883 (TLS) y otros nombres de variables.

## Primera vez
1. **DNS:** el dominio (`.me` o DuckDNS) debe apuntar a la IP del droplet. Sin eso Caddy no obtiene certificado.
2. **Firewall:** `sudo ./scripts/setup-server.sh` (abre 22, 80, 443, 8883).
3. **Secretos:** `cp .env.example .env && chmod 600 .env` y llénalo (`openssl rand -hex 24` para cada secreto).
   La llave de pey que se expuso en el chat debe estar **regenerada**; usa la nueva.
4. **Arrancar:** `docker compose up -d --build` y luego `docker compose --profile tools run --rm migrate`.
5. **Usuarios MQTT** (Mosquitto espera el certificado de Caddy; puede tardar un par de minutos):
   `./scripts/mqtt-user.sh backend "$(grep ^MQTT_PASSWORD .env | cut -d= -f2)"`
   `./scripts/mqtt-user.sh jetson` (anota el secreto para la Jetson)
6. **Webhook de pey:** `https://TU_DOMINIO/webhooks/pey`; el secreto de firma va en `PEY_WEBHOOK_SECRET`.
7. **Crear un módulo** (administración solo por túnel SSH):
   ```
   ssh -L 3000:localhost:3000 usuario@droplet
   curl -X POST localhost:3000/admin/modules -H "Authorization: Bearer $ADMIN_TOKEN" \
     -H 'content-type: application/json' -d '{"id":"cp-0001","name":"Demo ChidoPago"}'
   ./scripts/mqtt-user.sh cp-0001     # el secreto va al firmware del módulo
   ```
8. **Probar:** `curl https://TU_DOMINIO/health` → `{"ok":true}`; abre `https://TU_DOMINIO/demo`
   (con `DEMO_MODULE_ID=cp-0001`).

## Cuentas de banco de los negocios
Un negocio solo puede vincular módulos cuando su cuenta está `ACTIVE` en pey (la registra desde la app).
Los negocios creados antes de este cambio no tienen cuenta. Al de la demo se le asigna la de ChidoPago por el túnel SSH:
```
curl -X POST localhost:3000/admin/bank-account -H "Authorization: Bearer $ADMIN_TOKEN" \
  -H 'content-type: application/json' -d '{"businessNumber":"CP-00000"}'
```

## Pasar de la cuenta de pruebas a la real
pey no tiene un entorno de pruebas aparte: todo va a `api.pey.mx`. Lo que cambia es la cuenta que recibe.
1. En el portal de pey, sección Desarrollador, liga la API key a la cuenta real (o pon su id en `PEY_BANK_ACCOUNT_ID`).
   Si creas una llave nueva, cambia `PEY_API_KEY`, vuelve a crear el webhook en esa llave y pon su secreto en `PEY_WEBHOOK_SECRET`.
2. Cada QR cobra a la cuenta con la que se creó, así que hay que darle uno nuevo a cada módulo (le llega solo por MQTT):
   ```
   curl -X POST localhost:3000/admin/modules/cp-0001/qr -H "Authorization: Bearer $ADMIN_TOKEN"
   ```
   El QR viejo sigue vivo en pey (no se puede borrar), pero sus pagos ya no se acreditan a ningún módulo.
3. Prueba con un pago chico a la cuenta real y revisa: Webhook Logs en el portal, `/demo`, pulsos en el módulo y el depósito.

## Operación
- Logs: `docker compose logs -f backend mosquitto`.
- Respaldo: `./scripts/backup.sh` (ponlo en cron). Copia los respaldos fuera del servidor.
- Actualizar: `git pull && docker compose up -d --build` (y `migrate` si cambió el esquema).
- `prisma db push` no guarda historial de migraciones: antes de cambios destructivos haz un respaldo.
- El certificado lo renueva Caddy; Mosquitto se reinicia solo (≤ 6 h) para tomar el nuevo.

## Notas de diseño
- El backend habla con Mosquitto por un puerto **interno sin TLS** (`1883`, no publicado); módulos y Jetson usan 8883 con TLS.
- Se usa Mosquitto nativo (usuarios + ACL por patrón `%u`) en lugar de `mosquitto-go-auth`: ver `mosquitto/acl`.
- `/admin/*` responde 404 desde internet; solo existe en `127.0.0.1:3000` del servidor.
