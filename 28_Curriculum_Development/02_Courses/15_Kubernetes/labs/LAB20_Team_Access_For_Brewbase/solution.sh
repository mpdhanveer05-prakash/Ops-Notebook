#!/usr/bin/env bash
# C15-LAB20 reference solution: certificate users, RBAC, CI ServiceAccount, aggregated auditor role.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
source "$HERE/files/kc.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab20}"
mkdir -p "$LAB_DIR"
cd "$LAB_DIR"
kubectl config use-context kind-c15-lab20 >/dev/null

cert_ready() { [ -n "$(kubectl get csr "$1" -o jsonpath='{.status.certificate}')" ]; }

issue_user() {   # issue_user NAME GROUP
  local u="$1" g="$2"
  openssl genrsa -out "$u.key" 2048 2>/dev/null
  openssl req -new -key "$u.key" -subj "/CN=$u/O=$g" -out "$u.csr"
  kubectl delete csr "$u" --ignore-not-found >/dev/null
  cat <<CSR | kubectl apply -f - >/dev/null
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: $u
spec:
  request: $(base64 -w0 < "$u.csr")
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: 86400
  usages: ["client auth"]
CSR
  kubectl certificate approve "$u" >/dev/null
  retry 30 2 cert_ready "$u"
  kubectl get csr "$u" -o jsonpath='{.status.certificate}' | base64 -d > "$u.crt"
  mk_kc "$LAB_DIR/$u.kubeconfig" --client-certificate="$u.crt" --client-key="$u.key" --embed-certs=true
  say "issued $u ($g)"
}

issue_user dana brewbase-devs
issue_user omar brewbase-oncall
kubectl apply -f "$HERE/files/rbac.yaml"
echo "RBAC applied. Run check.sh to verify."
