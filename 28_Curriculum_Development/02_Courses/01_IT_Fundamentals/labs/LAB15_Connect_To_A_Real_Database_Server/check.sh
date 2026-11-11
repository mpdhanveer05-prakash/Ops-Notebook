#!/usr/bin/env bash
# C01-LAB15 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check that brewbase can connect and read the menu
#        bash check.sh --cleaned  confirm cleanup.sh removed the database, the roles and ~/c01-lab15
set -euo pipefail

WORK="$HOME/c01-lab15"
LAB_PASSWORD="brewbase-lab"
export PGCLIENTENCODING=UTF8
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
finish() {
  echo
  if [[ $fails -eq 0 ]]; then echo "All checks passed."; else echo "$fails check(s) failed."; fi
  [[ $fails -eq 0 ]]
  exit
}

# Run one query as the brewbase user over TCP, the way an application connects. Prints the result or the error.
as_brewbase() {
  PGPASSWORD="$LAB_PASSWORD" PGCONNECT_TIMEOUT=5 \
    psql -X -tA -h 127.0.0.1 -p 5432 -U brewbase -d brewbase -c "$1" 2>&1
}

server_up() { command -v pg_isready > /dev/null 2>&1 && pg_isready -q -h 127.0.0.1 -p 5432; }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $WORK ]]; then fail "$WORK still exists"; else pass "$WORK has been removed"; fi
  if [[ -f $HOME/.pgpass ]] && grep -q ':brewbase:' "$HOME/.pgpass"; then
    fail "$HOME/.pgpass still has a line for the brewbase database"
  else
    pass "$HOME/.pgpass has no brewbase lines"
  fi
  if server_up; then
    left=$(cd / && sudo -u postgres psql -X -tA -c \
      "SELECT (SELECT count(*) FROM pg_database WHERE datname = 'brewbase')
            + (SELECT count(*) FROM pg_roles WHERE rolname IN ('brewbase', 'brewbase_reader'))")
    if [[ $left == 0 ]]; then pass "database brewbase and roles brewbase, brewbase_reader are gone"
    else fail "the brewbase database or roles still exist"; fi
  elif command -v pg_lsclusters > /dev/null 2>&1; then
    fail "PostgreSQL is installed but not running, so the database cleanup cannot be confirmed"
  else
    pass "PostgreSQL is not installed, so no brewbase database can remain"
  fi
  finish
fi

# 1. The client program exists.
if command -v psql > /dev/null 2>&1; then
  pass "psql is installed"
else
  fail "psql is not installed (sudo apt install -y postgresql)"
  finish
fi

# 2. Something accepts connections on the PostgreSQL port.
if server_up; then
  pass "PostgreSQL accepts connections on 127.0.0.1:5432"
else
  fail "nothing accepts connections on 127.0.0.1:5432 (is the server running? systemctl status postgresql)"
  finish
fi

# 3. The application user can log in with the documented password over TCP.
who=$(as_brewbase "SELECT current_user") || true
if [[ $who == brewbase ]]; then
  pass "brewbase logs in to database brewbase over TCP with the lab password"
else
  fail "brewbase cannot log in: $(echo "$who" | head -n 1)"
  finish
fi

# 4. The data is there and intact.
rows=$(as_brewbase "SELECT count(*) FROM menu_items") || true
if [[ $rows == 20 ]]; then pass "SELECT on menu_items returns 20 rows"
else fail "menu_items should have 20 rows, got: $(echo "$rows" | head -n 1)"; fi

name6=$(as_brewbase "SELECT name FROM menu_items WHERE item_id = 6") || true
if [[ $name6 == "Café au lait" ]]; then pass "item 6 is 'Café au lait' with the accent intact"
else fail "item 6 should be 'Café au lait', got: $(echo "$name6" | head -n 1)"; fi

pk=$(as_brewbase "SELECT count(*) FROM information_schema.table_constraints
                  WHERE table_name = 'menu_items' AND constraint_type = 'PRIMARY KEY'") || true
if [[ $pk == 1 ]]; then pass "menu_items has a primary key"
else fail "menu_items has no primary key (recreate it with brewbase_menu.sql)"; fi

# 5. Least privilege: the application user is not a superuser.
su=$(as_brewbase "SELECT rolsuper FROM pg_roles WHERE rolname = current_user") || true
if [[ $su == f ]]; then pass "brewbase is not a superuser"
else fail "brewbase should not be a superuser (ALTER ROLE brewbase NOSUPERUSER)"; fi

# 6. The incident note names both errors.
if [[ ! -f $WORK/notes.txt ]]; then
  fail "$WORK/notes.txt is missing (write your incident note there)"
else
  if grep -qi 'refused' "$WORK/notes.txt"; then pass "notes.txt mentions the 'connection refused' error"
  else fail "notes.txt does not mention the 'connection refused' error"; fi
  if grep -qi 'authentication' "$WORK/notes.txt"; then pass "notes.txt mentions the 'password authentication failed' error"
  else fail "notes.txt does not mention the 'password authentication failed' error"; fi
fi

finish
