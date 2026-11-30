#!/bin/sh
set -e

if [ -d /app/uploads-seed ]; then
  mkdir -p /app/uploads
  cp -rn /app/uploads-seed/. /app/uploads/ 2>/dev/null || true
fi

if [ "${AUTO_MIGRAR:-false}" = "true" ]; then
  /app/migrate \
    -migraciones /app/database/migrations \
    -dir-seeds /app/database/seeds \
    -seeds "${AUTO_SEEDS:-catalogos,ubigeo}"
fi

exec /app/api
