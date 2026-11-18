#!/usr/bin/env bash
# C15-LAB12 reference solution: fix the five faults one at a time and write the incident note.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab12
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab12}"
k() { kubectl --context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"

echo "== 1. web: Service targetPort 8080 -> 5678 (container listens on 5678)"
k -n brewbase patch svc web --type=json -p='[{"op":"replace","path":"/spec/ports/0/targetPort","value":5678}]'
echo "== 2. inventory: Service selector typo inventry -> inventory"
k -n brewbase patch svc inventory --type=merge -p '{"spec":{"selector":{"app":"inventory"}}}'
echo "== 3. orders route attached to listener http-internal -> https"
k -n brewbase patch httproute orders --type=json -p='[{"op":"replace","path":"/spec/parentRefs/0/sectionName","value":"https"}]'
echo "== 4. missing ReferenceGrant in brewbase-orders"
k apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-brewbase-routes
  namespace: brewbase-orders
spec:
  from:
    - group: gateway.networking.k8s.io
      kind: HTTPRoute
      namespace: brewbase
  to:
    - group: ""
      kind: Service
YAML
echo "== 5. CoreDNS: cluster.locl -> cluster.local"
COREFILE="$(k -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}')"
echo "$COREFILE" | sed 's/kubernetes cluster\.locl/kubernetes cluster.local/' >"$LAB_DIR/.corefile.tmp"
k -n kube-system create configmap coredns --from-file=Corefile="$LAB_DIR/.corefile.tmp" --dry-run=client -o yaml | k apply -f -
rm -f "$LAB_DIR/.corefile.tmp"
k -n kube-system rollout restart deployment/coredns
k -n kube-system rollout status deployment/coredns --timeout=120s
sleep 10

cat >"$LAB_DIR/incident.md" <<'EOF'
# Incident: brewbase.localtest.me returned 404 and 503

## Symptom
GET / and GET /api/inventory returned 503; GET /api/orders returned 404. After the first fixes /api/orders changed to 500 and then 502.

## Timeline
1. Checked the Gateway (Programmed) and route status: the orders route was Accepted=False, reason NoMatchingListenerHostname.
2. Checked the Services behind the 503s: EndpointSlice for inventory was empty; web had endpoints but connections were refused.
3. Fixed one fault at a time and retested from outside; each retest changed the symptom (404, 500, 502) until 200.

## Causes
- web: Service targetPort 8080 while the container listens on 5678 (kubectl get svc web -o jsonpath='{.spec.ports}' versus the container port).
- inventory: Service selector app=inventry matched no pods (kubectl get endpointslices showed none; pods carry app=inventory).
- orders: the HTTPRoute used sectionName http-internal, a listener with another hostname, so Accepted was False (404).
- orders: backend in namespace brewbase-orders had no ReferenceGrant, ResolvedRefs was False with RefNotPermitted (500).
- DNS: the CoreDNS Corefile kubernetes block had a misspelt cluster domain (cluster.locl), so orders-api could not resolve inventory.brewbase.svc.cluster.local (502); nslookup kubernetes.default failed.

## Fix
Patched the web targetPort to 5678 and the inventory selector to app=inventory; set the orders route sectionName to https; created a ReferenceGrant in brewbase-orders; restored the Corefile domain to cluster.local and restarted CoreDNS.

## Prevention
Post-deploy checks that fail the pipeline unless routes are Accepted and ResolvedRefs and every Service has ready endpoints; a policy that checks selectors; Corefile changes reviewed and tested with a DNS probe; alerts on Gateway 5xx rate.
EOF
echo "Solution applied. Run ./check.sh"
