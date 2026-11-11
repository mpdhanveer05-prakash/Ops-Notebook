#!/usr/bin/env bash
# C01-LAB15 break script. Run it after Part A, then diagnose what it did from the error
# messages alone. Do not read the rest of this file until you have fixed both faults.
set -euo pipefail

as_postgres() { (cd / && sudo -u postgres psql -X -q -v ON_ERROR_STOP=1 "$@"); }

if ! pg_isready -q -h 127.0.0.1 -p 5432; then
  echo "PostgreSQL is not accepting connections. Finish Part A (server running, brewbase user and database) first." >&2
  exit 1
fi

# Fault 1: someone "rotated" the application's password and told nobody. The new value is random and not saved.
secret=$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')
as_postgres -c "ALTER ROLE brewbase PASSWORD '$secret'"

# Fault 2: the database server was stopped for "maintenance" and never started again.
sudo systemctl stop postgresql

echo "The Brewbase database server has been broken in two ways."
echo "Start Part B: connect as in Part A and read the error message carefully."
