#!/usr/bin/env bash
# C15-LAB13 check: classes, retained PV, snapshot, restore checksum, expansion and the report.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab13
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab13}"
k() { kubectl --context "$CTX" "$@"; }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then fail "cluster $CLUSTER still exists"; else pass "cluster $CLUSTER is gone"; fi
  finish
fi
kind get clusters 2>/dev/null | grep -qx "$CLUSTER" || { echo "FAIL no kind cluster $CLUSTER (run setup.sh)"; exit 1; }

R="$(k get sc local-retain -o jsonpath='{.reclaimPolicy} {.volumeBindingMode}' 2>/dev/null)"
[ "$R" = "Retain WaitForFirstConsumer" ] && pass "StorageClass local-retain is Retain + WaitForFirstConsumer" || fail "StorageClass local-retain missing or wrong ('$R')"

RET="$(k get pv -o jsonpath='{range .items[*]}{.spec.persistentVolumeReclaimPolicy} {.status.phase}{"\n"}{end}' 2>/dev/null | grep -c '^Retain Bound' || true)"
[ "${RET:-0}" -ge 1 ] && pass "a Retain PV survived claim deletion and was re-bound" || fail "no Retain PV is Bound (delete a Retain claim, clear claimRef, re-bind)"

k get sc csi-hostpath-sc >/dev/null 2>&1 && pass "StorageClass csi-hostpath-sc exists" || fail "StorageClass csi-hostpath-sc missing (install the CSI hostpath driver)"
RU="$(k get volumesnapshot data-snap -o jsonpath='{.status.readyToUse}' 2>/dev/null)"
[ "$RU" = "true" ] && pass "VolumeSnapshot data-snap is readyToUse" || fail "VolumeSnapshot data-snap not ready ('$RU')"

CAP="$(k get pvc data -o jsonpath='{.status.capacity.storage}' 2>/dev/null)"
[ "$CAP" = "2Gi" ] && pass "claim data was expanded to 2Gi" || fail "claim data capacity is '$CAP', expected 2Gi"

k delete pod check-reader --ignore-not-found --wait=true >/dev/null 2>&1
k apply -f - >/dev/null 2>&1 <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: check-reader}
spec:
  containers:
    - name: reader
      image: busybox:1.37
      command: ["sleep", "600"]
      volumeMounts:
        - {name: a, mountPath: /a, readOnly: true}
        - {name: b, mountPath: /b, readOnly: true}
  volumes:
    - {name: a, persistentVolumeClaim: {claimName: data}}
    - {name: b, persistentVolumeClaim: {claimName: data-restored}}
YAML
if k wait --for=condition=Ready pod/check-reader --timeout=120s >/dev/null 2>&1; then
  A="$(k exec check-reader -- sha256sum /a/orders.txt 2>/dev/null | cut -d' ' -f1)"
  B="$(k exec check-reader -- sha256sum /b/orders.txt 2>/dev/null | cut -d' ' -f1)"
  if [ -n "$A" ] && [ "$A" = "$B" ]; then pass "restored volume matches the original (sha256 ${A:0:12}...)"; else fail "checksums differ or files missing (original '$A', restored '$B')"; fi
else fail "could not start a pod mounting data and data-restored"; fi
k delete pod check-reader --ignore-not-found --wait=false >/dev/null 2>&1

[ -f "$LAB_DIR/storage-report.md" ] && pass "storage-report.md exists" || fail "no $LAB_DIR/storage-report.md"
finish
