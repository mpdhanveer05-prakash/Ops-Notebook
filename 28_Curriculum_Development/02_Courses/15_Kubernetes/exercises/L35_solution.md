# C15-L35 assignment: reference solution and marking notes

## Part 1: backup script

```bash
#!/bin/bash
# etcd-backup-verify.sh
set -euo pipefail

CERTS_DIR="/etc/kubernetes/pki/etcd"
BACKUP_FILE="/backup/etcd-$(date +%Y%m%d-%H%M%S).db"

# Take the snapshot
ETCDCTL_API=3 etcdctl snapshot save "$BACKUP_FILE" \
  --endpoints=https://127.0.0.1:2379 \
  --cacert="${CERTS_DIR}/ca.crt" \
  --cert="${CERTS_DIR}/peer.crt" \
  --key="${CERTS_DIR}/peer.key"

# Verify it
STATUS=$(etcdutl snapshot status "$BACKUP_FILE" --write-out=json 2>/dev/null)
TOTAL_KEYS=$(echo "$STATUS" | python3 -c "import sys,json; print(json.load(sys.stdin)['totalKey'])" 2>/dev/null || echo "0")

if [ "$TOTAL_KEYS" -gt 0 ]; then
  echo "PASS: snapshot at $BACKUP_FILE has $TOTAL_KEYS keys"
else
  echo "FAIL: snapshot at $BACKUP_FILE is empty or corrupt"
  exit 1
fi
```

**Run manually:**
```bash
sudo bash etcd-backup-verify.sh
# PASS: snapshot at /backup/etcd-20261118-030000.db has 3842 keys
```

## Part 2: restore procedure

```bash
# 1. Stop etcd
sudo mv /etc/kubernetes/manifests/etcd.yaml /tmp/etcd.yaml

# 2. Wait for the etcd container to stop (up to 30s)
sleep 30
sudo crictl ps | grep etcd  # should be empty

# 3. Rename the existing data directory
sudo mv /var/lib/etcd /var/lib/etcd-backup-$(date +%Y%m%d)

# 4. Restore from snapshot
sudo etcdutl snapshot restore /backup/etcd-20261118-030000.db \
  --data-dir=/var/lib/etcd \
  --name=control-plane \
  --initial-cluster="control-plane=https://127.0.0.1:2380" \
  --initial-cluster-token=etcd-cluster-1 \
  --initial-advertise-peer-urls=https://127.0.0.1:2380

# 5. Restore etcd manifest (data-dir is the same, so no edit needed)
sudo mv /tmp/etcd.yaml /etc/kubernetes/manifests/etcd.yaml

# 6. Wait and verify
sleep 30
kubectl get nodes
kubectl get pods -n brewbase
```

## Part 3: runbook for Brewbase (outline)

```markdown
# Brewbase etcd restore runbook
Last updated: 2026-11-18. Store this file in the GitOps repo at docs/runbooks/etcd-restore.md.

## Backup schedule
Hourly cron job on the control-plane node: /etc/cron.d/etcd-backup.
Snapshots stored at: s3://brewbase-backups/etcd/ (encrypted with aws:kms).
Retention: 24 snapshots (24 hours).

## Step-by-step restore
1. Download the most recent snapshot: `aws s3 cp s3://brewbase-backups/etcd/etcd-<latest>.db /tmp/`
2. Verify: `etcdutl snapshot status /tmp/etcd-<latest>.db --write-out=table`
3. Stop etcd: `mv /etc/kubernetes/manifests/etcd.yaml /tmp/`
4. Rename data dir: `mv /var/lib/etcd /var/lib/etcd-corrupt-$(date +%Y%m%d%H%M%S)`
5. Restore: [exact command with --name, --initial-cluster, --initial-cluster-token from the manifest]
6. Restart etcd: `mv /tmp/etcd.yaml /etc/kubernetes/manifests/`
7. Verify: `kubectl get nodes` (wait up to 2 minutes)
8. GitOps reconciliation: `argocd app sync --all` to replay changes after snapshot timestamp
9. Confirm: `kubectl get pods -n brewbase`

## Certificate paths
- CA: /etc/kubernetes/pki/etcd/ca.crt
- Peer cert: /etc/kubernetes/pki/etcd/peer.crt
- Peer key: /etc/kubernetes/pki/etcd/peer.key

## initial-cluster value (copy from manifest)
(Read from: `grep initial-cluster /etc/kubernetes/manifests/etcd.yaml`)
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Backup script takes a snapshot and prints PASS/FAIL | Script shown; sample run output | 2 |
| Restore procedure: correct sequence (stop → rename → restore → restart → verify) | Commands shown | 3 |
| Restore tested: control plane returns `kubectl get nodes` with Ready nodes | Terminal output | 2 |
| Runbook: numbered steps, exact commands, certificate paths, GitOps step, stored in GitOps repo | File in docs/runbooks/ | 3 |
