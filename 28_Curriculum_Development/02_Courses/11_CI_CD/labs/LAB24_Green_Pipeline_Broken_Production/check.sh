#!/usr/bin/env bash
# C11-LAB24 check: replays the four faults and expects the pipeline to catch each one. About 6 minutes.
# After setup.sh this MUST fail (the faults are live); after solution.sh it must pass. Run it once per setup:
# it publishes images and changes the live colour.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab24}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }
ACCEPT='application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.docker.distribution.manifest.list.v2+json'
has_tag() { curl -sI -H "Accept: $ACCEPT" "http://localhost:5000/v2/orders-api/manifests/$1" | grep -qi '^docker-content-digest'; }
public_version() { curl -fs --max-time 5 http://127.0.0.1:8080/version | sed -n 's/.*"version": "\([^"]*\)".*/\1/p'; }
run() { timeout 400 "$@" > "check-$(basename "$1").log" 2>&1; }
for t in v2 v3; do has_tag "$t" || ./pipeline/publish.sh "$t" >/dev/null 2>&1; done
[ "$(public_version)" = "v1" ] && pass "start: v1 is live" || fail "start: public version is $(public_version), expected v1"

# --- Fault C: the canary analysis ---
if run ./pipeline/canary-check.sh v2; then pass "C: a good canary (v2) passes the analysis"; else fail "C: a good canary should pass (see check-canary-check.sh.log)"; fi
if run ./pipeline/canary-check.sh v3-bad; then fail "C: a canary with 100 percent errors (v3-bad) passed the analysis"; else pass "C: a canary with 100 percent errors is rejected"; fi
if ANALYSIS_JOB=orders run ./pipeline/canary-check.sh v2; then fail "C: a query that matches no series (wrong job label) passed"; else pass "C: a query that matches no series fails the analysis"; fi

# --- Faults A and B: the switch and the long-lived connection ---
rm -f dashboard.log
./dashboard.sh > /dev/null 2>&1 &
DASH=$!
sleep 3
if run ./pipeline/release-bluegreen.sh v2; then pass "A: release of v2 exited 0"; else fail "A: release of v2 failed (see check-release-bluegreen.sh.log)"; fi
[ "$(public_version)" = "v2" ] && pass "A: after the switch the router really serves v2" || fail "A: the pipeline says released but the router serves $(public_version)"
sleep 45
last="$(tail -n 1 dashboard.log 2>/dev/null)"
[ "$last" = "v2" ] && pass "B: the long-lived dashboard stream moved to v2 within 45 s" || fail "B: the dashboard stream still shows ${last:-nothing} 45 s after the switch"
kill "$DASH" 2>/dev/null
pkill -f 'events.n=600' 2>/dev/null
printf 'this_is_not_a_directive;\n' > nginx/conf.d/zz-broken.conf
if run ./pipeline/release-bluegreen.sh v3; then fail "A: a release succeeded although nginx -t rejects the configuration"; else pass "A: a release fails when nginx -t rejects the configuration"; fi
rm -f nginx/conf.d/zz-broken.conf
[ "$(public_version)" = "v2" ] && pass "A: users stayed on v2 during the failed release" || fail "A: public version is $(public_version) after the failed release"

# --- Fault D: mutable tags ---
docker tag orders-api:v3-bad orders-api:v2
if run ./pipeline/publish.sh v2; then fail "D: publishing different content under the existing tag v2 was allowed"; else pass "D: an existing tag cannot be overwritten"; fi
docker tag orders-api:v3-bad localhost:5000/orders-api:v1 && docker push -q localhost:5000/orders-api:v1 >/dev/null 2>&1
docker tag orders-api:v3-bad localhost:5000/orders-api:stable && docker push -q localhost:5000/orders-api:stable >/dev/null 2>&1
if run ./pipeline/rollback.sh; then pass "D: rollback exited 0"; else fail "D: rollback failed (see check-rollback.sh.log)"; fi
[ "$(public_version)" = "v1" ] && pass "D: rollback restored the known-good v1 although its tag was overwritten" || fail "D: after rollback the router serves $(public_version), expected v1"

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
