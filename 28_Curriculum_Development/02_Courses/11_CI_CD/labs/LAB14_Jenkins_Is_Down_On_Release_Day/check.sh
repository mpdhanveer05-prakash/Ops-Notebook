#!/usr/bin/env bash
# C11-LAB14 check: PASS/FAIL lines. After setup.sh it must FAIL; after the fixes (or solution.sh) it must PASS.
set -uo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab14}"
cd "$LAB11" 2>/dev/null || { echo "FAIL $LAB11 missing"; exit 1; }
set -a; . ./.env; set +a
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
J()   { curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/$1" 2>/dev/null; }

if J "computer/api/json?tree=computer[displayName,offline]" | tr -d ' ' | grep -q '"displayName":"agent-node","offline":false'; then ok "agent-node is online"; else bad "agent-node is offline"; fi
if docker compose exec -T jenkins test -e /var/jenkins_home/plugins/broken-plugin.jpi 2>/dev/null; then bad "the incompatible plugin is still installed"; else ok "the incompatible plugin is gone"; fi
if docker compose exec -T jenkins test -d /var/jenkins_home/old-workspaces 2>/dev/null; then bad "the disk hog is still in JENKINS_HOME"; else ok "the disk hog is gone"; fi
n=$(J "job/orders-api-test/api/json?tree=builds[number]" | grep -o '"number"' | wc -l)
if [ "${n:-0}" -ge 1 ]; then ok "orders-api-test is restored with $n build(s) of history"; else bad "orders-api-test is missing or has no history"; fi
if J "job/release-notes/lastSuccessfulBuild/api/json?tree=number" | grep -q number; then ok "release-notes builds successfully"; else bad "release-notes has no successful build"; fi
q=$(J "queue/api/json?tree=items[id]" | grep -o '"id"' | wc -l)
if [ "${q:-0}" -eq 0 ]; then ok "the build queue is empty"; else bad "$q build(s) still queued"; fi
if [ -f "$LAB_DIR/INCIDENT.md" ] && grep -qi 'prevention' "$LAB_DIR/INCIDENT.md" && [ "$(grep -c '^- ' "$LAB_DIR/INCIDENT.md")" -ge 3 ]; then ok "incident note lists prevention steps"; else bad "INCIDENT.md missing, or fewer than three prevention bullets"; fi
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
