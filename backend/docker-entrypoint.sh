#!/bin/sh
set -e

if [ "${AUTO_MIGRAR:-false}" = "true" ]; then
  /app/migrate \
    -migraciones /app/database/migrations \
    -dir-seeds /app/database/seeds \
    -seeds "${AUTO_SEEDS:-catalogos,ubigeo}"
fi

exec /app/api
