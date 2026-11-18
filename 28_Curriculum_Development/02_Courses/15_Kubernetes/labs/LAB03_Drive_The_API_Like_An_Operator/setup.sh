#!/usr/bin/env bash
# C15-LAB03 setup: cluster, seeded namespace "lab03", and the answer sheet.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
WORK_DIR="${WORK_DIR:-$HOME/c15-lab03}"
CLUSTER=c15-lab03
ensure_tools
mkdir -p "$WORK_DIR"
create_cluster "$CLUSTER" "$HERE/files/kind-config.yaml"
kubectl apply -f "$HERE/files/seed.yaml"
for d in shop-web shop-api shop-api-test; do wait_rollout lab03 "$d"; done
cat > "$WORK_DIR/answers.txt" <<'ANS'
Q1=
Q2=
Q3=
Q4=
Q5=
Q6=
Q7=
Q8=
Q9=
Q10=
ANS
say "Cluster ready. Answer sheet: $WORK_DIR/answers.txt ; write your manifest to $WORK_DIR/brew-web.yaml ; save conflict output to $WORK_DIR/conflict.txt"
