#!/usr/bin/env bash
# C13-LAB07 reference solution: apply with local state, migrate to the pg backend, show the lock error with two applies,
# kill one mid-apply, then build a second stack that reads the first one's output with terraform_remote_state.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab07}"
. "$HERE/files/lib.sh"
find_tools
CONN='postgres://postgres:lab-only-password@127.0.0.1:5433/terraform_state?sslmode=disable'
BC=("-backend-config=conn_str=$CONN")

echo "== 1. network stack: local state first"
cd "$LAB_DIR/network"
"$TF" init -input=false -no-color >/dev/null
"$TF" apply -auto-approve -input=false -no-color >/dev/null

echo "== 2. migrate to the pg backend"
cp "$HERE/files/backend.tf" backend.tf
"$TF" init -migrate-state -force-copy -input=false -no-color "${BC[@]}" -backend-config=schema_name=network >/dev/null
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

echo "== 3. two applies at once: the second must fail with a lock error"
"$TF" apply -auto-approve -input=false -no-color -var slow_seconds=15 >"$LAB_DIR/first_apply.log" 2>&1 &
FIRST=$!
sleep 5
set +e
"$TF" apply -auto-approve -input=false -no-color -lock-timeout=0s -var slow_seconds=15 >"$LAB_DIR/lock_error.txt" 2>&1
set -e
grep -q 'Error acquiring the state lock' "$LAB_DIR/lock_error.txt" && echo "lock error captured in $LAB_DIR/lock_error.txt"
wait "$FIRST" || true

echo "== 4. kill an apply mid-way: the pg advisory lock is released when the connection dies"
"$TF" apply -auto-approve -input=false -no-color -var slow_seconds=25 >/dev/null 2>&1 &
KILLED=$!
sleep 5
kill -9 "$KILLED" 2>/dev/null || true
wait "$KILLED" 2>/dev/null || true
sleep 2
"$TF" apply -auto-approve -input=false -no-color -lock-timeout=30s >/dev/null     # default slow_seconds=0, recovers the state
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null

echo "== 5. consumer stack reads the network output"
cd "$LAB_DIR/consumer"
cp "$HERE/files/backend.tf" backend.tf
"$TF" init -input=false -no-color "${BC[@]}" -backend-config=schema_name=consumer >/dev/null
"$TF" apply -auto-approve -input=false -no-color >/dev/null
"$TF" plan -detailed-exitcode -input=false -no-color >/dev/null
echo "Done. Now run: bash check.sh"
