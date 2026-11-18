#!/usr/bin/env bash
# C11-LAB11 check: prints PASS/FAIL lines, exits non-zero on any failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab11}"
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL lab folder $LAB_DIR missing (run setup.sh)"; exit 1; }
set -a; . ./.env; set +a
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
J()   { curl -fsS -u "admin:$JENKINS_ADMIN_PASSWORD" "http://localhost:8080/$1"; }
lastnum() { J "job/orders-api-test/api/json?tree=lastBuild[number]" 2>/dev/null | sed -n 's/.*"number":\([0-9]*\).*/\1/p'; }

code=$(curl -s -o /dev/null -w '%{http_code}' http://localhost:8080/api/json)
if [ "$code" = 403 ] || [ "$code" = 401 ]; then ok "anonymous access refused (HTTP $code)"; else bad "anonymous access returned HTTP $code, expected 401 or 403"; fi
if J "api/json?tree=numExecutors" | grep -q '"numExecutors":0'; then ok "controller has zero executors"; else bad "controller has executors"; fi
nodes=$(J "computer/api/json?tree=computer[displayName,offline]" | tr -d ' ')
for n in agent-node agent-dotnet; do
  if echo "$nodes" | grep -q "\"displayName\":\"$n\",\"offline\":false"; then ok "$n is online"; else bad "$n is not online"; fi
done
if J "api/json?tree=jobs[name]" | grep -q orders-api-test; then ok "job orders-api-test exists (created by JCasC)"; else bad "job orders-api-test missing"; fi
if J "pluginManager/api/json?depth=1&tree=plugins[shortName]" | grep -q '"shortName":"configuration-as-code"'; then ok "Configuration as Code plugin installed"; else bad "Configuration as Code plugin missing"; fi

before=$(lastnum); before=${before:-0}
cd orders-api-work || exit 1
echo "// touched $(date +%s)" >> server.js
git -c user.name=lab -c user.email=lab@example.test commit -q -am "trigger a build"
git push -q "http://brewadmin:${GITEA_PASSWORD}@localhost:3000/brewadmin/orders-api.git" main
cd ..
built=""
n=0
for _ in $(seq 1 40); do
  n=$(lastnum); n=${n:-0}
  if [ "$n" -gt "$before" ]; then
    res=$(J "job/orders-api-test/$n/api/json?tree=result,builtOn" | tr -d ' ')
    case "$res" in *'"result":"SUCCESS"'*) built="$res"; break;; esac
  fi
  sleep 5
done
if [ -n "$built" ]; then ok "a push to Gitea triggered successful build #$n"; else bad "no successful build after a push"; fi
if echo "$built" | grep -q '"builtOn":"agent-node"'; then ok "the build ran on agent-node, not on the controller"; else bad "the build did not run on agent-node"; fi
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
