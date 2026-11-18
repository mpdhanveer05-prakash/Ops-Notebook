#!/usr/bin/env bash
# C15-LAB13 reference solution.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lib.sh
source "$HERE/files/lib.sh"
CLUSTER=c15-lab13
CTX="kind-$CLUSTER"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab13}"
SNAPSHOTTER_VERSION="${SNAPSHOTTER_VERSION:-v8.7.0}"
HOSTPATH_VERSION="${HOSTPATH_VERSION:-v1.19.0}"
k() { kubectl --context "$CTX" "$@"; }
mkdir -p "$LAB_DIR"
cp "$HERE"/files/*.yaml "$LAB_DIR/"
EV="$LAB_DIR/evidence.txt"; : >"$EV"

pgpod() { # NAME CLAIM
  k apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata: {name: $1}
spec:
  securityContext: {fsGroup: 999, fsGroupChangePolicy: OnRootMismatch}
  containers:
    - name: postgres
      image: postgres:17
      env:
        - {name: POSTGRES_PASSWORD, value: labonly}
        - {name: PGDATA, value: /var/lib/postgresql/data/pgdata}
      readinessProbe:
        exec: {command: ["pg_isready", "-h", "127.0.0.1", "-U", "postgres"]}
        periodSeconds: 3
      volumeMounts: [{name: data, mountPath: /var/lib/postgresql/data}]
  volumes:
    - name: data
      persistentVolumeClaim: {claimName: $2}
YAML
}
pgclaim() { # NAME CLASS [VOLUMENAME]
  k apply -f - <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: $1}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: $2
  ${3:+volumeName: $3}
  resources: {requests: {storage: 1Gi}}
YAML
}

echo "== 1. default class, Retain class, two PostgreSQL claims"
k get storageclass | tee -a "$EV"
k apply -f "$LAB_DIR/sc-retain.yaml"
pgclaim pg-delete standard
pgclaim pg-retain local-retain
pgpod pg-delete pg-delete
pgpod pg-retain pg-retain
k wait --for=condition=Ready pod/pg-delete pod/pg-retain --timeout=240s
k exec pg-retain -- psql -U postgres -c "CREATE TABLE orders AS SELECT g AS id FROM generate_series(1,1000) g"
PV_RETAIN="$(k get pvc pg-retain -o jsonpath='{.spec.volumeName}')"
PV_DELETE="$(k get pvc pg-delete -o jsonpath='{.spec.volumeName}')"

echo "== 2. delete both claims and compare"
k delete pod pg-delete pg-retain --wait=true
k delete pvc pg-delete pg-retain --wait=true
wait_for "the Delete-class PV to disappear" 90 bash -c "! kubectl --context $CTX get pv $PV_DELETE"
k get pv | tee -a "$EV"
echo "PV $PV_RETAIN phase: $(k get pv "$PV_RETAIN" -o jsonpath='{.status.phase}')" | tee -a "$EV"

echo "== 3. recover the retained PV"
k patch pv "$PV_RETAIN" --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'
pgclaim pg-retain-again local-retain "$PV_RETAIN"
pgpod pg-retain-again pg-retain-again
k wait --for=condition=Ready pod/pg-retain-again --timeout=240s
ROWS="$(k exec pg-retain-again -- psql -U postgres -tAc 'SELECT count(*) FROM orders' | tr -d '[:space:]')"
echo "rows after recovering the retained volume: $ROWS" | tee -a "$EV"

echo "== 4. snapshot controller and CSI hostpath driver"
for crd in volumesnapshotclasses volumesnapshotcontents volumesnapshots; do
  k apply -f "https://raw.githubusercontent.com/kubernetes-csi/external-snapshotter/${SNAPSHOTTER_VERSION}/client/config/crd/snapshot.storage.k8s.io_${crd}.yaml"
done
for f in rbac-snapshot-controller setup-snapshot-controller; do
  k apply -f "https://raw.githubusercontent.com/kubernetes-csi/external-snapshotter/${SNAPSHOTTER_VERSION}/deploy/kubernetes/snapshot-controller/${f}.yaml"
done
k -n kube-system rollout status deployment/snapshot-controller --timeout=180s
if [ ! -d "$LAB_DIR/csi-driver-host-path" ]; then
  git clone --quiet --depth 1 --branch "$HOSTPATH_VERSION" https://github.com/kubernetes-csi/csi-driver-host-path.git "$LAB_DIR/csi-driver-host-path"
fi
kubectl config use-context "$CTX" >/dev/null
( cd "$LAB_DIR/csi-driver-host-path" && deploy/kubernetes-latest/deploy.sh )
k rollout status statefulset/csi-hostpathplugin --timeout=300s
k apply -f "$LAB_DIR/csi-driver-host-path/examples/csi-storageclass.yaml"

echo "== 5. write data, snapshot, restore, compare"
k apply -f "$LAB_DIR/csi-demo.yaml"
k wait --for=condition=Ready pod/writer --timeout=240s
k apply -f - <<'YAML'
apiVersion: snapshot.storage.k8s.io/v1
kind: VolumeSnapshot
metadata: {name: data-snap}
spec:
  volumeSnapshotClassName: csi-hostpath-snapclass
  source: {persistentVolumeClaimName: data}
YAML
k wait volumesnapshot/data-snap --for=jsonpath='{.status.readyToUse}'=true --timeout=180s
k apply -f - <<'YAML'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: data-restored}
spec:
  storageClassName: csi-hostpath-sc
  dataSource: {name: data-snap, kind: VolumeSnapshot, apiGroup: snapshot.storage.k8s.io}
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 1Gi}}
YAML
k apply -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: reader}
spec:
  containers:
    - name: reader
      image: busybox:1.37
      command: ["sleep", "36000"]
      volumeMounts:
        - {name: orig, mountPath: /orig, readOnly: true}
        - {name: restored, mountPath: /restored, readOnly: true}
  volumes:
    - {name: orig, persistentVolumeClaim: {claimName: data}}
    - {name: restored, persistentVolumeClaim: {claimName: data-restored}}
YAML
k wait --for=condition=Ready pod/reader --timeout=240s
k exec reader -- sha256sum /orig/orders.txt /restored/orders.txt | tee -a "$EV"
k delete pod reader --wait=true

echo "== 6. expand the original volume to 2Gi"
k patch pvc data -p '{"spec":{"resources":{"requests":{"storage":"2Gi"}}}}'
wait_for "the claim to report 2Gi" 180 bash -c "[ \"\$(kubectl --context $CTX get pvc data -o jsonpath='{.status.capacity.storage}')\" = 2Gi ]"
k get pvc data | tee -a "$EV"

cat >"$LAB_DIR/storage-report.md" <<EOF
# Storage report (generated by solution.sh)

1. Classes: standard (default, rancher.io/local-path, Delete, WaitForFirstConsumer, no expansion); local-retain (Retain, WaitForFirstConsumer); csi-hostpath-sc (hostpath.csi.k8s.io, expansion allowed).
2. After deleting both claims: the Delete-class PV ($PV_DELETE) was removed; the Retain PV ($PV_RETAIN) became Released and kept its data.
3. Recovery: remove spec.claimRef from the PV, create a PVC with volumeName $PV_RETAIN and the same class; the orders table still had $ROWS rows.
4. Snapshot: VolumeSnapshot data-snap restored into PVC data-restored; the two sha256 lines are in evidence.txt and match.
5. Recommendation: production databases use a Retain (or backed-up Delete) class with WaitForFirstConsumer and expansion enabled, plus off-cluster backups.
EOF
echo "Solution applied. Run ./check.sh"
