#!/usr/bin/env bash
# C15-LAB06 check: prints PASS/FAIL lines; exits non-zero if any check fails.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab06}"
CLUSTER=c15-lab06
FAILED=0
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1
N="kubectl -n lab06"

$N get configmap brewbase-config >/dev/null 2>&1 && pass "ConfigMap brewbase-config exists" || fail "ConfigMap brewbase-config missing"
st=$($N get secret brewbase-db -o jsonpath='{.type}' 2>/dev/null)
[ "$st" = "Opaque" ] && pass "Secret brewbase-db exists (type Opaque)" || fail "Secret brewbase-db missing or not Opaque (type '$st')"

# No credentials in the Deployment specs.
bad=$($N get deploy -o json | python3 -c '
import json,sys,re
d=json.load(sys.stdin)
for dep in d["items"]:
    for c in dep["spec"]["template"]["spec"]["containers"]:
        for e in c.get("env",[]):
            if "value" in e and (re.search(r"PASS|USER|SECRET|TOKEN",e["name"],re.I) or "lab-only" in e["value"]):
                print(dep["metadata"]["name"]+":"+e["name"])
')
[ -z "$bad" ] && pass "no credentials in Deployment specs" || fail "literal credentials still in: $bad"
$N get deploy -o json | grep -q 'lab-only-not-a-real-secret' && fail "the password string still appears in a Deployment" || pass "password string absent from Deployments"

# Secret references present.
refs=$($N get deploy -o jsonpath='{range .items[*]}{.spec.template.spec.containers[0].env[*].valueFrom.secretKeyRef.name}{" "}{end}')
case "$refs" in *brewbase-db*brewbase-db*) pass "both Deployments read credentials from the Secret";; *) fail "Deployments do not both reference the Secret brewbase-db";; esac

# Pods report their own name (Downward API), the current file setting and the current env setting.
want_banner=$($N get configmap brewbase-config -o jsonpath='{.data.settings\.json}' | tr -d ' \n\r')
want_mode=$($N get configmap brewbase-config -o jsonpath='{.data.APP_MODE}')
case "$want_banner" in *autumn*) pass "ConfigMap carries the new banner setting";; *) fail "ConfigMap settings.json does not contain banner autumn";; esac
[ "$want_mode" = "live" ] && pass "ConfigMap APP_MODE is live" || fail "ConfigMap APP_MODE is '$want_mode', expected live"

for p in $($N get pods -o name | sed 's#pod/##'); do
  env_txt=$($N exec "$p" -- wget -qO- localhost:3000/env.txt 2>/dev/null)
  set_txt=$($N exec "$p" -- wget -qO- localhost:3000/settings.json 2>/dev/null | tr -d ' \n\r')
  case "$env_txt" in *"pod=$p "*) pass "$p reports its own name";; *) fail "$p does not report its own pod name (got '$env_txt')";; esac
  case "$env_txt" in *"mode=$want_mode"*) pass "$p env APP_MODE is $want_mode";; *) fail "$p env still has an old APP_MODE (restart the Deployment)";; esac
  [ "$set_txt" = "$want_banner" ] && pass "$p serves the current settings.json" || fail "$p serves a stale settings.json (wait up to two minutes for propagation)"
done

[ -s "$WORK_DIR/notes.md" ] && pass "notes.md written" || fail "notes.md missing: write which changes reached running pods without a restart"

[ "$FAILED" = "0" ] && { echo "All checks passed."; exit 0; } || { echo "Some checks failed."; exit 1; }
