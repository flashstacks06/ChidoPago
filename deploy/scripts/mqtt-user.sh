#!/bin/sh
# Alta o cambio de secreto de un usuario MQTT (un módulo, "backend" o "jetson").
#   ./scripts/mqtt-user.sh cp-0001            # genera un secreto y lo imprime UNA vez
#   ./scripts/mqtt-user.sh backend "$MQTT_PASSWORD"
# Corre en el servidor, dentro de deploy/. El secreto del módulo va a su src/secrets.h (o por BLE).
set -eu
NAME="${1:?uso: mqtt-user.sh <usuario> [secreto]}"
case "$NAME" in
  *[!a-z0-9-]* | "") echo "Usuario inválido: solo a-z, 0-9 y guion" >&2; exit 1 ;;
esac
GENERATED=0
if [ -z "${2:-}" ]; then
  SECRET="$(openssl rand -hex 24)"
  GENERATED=1
else
  SECRET="$2"
fi
cd "$(dirname "$0")/.."
docker compose exec -T -u mosquitto mosquitto mosquitto_passwd -b /mosquitto/auth/passwd "$NAME" "$SECRET"
docker compose kill -s HUP mosquitto   # recarga el archivo sin cortar conexiones
echo "Usuario '$NAME' listo."
[ "$GENERATED" = 1 ] && echo "Secreto (guárdalo ahora, no se vuelve a mostrar): $SECRET"
exit 0
