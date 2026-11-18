#!/usr/bin/env bash
# mk_kc OUTFILE CREDENTIAL_ARGS...  builds a kubeconfig for the current cluster that holds ONLY the given credential.
# Example: mk_kc dana.kubeconfig --client-certificate=dana.crt --client-key=dana.key --embed-certs=true
mk_kc() {
  local out="$1"; shift
  local server tmp
  server=$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')
  tmp=$(mktemp)
  kubectl config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' | base64 -d > "$tmp"
  rm -f "$out"
  kubectl config set-cluster kind --server="$server" --certificate-authority="$tmp" --embed-certs=true --kubeconfig="$out" >/dev/null
  kubectl config set-credentials user "$@" --kubeconfig="$out" >/dev/null
  kubectl config set-context lab --cluster=kind --user=user --kubeconfig="$out" >/dev/null
  kubectl config use-context lab --kubeconfig="$out" >/dev/null
  rm -f "$tmp"
}
