#!/usr/bin/env bash
# C15-LAB27 setup (BROKEN START): kind cluster plus eight broken workloads in namespace lab27.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab27}"
ensure_tools
mkdir -p "$LAB_DIR"
cluster_up c15-lab27 "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/broken.yaml"
kubectl apply -f "$HERE/files/s6-pod.yaml"
kubectl -n lab27 wait --for=condition=Ready pod/s6 --timeout=120s
kubectl -n lab27 delete pod s6 --wait=false
[ -f "$LAB_DIR/incident.md" ] || printf '# Incident notes\n\nOne paragraph per scenario under the headings below: symptom, evidence, cause, fix, prevention.\n\n' > "$LAB_DIR/incident.md"
for i in 1 2 3 4 5 6 7 8; do grep -q "^## S$i" "$LAB_DIR/incident.md" || printf '## S%s\n\n(write your note here)\n\n' "$i" >> "$LAB_DIR/incident.md"; done
echo "Setup complete. Eight workloads in namespace lab27 are broken. Write your notes in $LAB_DIR/incident.md"
echo "Start with: kubectl -n lab27 get pods"
