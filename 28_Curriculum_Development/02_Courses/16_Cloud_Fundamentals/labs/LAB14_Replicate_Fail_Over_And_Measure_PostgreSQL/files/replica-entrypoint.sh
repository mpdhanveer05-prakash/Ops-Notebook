#!/usr/bin/env bash
# Replica container entrypoint: on first start copy the primary with pg_basebackup (-R writes the standby settings), then start PostgreSQL.
set -euo pipefail
PGDATA=/var/lib/postgresql/data
if [ ! -s "$PGDATA/PG_VERSION" ]; then
  rm -rf "${PGDATA:?}"/* "${PGDATA:?}"/.[!.]* 2>/dev/null || true
  pg_basebackup -d "host=primary user=replicator password=repl-lab-only application_name=replica1" -D "$PGDATA" -R -X stream
  chown -R postgres:postgres "$PGDATA"
  chmod 700 "$PGDATA"
fi
exec docker-entrypoint.sh postgres -c hot_standby=on
