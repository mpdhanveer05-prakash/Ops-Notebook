#!/usr/bin/env bash
# C01-LAB12 setup = the "break script" for Part D of the lab. Ubuntu 24.04, no sudo needed.
# Starting point: ~/brewbase-mini holds your copy of brewbase-mini (a fresh copy is made if it is missing).
# It then simulates a colleague's "tidy-up" that leaves three faults behind:
#   1. a forgotten test web server now occupies port 8080
#   2. brewbase-mini is configured to listen on 127.0.0.1 only
#   3. brewbase-mini is configured to use port 8081, which the hypervisor does not forward
# Safe to run again: it stops what it started last time first.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mini="$here/../_shared/brewbase-mini/v1"   # the shared course copy of brewbase-mini v1
work="$HOME/brewbase-mini"
state="$work/.lab12"          # bookkeeping for cleanup.sh; not part of the puzzle

port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }
wait_port() { for _ in $(seq 50); do port_open "$1" && return 0; sleep 0.1; done; return 1; }

[[ -f "$mini/brewbase_mini.py" ]] || { echo "ERROR: $mini not found. Copy the whole labs folder, including _shared." >&2; exit 1; }
mkdir -p "$work" "$state"
for f in brewbase_mini.py brewbase_client.py; do
  [[ -f "$work/$f" ]] || cp "$mini/$f" "$work/$f"   # never overwrite your own edited copy
done
cp "$here/files/start-server.sh" "$work/start-server.sh"
chmod +x "$work/start-server.sh"

# Stop anything left from Part A or from an earlier run of this script.
[[ -f "$state/decoy.pid" ]] && kill "$(cat "$state/decoy.pid")" 2>/dev/null || true
pkill -f 'python3[^ ]* .*brewbase_mini\.py' 2>/dev/null || true   # python processes only, never your editor
for _ in $(seq 50); do { port_open 8080 || port_open 8081; } || break; sleep 0.1; done
if port_open 8080; then
  echo "ERROR: port 8080 is still in use by something this script did not start; stop it and rerun." >&2
  exit 1
fi

# Fault 1: an old test site, started by "someone" and forgotten, now owns port 8080 on all addresses.
mkdir -p "$work/old-test-site"
printf '<h1>Brewbase test page</h1>\n<p>Temporary page for the shop Wi-Fi test.</p>\n' >"$work/old-test-site/index.html"
nohup python3 -u -m http.server 8080 --bind 0.0.0.0 --directory "$work/old-test-site" \
  >"$state/decoy.log" 2>&1 </dev/null &
echo $! >"$state/decoy.pid"
wait_port 8080 || { echo "ERROR: could not start the test site" >&2; exit 1; }

# Faults 2 and 3: the new settings file used by start-server.sh.
cat >"$work/brewbase.env" <<'EOF'
# brewbase-mini settings, read by start-server.sh
BREWBASE_HOST=127.0.0.1
BREWBASE_PORT=8081
EOF

nohup "$work/start-server.sh" >"$work/server.log" 2>&1 </dev/null &
wait_port 8081 || { echo "ERROR: brewbase-mini did not start; see $work/server.log" >&2; exit 1; }

cat <<'EOF'

=== Ticket BB-1042 (Priority 2) =====================================================
"Since this morning the menu page at http://127.0.0.1:8080/menu on my computer shows
 an error page instead of the menu. A colleague tidied up the brewbase-mini setup
 yesterday: it now starts with ~/brewbase-mini/start-server.sh and its settings are
 in ~/brewbase-mini/brewbase.env. Nothing else changed, as far as we know."
=====================================================================================
Diagnose from the symptom. Fix every fault you find, then run: bash check.sh
EOF
