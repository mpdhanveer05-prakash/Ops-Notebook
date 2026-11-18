#!/usr/bin/env bash
# C11-LAB12 check: PASS/FAIL lines, non-zero exit on any failure. Needs the organisation folder from README step 3
# (the folder is expected to be named "brewbase" and to contain the repositories orders-api and inventory-api).
set -uo pipefail
LAB11="${LAB11_DIR:-$HOME/c11-lab11}"
cd "$LAB11" 2>/dev/null || { echo "FAIL $LAB11 missing"; exit 1; }
set -a; . ./.env; set +a
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
J()   { curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/$1"; }

for repo in orders-api inventory-api; do
  base="job/brewbase/job/$repo"
  jobs=$(J "$base/api/json?tree=jobs[name,color]" 2>/dev/null | tr -d ' ')
  if [ -z "$jobs" ]; then bad "$repo: multibranch project not found at $base"; continue; fi
  echo "$jobs" | grep -q '"name":"main"' && ok "$repo: branch main has a job" || bad "$repo: no job for main"
  echo "$jobs" | grep -q 'feature%2Fadd-notes\|feature/add-notes' && ok "$repo: feature branch has its own job" || bad "$repo: no job for the feature branch"
  echo "$jobs" | grep -q '"name":"PR-' && ok "$repo: the pull request has its own job" || bad "$repo: no PR job"
  res=$(J "$base/job/main/lastBuild/api/json?tree=result" 2>/dev/null | tr -d ' ')
  echo "$res" | grep -q SUCCESS && ok "$repo: main built successfully" || bad "$repo: main did not build successfully ($res)"
  log=$(J "$base/job/main/lastBuild/consoleText" 2>/dev/null)
  if [ -n "$log" ] && ! echo "$log" | grep -qF "$DEPLOY_TOKEN"; then ok "$repo: the deploy token is not in the console log"; else bad "$repo: log missing or contains the deploy token"; fi
done
status=$(curl -fsS -u "brewadmin:$GITEA_PASSWORD" "http://localhost:3000/api/v1/repos/brewadmin/orders-api/commits/main/status" 2>/dev/null | tr -d ' ')
echo "$status" | grep -q '"state":"success"' && ok "Gitea shows a success status on the orders-api main commit" || bad "no success status in Gitea for orders-api main"
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
