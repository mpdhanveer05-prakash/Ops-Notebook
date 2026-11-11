#!/usr/bin/env bash
# C01-LAB15 reference solution for Part B: what a learner would type, as a script.
set -euo pipefail

WORK="$HOME/c01-lab15"
LAB_PASSWORD="brewbase-lab"
export PGCLIENTENCODING=UTF8

# Fault 1 - "Connection refused": nothing listens on 127.0.0.1:5432 because the server is stopped.
# Evidence: pg_isready says "no response"; systemctl status postgresql says "inactive (dead)".
sudo systemctl start postgresql
for _ in $(seq 1 30); do
  if pg_isready -q -h 127.0.0.1 -p 5432; then break; fi
  sleep 1
done
pg_isready -h 127.0.0.1 -p 5432

# Fault 2 - "password authentication failed for user "brewbase"": the server runs and the user exists,
# but the stored password no longer matches. Reset it as the postgres superuser, who logs in through the
# local socket with peer authentication and needs no password. (Interactively, prefer
# "sudo -u postgres psql" and then "\password brewbase", which keeps the password out of shell history.)
(cd / && sudo -u postgres psql -X -q -v ON_ERROR_STOP=1 -c "ALTER ROLE brewbase PASSWORD '$LAB_PASSWORD'")

# Verify from the client's point of view, exactly as the application connects.
PGPASSWORD="$LAB_PASSWORD" psql -X -h 127.0.0.1 -p 5432 -U brewbase -d brewbase \
  -c "SELECT item_id, name, price_cents FROM menu_items ORDER BY item_id LIMIT 5;"

# A short incident note.
mkdir -p "$WORK"
cat > "$WORK/notes.txt" <<'NOTE'
Incident note - C01-LAB15
Symptom: psql -h 127.0.0.1 -U brewbase -d brewbase failed with "Connection refused".
Fault 1: the PostgreSQL server was stopped (pg_isready: no response; systemctl status: inactive).
  Fix: sudo systemctl start postgresql. Verified with pg_isready: accepting connections.
Fault 2: after the start, login failed with "password authentication failed for user brewbase".
  The server log showed the same FATAL line, so the request reached the server and only the password was wrong.
  Fix: reset the password as the postgres superuser (\password brewbase).
Verification: psql as brewbase over TCP returns the 20-row menu.
Prevention: change application passwords through a recorded change that also updates the application's
  configuration, and alert when the database stops accepting connections.
NOTE
echo "Solution applied; incident note written to $WORK/notes.txt"
