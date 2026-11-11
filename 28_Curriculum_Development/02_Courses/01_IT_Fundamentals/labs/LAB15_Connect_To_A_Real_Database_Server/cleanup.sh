#!/usr/bin/env bash
# C01-LAB15 cleanup: drop the brewbase database and roles, remove ~/c01-lab15 and the brewbase
# lines in ~/.pgpass. PostgreSQL itself stays installed so later lessons can reuse it; remove it
# completely with:  sudo apt purge -y 'postgresql*' && sudo apt autoremove -y
set -euo pipefail

WORK="$HOME/c01-lab15"

if command -v pg_lsclusters > /dev/null 2>&1 && [[ -n $(pg_lsclusters -h 2> /dev/null) ]]; then
  sudo systemctl start postgresql
  for _ in $(seq 1 30); do
    if pg_isready -q -h 127.0.0.1 -p 5432; then break; fi
    sleep 1
  done
  # WITH (FORCE) disconnects any psql session still open on the database (PostgreSQL 13 and later).
  (cd / && sudo -u postgres psql -X -q -v ON_ERROR_STOP=1 \
    -c "DROP DATABASE IF EXISTS brewbase WITH (FORCE)" \
    -c "DROP ROLE IF EXISTS brewbase_reader" \
    -c "DROP ROLE IF EXISTS brewbase")
  echo "Dropped database brewbase and roles brewbase, brewbase_reader (if they existed)"
fi

if [[ -f $HOME/.pgpass ]]; then
  sed -i '/:brewbase:/d' "$HOME/.pgpass"
  if [[ ! -s $HOME/.pgpass ]]; then rm -f "$HOME/.pgpass"; fi
fi

rm -rf "$WORK"
echo "Removed $WORK"
