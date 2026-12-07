#!/bin/sh
# Respaldo diario de Postgres a deploy/backups (guarda 14 días). Ejemplo de cron:
#   0 4 * * * /opt/chidopago/deploy/scripts/backup.sh
# Copia los respaldos FUERA del servidor de vez en cuando.
set -eu
cd "$(dirname "$0")/.."
mkdir -p backups
OUT="backups/chidopago-$(date +%Y%m%d-%H%M%S).sql.gz"
docker compose exec -T postgres pg_dump -U chidopago chidopago | gzip > "$OUT"
chmod 600 "$OUT"
find backups -name 'chidopago-*.sql.gz' -mtime +14 -delete
echo "Respaldo: $OUT"
