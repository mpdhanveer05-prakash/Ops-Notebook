#!/usr/bin/env bash
# C15-LAB34: save and verify an etcd snapshot on a kubeadm control-plane node (run on the node with sudo and a working kubectl).
# Usage: sudo ./etcd-snapshot.sh /var/backups/etcd-pre-upgrade.db
set -euo pipefail
OUT="${1:?usage: $0 OUTPUT_FILE}"
export KUBECONFIG="${KUBECONFIG:-/etc/kubernetes/admin.conf}"
POD="$(kubectl -n kube-system get pods -l component=etcd -o jsonpath='{.items[0].metadata.name}')"
CERTS=(--endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt
       --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key)
TMP="/var/lib/etcd/snapshot.tmp.db"     # /var/lib/etcd is a hostPath mount in the etcd static Pod
kubectl -n kube-system exec "$POD" -- etcdctl "${CERTS[@]}" snapshot save "$TMP"
kubectl -n kube-system exec "$POD" -- etcdutl snapshot status "$TMP" -w table
mkdir -p "$(dirname "$OUT")"
mv "$TMP" "$OUT"
chmod 600 "$OUT"
echo "Snapshot saved to $OUT. Copy it off this node as well: a snapshot on the node it protects is not a backup."
