#!/usr/bin/env bash
# Runs once, inside the primary container, while the database is first initialised (lab-only credentials).
set -euo pipefail
psql -v ON_ERROR_STOP=1 -U postgres -d brewbase <<'SQL'
CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'repl-lab-only';
CREATE TABLE orders (id bigint PRIMARY KEY, placed_at timestamptz NOT NULL DEFAULT now(), status text NOT NULL DEFAULT 'PENDING');
SQL
# allow the replication connection from other containers on the Compose network
echo "host replication replicator all scram-sha-256" >> "$PGDATA/pg_hba.conf"
