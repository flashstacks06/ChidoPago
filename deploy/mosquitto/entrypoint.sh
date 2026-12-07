#!/bin/sh
# Prepara certificados y archivos de acceso, arranca Mosquitto y lo reinicia cuando
# Caddy renueva el certificado (Mosquitto no lo relee solo).
set -eu
: "${DOMAIN:?falta DOMAIN}"

SRC="/caddy-data/caddy/certificates/acme-v02.api.letsencrypt.org-directory/$DOMAIN"
DST=/mosquitto/certs

# Esperar el certificado que obtiene Caddy (hasta 5 min)
i=0
until [ -f "$SRC/$DOMAIN.crt" ] && [ -f "$SRC/$DOMAIN.key" ]; do
  i=$((i + 1))
  if [ "$i" -gt 60 ]; then
    echo "No hay certificado de Caddy para $DOMAIN (¿el DNS apunta a este servidor?)" >&2
    exit 1
  fi
  sleep 5
done

mkdir -p "$DST" /mosquitto/auth
cp "$SRC/$DOMAIN.crt" "$DST/fullchain.pem"
cp "$SRC/$DOMAIN.key" "$DST/privkey.pem"
touch /mosquitto/auth/passwd
chown -R mosquitto:mosquitto "$DST" /mosquitto/auth /mosquitto/data
chmod 700 "$DST"
chmod 600 "$DST"/*.pem /mosquitto/auth/passwd

fingerprint() { cat "$SRC/$DOMAIN.crt" "$SRC/$DOMAIN.key" | sha256sum | cut -d' ' -f1; }
CURRENT="$(fingerprint)"

mosquitto -c /mosquitto/config/mosquitto.conf &
PID=$!
trap 'kill -TERM "$PID" 2>/dev/null || true' TERM INT
trap 'kill -HUP "$PID" 2>/dev/null || true' HUP   # recarga passwd/acl (scripts/mqtt-user.sh)

# Cada 6 h: si el certificado cambió, salir para que Docker reinicie el contenedor con el nuevo.
(
  while sleep 21600; do
    if [ "$(fingerprint)" != "$CURRENT" ]; then
      echo "Certificado renovado: reiniciando Mosquitto"
      kill -TERM "$PID"
      exit 0
    fi
  done
) &

rc=0
while kill -0 "$PID" 2>/dev/null; do
  wait "$PID" || rc=$?
done
exit "$rc"
