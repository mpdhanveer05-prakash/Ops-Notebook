#!/usr/bin/env bash
# C01-LAB15 setup: install and start PostgreSQL, then do Part A of the lab for you
# (brewbase role, brewbase database, menu_items table with 20 rows) and finish by running
# break.sh, which leaves the server in a broken state for Part B.
# Learners normally do Part A by hand (see README.md) and then run break.sh themselves.
# Running this script instead skips straight to the troubleshooting part. Safe to re-run.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="$HOME/c01-lab15"
LAB_PASSWORD="brewbase-lab"          # lab-only password, documented in README.md
export PGCLIENTENCODING=UTF8          # send and receive text as UTF-8 whatever the terminal locale
export PGOPTIONS="-c client_min_messages=warning"   # hide "table does not exist, skipping" notices

as_postgres() { (cd / && sudo -u postgres psql -X -q -v ON_ERROR_STOP=1 "$@"); }

wait_ready() {
  for _ in $(seq 1 30); do
    if pg_isready -q -h 127.0.0.1 -p 5432; then return 0; fi
    sleep 1
  done
  echo "PostgreSQL did not start listening on 127.0.0.1:5432 within 30 seconds" >&2
  return 1
}

# 1. Install PostgreSQL (Ubuntu 24.04's package installs PostgreSQL 16) unless a cluster already exists.
if ! command -v pg_lsclusters > /dev/null 2>&1 || [[ -z $(pg_lsclusters -h 2> /dev/null) ]]; then
  echo "Installing PostgreSQL (needs sudo)..."
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq postgresql
fi

# 2. Start the server and wait until it accepts TCP connections.
sudo systemctl start postgresql
wait_ready

# 3. Part A: the brewbase role (user) and database. \gexec runs each CREATE only when the object is missing.
as_postgres <<SQL
SELECT 'CREATE ROLE brewbase LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'brewbase')\gexec
ALTER ROLE brewbase WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE PASSWORD '$LAB_PASSWORD';
SELECT 'CREATE DATABASE brewbase OWNER brewbase' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'brewbase')\gexec
SQL

# 4. Part A: the menu table, created and filled by the brewbase user over TCP, exactly as a client would.
mkdir -p "$WORK"
cp "$LAB_DIR/files/brewbase_menu.sql" "$LAB_DIR/files/menu.csv" "$WORK/"
PGPASSWORD="$LAB_PASSWORD" psql -X -q -v ON_ERROR_STOP=1 -h 127.0.0.1 -p 5432 -U brewbase -d brewbase \
  -f "$WORK/brewbase_menu.sql"
rows=$(PGPASSWORD="$LAB_PASSWORD" psql -X -tA -h 127.0.0.1 -p 5432 -U brewbase -d brewbase \
  -c "SELECT count(*) FROM menu_items")
echo "Part A done: brewbase can log in and menu_items has $rows rows."

# 5. Part B starts broken.
bash "$LAB_DIR/break.sh"
