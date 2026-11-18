#!/usr/bin/env bash
# C15-LAB22 reference solution: DNS egress, worker egress, monitoring ingress, RBAC fix, then Secret encryption at rest.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
kubectl config use-context kind-c15-lab22 >/dev/null
NODE=c15-lab22-control-plane

say "== 1. network and RBAC fixes (default deny stays)"
API_IP=$(kubectl get endpointslices -l kubernetes.io/service-name=kubernetes -o jsonpath='{.items[0].endpoints[0].addresses[0]}')
say "API server address: $API_IP"
sed "s|__APISERVER_IP__|$API_IP|" "$HERE/files/fix.yaml" | kubectl apply -f -

say "== 2. encryption at rest (secretbox) on the control plane"
if docker exec "$NODE" grep -q encryption-provider-config /etc/kubernetes/manifests/kube-apiserver.yaml; then
  say "already configured"
else
  KEY=$(head -c 32 /dev/urandom | base64)
  docker exec -i "$NODE" sh -c 'mkdir -p /etc/kubernetes/enc && cat > /etc/kubernetes/enc/enc.yaml' <<ENC
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
  - resources: ["secrets"]
    providers:
      - secretbox:
          keys:
            - name: key1
              secret: $KEY
      - identity: {}
ENC
  docker exec "$NODE" cp /etc/kubernetes/manifests/kube-apiserver.yaml /etc/kubernetes/kube-apiserver.yaml.bak
  docker exec "$NODE" sed -i \
    -e 's|^    - kube-apiserver$|    - kube-apiserver\n    - --encryption-provider-config=/etc/kubernetes/enc/enc.yaml|' \
    -e 's|^    volumeMounts:$|    volumeMounts:\n    - mountPath: /etc/kubernetes/enc\n      name: enc\n      readOnly: true|' \
    -e 's|^  volumes:$|  volumes:\n  - hostPath:\n      path: /etc/kubernetes/enc\n      type: DirectoryOrCreate\n    name: enc|' \
    /etc/kubernetes/manifests/kube-apiserver.yaml
  say "waiting for the API server to restart"
  sleep 20
  retry 60 5 kubectl get --raw /readyz || { echo "API server did not come back; restore /etc/kubernetes/kube-apiserver.yaml.bak" >&2; exit 1; }
fi
say "== 3. rewrite every Secret so it is stored encrypted"
kubectl get secrets -A -o json | kubectl replace -f -
say "Solution applied. Run check.sh."
