#!/usr/bin/env bash
# C12-LAB03 reference solution: fills Part A, and Part B if Docker, ctr and runc are usable (uses sudo for ctr, runc and /run).
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab03}"
LAB_PORT="${LAB_PORT:-8082}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
[ -d "$LAB_DIR/sample" ] || { echo "run setup.sh first" >&2; exit 1; }
A="$("$PY" "$HERE/files/oci_inspect.py" "$LAB_DIR/sample" --kv)"
get() { printf '%s\n' "$A" | grep "^$1=" | head -n 1 | cut -d= -f2-; }
{
  echo "a_index_sha256=$(get index_sha256)"
  echo "a_manifest_digest=$(get manifest_digest)"
  echo "a_config_digest=$(get config_digest)"
  echo "a_layer_count=$(get layer_count)"
} > "$LAB_DIR/trace.txt"

cat > "$LAB_DIR/note.md" <<'NOTE'
# Will our Docker-built images run on a containerd platform?

Yes. Docker builds OCI images, and containerd and CRI-O run OCI images unchanged. The OCI image specification defines the layers, config, manifest and index; the distribution specification defines how a registry serves them; and the runtime specification defines the bundle that runc starts. Because every engine follows the same three documents, an image built by Docker can be pushed to any registry and started by any compliant runtime. The digest of every blob is its SHA-256 hash, so what is pulled can be verified.

What changes is the node, not the image. When Kubernetes removed dockershim in version 1.24, nodes stopped having Docker on them, so docker ps on a node shows nothing and engineers use crictl or ctr instead. Any pipeline job that mounts /var/run/docker.sock to build images will no longer find a daemon and needs another approach, such as building in CI or using a rootless BuildKit service.
NOTE

if ! command -v docker >/dev/null 2>&1; then
  for k in b_container_id b_docker_pid b_ctr_pid b_runc_pid b_shim_child_pid b_bundle b_namespace_count b_save_manifest_mediatype b_image_store; do echo "$k=" >> "$LAB_DIR/trace.txt"; done
  echo "docker not found: Part B left empty"; exit 0
fi
if docker info >/dev/null 2>&1; then D=docker; else D="sudo docker"; fi
NAME=c12-lab03-web
RROOT=/run/docker/runtime-runc/moby
$D rm -f "$NAME" >/dev/null 2>&1 || true
$D run -d --name "$NAME" -p "${LAB_PORT}:80" nginx >/dev/null
ID="$($D inspect --format '{{.Id}}' "$NAME")"
DPID="$($D inspect --format '{{.State.Pid}}' "$NAME")"
CPID="$(sudo ctr -n moby tasks list | awk -v id="$ID" '$1==id {print $2}')"
STATE="$(sudo runc --root "$RROOT" state "$ID")"
RPID="$(printf '%s' "$STATE" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["pid"])')"
BUNDLE="$(printf '%s' "$STATE" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["bundle"])')"
NSCOUNT="$(sudo cat "$BUNDLE/config.json" | "$PY" -c 'import json,sys; print(len(json.load(sys.stdin)["linux"]["namespaces"]))')"
SHIM="$(pgrep -f "containerd-shim.*$ID" | head -n 1)"
CHILD="$(ps -o pid= --ppid "$SHIM" | head -n 1 | tr -d ' ')"
$D pull alpine >/dev/null
rm -rf "$LAB_DIR/alpine-oci" "$LAB_DIR/alpine.tar"; mkdir -p "$LAB_DIR/alpine-oci"
$D save alpine -o "$LAB_DIR/alpine.tar"
tar -xf "$LAB_DIR/alpine.tar" -C "$LAB_DIR/alpine-oci"
if [ -f "$LAB_DIR/alpine-oci/index.json" ]; then
  S="$("$PY" "$HERE/files/oci_inspect.py" "$LAB_DIR/alpine-oci" --kv || true)"
  MT="$(printf '%s\n' "$S" | grep '^manifest_mediatype=' | head -n 1 | cut -d= -f2-)"
else
  MT=none
fi
if $D info --format '{{.DriverStatus}}' | grep -q 'io.containerd.snapshotter.v1'; then STORE=containerd; else STORE=classic; fi
{
  echo "b_container_id=$ID"
  echo "b_docker_pid=$DPID"
  echo "b_ctr_pid=$CPID"
  echo "b_runc_pid=$RPID"
  echo "b_shim_child_pid=$CHILD"
  echo "b_bundle=$BUNDLE"
  echo "b_namespace_count=$NSCOUNT"
  echo "b_save_manifest_mediatype=${MT:-none}"
  echo "b_image_store=$STORE"
} >> "$LAB_DIR/trace.txt"
echo "Part B recorded in $LAB_DIR/trace.txt"
