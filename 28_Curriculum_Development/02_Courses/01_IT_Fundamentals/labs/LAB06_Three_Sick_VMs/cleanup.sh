#!/usr/bin/env bash
# C01-LAB06 cleanup (VirtualBox): power off and delete the three patient clones and their files.
# The course VM and its clean-install snapshot are left alone. Safe to run more than once.
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=vbox-common.sh
source ./vbox-common.sh
find_vboxmanage

for p in "${PATIENTS[@]}"; do
  if ! vm_exists "$p"; then
    echo "gone   $p"
    continue
  fi
  state=$(vm_info "$p" VMState)
  if [[ "$state" != "poweroff" && "$state" != "aborted" ]]; then
    echo "stop   $p (was $state)"
    vbm controlvm "$p" poweroff >/dev/null 2>&1 || true
    wait_for_poweroff "$p" 60 || { echo "FAIL could not power off $p" >&2; exit 1; }
  fi
  echo "delete $p"
  vbm unregistervm "$p" --delete
done
echo "Cleanup done. Verify with: ./check.sh --cleaned"
