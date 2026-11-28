#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Uso: $0 <ruta-al-archivo.dump> [--confirmar]" >&2
  exit 1
fi

ARCHIVO="$1"
CONFIRMAR="${2:-}"

if [ ! -f "$ARCHIVO" ]; then
  echo "Error: no existe el archivo $ARCHIVO" >&2
  exit 1
fi

if [ "$CONFIRMAR" != "--confirmar" ]; then
  echo "Operación destructiva: reemplaza objetos en la base de destino." >&2
  echo "Vuelve a ejecutar pasando --confirmar como segundo argumento." >&2
  exit 1
fi

if [ -f "${ARCHIVO}.sha256" ]; then
  sha256sum -c "${ARCHIVO}.sha256" 2>/dev/null || shasum -a 256 -c "${ARCHIVO}.sha256"
fi

if [ -n "${PG_CONTAINER:-}" ]; then
  PG_USER="${POSTGRES_USER:-culturafit}"
  PG_DB="${POSTGRES_DB:-culturafit}"
  cat "$ARCHIVO" | docker exec -i "$PG_CONTAINER" pg_restore -U "$PG_USER" -d "$PG_DB" --clean --if-exists --no-owner --no-privileges
elif [ -n "${DATABASE_URL:-}" ]; then
  pg_restore --dbname="$DATABASE_URL" --clean --if-exists --no-owner --no-privileges "$ARCHIVO"
else
  echo "Error: define DATABASE_URL o PG_CONTAINER." >&2
  exit 1
fi

echo "Restauración completada desde $ARCHIVO"
