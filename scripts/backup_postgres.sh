#!/usr/bin/env bash
set -euo pipefail

DESTINO="${BACKUP_DIR:-./backups}"
RETENCION_DIAS="${RETENCION_DIAS:-14}"
SERVICIO_PG="${PG_CONTAINER:-}"
FECHA="$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$DESTINO"

ARCHIVO="${DESTINO}/culturafit_${FECHA}.dump"

if [ -n "$SERVICIO_PG" ]; then
  PG_USER="${POSTGRES_USER:-culturafit}"
  PG_DB="${POSTGRES_DB:-culturafit}"
  docker exec "$SERVICIO_PG" pg_dump -U "$PG_USER" -d "$PG_DB" --format=custom --compress=9 > "$ARCHIVO"
elif [ -n "${DATABASE_URL:-}" ]; then
  pg_dump "$DATABASE_URL" --format=custom --compress=9 --file="$ARCHIVO"
else
  echo "Error: define DATABASE_URL o PG_CONTAINER." >&2
  exit 1
fi

sha256sum "$ARCHIVO" > "${ARCHIVO}.sha256" 2>/dev/null || shasum -a 256 "$ARCHIVO" > "${ARCHIVO}.sha256"
echo "Backup generado: $ARCHIVO"

if [ -n "${R2_BACKUP_BUCKET:-}" ] && [ -n "${R2_ENDPOINT:-}" ] && command -v aws >/dev/null 2>&1; then
  aws s3 cp "$ARCHIVO" "s3://${R2_BACKUP_BUCKET}/postgres/$(basename "$ARCHIVO")" --endpoint-url "$R2_ENDPOINT"
  aws s3 cp "${ARCHIVO}.sha256" "s3://${R2_BACKUP_BUCKET}/postgres/$(basename "$ARCHIVO").sha256" --endpoint-url "$R2_ENDPOINT"
  echo "Backup subido a R2 (${R2_BACKUP_BUCKET})."
fi

find "$DESTINO" -type f \( -name "culturafit_*.dump" -o -name "culturafit_*.dump.sha256" \) -mtime "+${RETENCION_DIAS}" -delete
