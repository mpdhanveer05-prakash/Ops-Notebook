#!/usr/bin/env bash
# C15-LAB07 check: prints PASS/FAIL lines; exits non-zero if any check fails. Must FAIL right after setup.sh.
# OBSERVE_SECONDS (default 90) is how long restarts are watched; use 300 for the full five-minute requirement.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab07}"
CLUSTER=c15-lab07
OBSERVE_SECONDS="${OBSERVE_SECONDS:-90}"
FAILED=0
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" && pass "cluster $CLUSTER exists" || { fail "cluster $CLUSTER does not exist"; exit 1; }
kubectl config use-context "kind-$CLUSTER" >/dev/null 2>&1
N="kubectl -n lab07"

restarts() {
  $N get pods -o jsonpath='{range .items[*]}{.status.containerStatuses[*].restartCount}{"\n"}{end}' 2>/dev/null | awk '{s+=$1} END{print s+0}'
}

# 1. Every Deployment fully available (includes the quota-blocked worker).
for d in orders-api inventory-api web worker; do
  want=$($N get deploy "$d" -o jsonpath='{.spec.replicas}' 2>/dev/null)
  have=$($N get deploy "$d" -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
  if [ -n "$want" ] && [ "${have:-0}" = "$want" ]; then pass "$d is ready ($have/$want)"; else fail "$d is not ready (${have:-0}/${want:-?})"; fi
done

# 2. Requests and limits on every container (no BestEffort workloads), and requests not above limits.
res_report=$($N get deploy -o json | python3 -c "
import json,sys
def q(v):
    v=str(v)
    for s,m in (('Gi',2**30),('Mi',2**20),('Ki',1024),('m',0.001)):
        if v.endswith(s): return float(v[:-len(s)])*m
    return float(v)
d=json.load(sys.stdin)
for dep in d['items']:
    for c in dep['spec']['template']['spec']['containers']:
        r=c.get('resources',{})
        for k in ('requests','limits'):
            for res in ('cpu','memory'):
                if res not in r.get(k,{}): print('missing '+dep['metadata']['name']+':'+k+'.'+res)
        for res in ('cpu','memory'):
            if res in r.get('requests',{}) and res in r.get('limits',{}) and q(r['requests'][res])>q(r['limits'][res]):
                print('request-above-limit '+dep['metadata']['name']+':'+res)
")
if [ -z "$res_report" ]; then pass "requests and limits set for cpu and memory on every container, requests not above limits"; else fail "resource settings: $(echo $res_report | tr '\n' ' ')"; fi

# 3. The liveness probe targets the port the application listens on.
lp=$($N get deploy orders-api -o jsonpath='{.spec.template.spec.containers[0].livenessProbe.httpGet.port}' 2>/dev/null)
if [ "$lp" = "3000" ]; then pass "orders-api liveness probe checks port 3000"; else fail "orders-api liveness probe port is '$lp', the app listens on 3000"; fi

# 4. All pods Running, then observe restarts under load.
notrun=$($N get pods --no-headers 2>/dev/null | awk '$3 != "Running"' | wc -l)
if [ "$notrun" = "0" ]; then pass "all pods Running"; else fail "$notrun pod(s) not Running"; fi
before=$(restarts)
fails=0; total=0
end=$(( $(date +%s) + OBSERVE_SECONDS ))
while [ "$(date +%s)" -lt "$end" ]; do
  for target in orders-api:3000 inventory-api:5000 web:80; do
    total=$((total+1))
    $N exec loadgen -- wget -q -T 2 -O /dev/null "http://$target/healthz" >/dev/null 2>&1 \
      || $N exec loadgen -- wget -q -T 2 -O /dev/null "http://$target/" >/dev/null 2>&1 || fails=$((fails+1))
  done
  sleep 3
done
after=$(restarts)
if [ "$fails" = "0" ]; then pass "all $total requests through the Services succeeded"; else fail "$fails of $total requests failed"; fi
if [ "$after" = "$before" ]; then pass "no restarts during the ${OBSERVE_SECONDS}s observation (total restarts $after)"; else fail "restarts increased from $before to $after during observation"; fi
oom=$($N get pods -o jsonpath='{range .items[*]}{.status.containerStatuses[*].lastState.terminated.reason}{"\n"}{end}' 2>/dev/null | grep -c OOMKilled)
if [ "$oom" = "0" ]; then pass "no OOMKilled containers"; else fail "$oom container(s) record an OOMKilled termination"; fi

# 5. Incident note.
ok=1
for s in Symptom Causes Fix Prevention; do grep -q "^## $s" "$WORK_DIR/incident.md" 2>/dev/null || ok=0; done
if [ "$ok" = "1" ]; then pass "incident.md has all four sections"; else fail "incident.md missing or lacks the sections Symptom, Causes, Fix, Prevention"; fi

if [ "$FAILED" = "0" ]; then echo "All checks passed."; exit 0; else echo "Some checks failed."; exit 1; fi
