#!/usr/bin/env bash
# C01-LAB06 check for VirtualBox hosts. Prints PASS/FAIL lines; exits non-zero if anything fails.
#   ./check.sh            check that the three patients are healthy (host-side settings)
#   ./check.sh --cleaned  check that cleanup.sh removed the patients and left the course VM intact
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=vbox-common.sh
source ./vbox-common.sh
find_vboxmanage

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$(( fails + 1 )); }

if vm_exists "$VM"; then pass "course VM $VM exists"; else fail "course VM $VM not found"; fi
if has_snapshot "$VM" "$SNAP"; then pass "$VM still has snapshot $SNAP"; else fail "$VM has lost snapshot $SNAP"; fi

if [[ "${1:-}" == "--cleaned" ]]; then
  for p in "${PATIENTS[@]}"; do
    if vm_exists "$p"; then fail "$p still exists"; else pass "$p removed"; fi
  done
  (( fails == 0 )) || exit 1
  exit 0
fi

want_mem=$(vm_info "$VM" memory)
want_cpus=$(vm_info "$VM" cpus)
want_nic=$(vm_info "$VM" nic1)

for p in "${PATIENTS[@]}"; do
  if ! vm_exists "$p"; then
    fail "$p not found (run setup.sh)"
    continue
  fi
  nic=$(vm_info "$p" nic1)
  cable=$(vm_info "$p" cableconnected1)
  mem=$(vm_info "$p" memory)
  cpus=$(vm_info "$p" cpus)

  if [[ "$nic" == "$want_nic" ]]; then pass "$p adapter 1 attached to $nic, like the course VM"; else fail "$p adapter 1 is '$nic', course VM uses '$want_nic'"; fi
  if [[ "$cable" == "on" ]]; then pass "$p adapter 1 cable connected"; else fail "$p adapter 1 cable is disconnected"; fi
  if [[ "$mem" == "$want_mem" ]]; then pass "$p RAM ${mem} MB matches the course VM"; else fail "$p RAM ${mem} MB, course VM has ${want_mem} MB"; fi
  if [[ "$cpus" == "$want_cpus" ]]; then pass "$p has ${cpus} vCPUs, matches the course VM"; else fail "$p has ${cpus} vCPUs, course VM has ${want_cpus}"; fi
done

echo "INFO not visible from the host - check these yourself inside each patient:"
echo "INFO   df -h /                  Use% below 90% (c01-patient-c)"
echo "INFO   wget -q --spider https://ubuntu.com && echo internet OK"
echo "INFO   nproc ; free -h          match the values in your VM record"
echo "INFO   an incident note exists for each patient"

if (( fails > 0 )); then
  echo "RESULT: $fails check(s) failed"
  exit 1
fi
echo "RESULT: all host-side checks passed"
