#!/usr/bin/env bash
# C04-LAB23 check: runs every fault check plus the end-to-end user test; prints PASS/FAIL, exits 1 on any FAIL.
#   sudo bash check.sh             check your work
#   sudo bash check.sh <fault>     check one fault only (number 1-8 or name)
#   sudo bash check.sh --cleaned   confirm cleanup.sh removed everything
# Ubuntu Server 24.04 (ubu1). STATUS: draft, not yet executed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then exec sudo bash "$here/check.sh" "$@"; fi

if [[ ${1:-} == --cleaned ]]; then
  failures=0
  if [[ -e /run/c04-lab23 ]]; then echo "FAIL /run/c04-lab23 still exists"; failures=$((failures + 1)); else echo "PASS lab state removed"; fi
  left=$(ip netns list | awk '{print $1}' | grep -xE 'sw1|r1|h1|h2|r2|sw2|lb1|app1|app2|h3|dns1' | paste -sd' ' || true)
  if [[ -n $left ]]; then echo "FAIL namespaces still present: $left"; failures=$((failures + 1)); else echo "PASS no lab namespaces remain"; fi
  if [[ -e /etc/netns/h1 || -e /etc/netns/h2 ]]; then echo "FAIL /etc/netns/h1 or h2 still exists"; failures=$((failures + 1)); else echo "PASS per-namespace resolv.conf files removed"; fi
  echo "----"
  [[ $failures -eq 0 ]] && { echo "All checks passed."; exit 0; }
  echo "$failures check(s) failed."; exit 1
fi

exec bash "$here/files/gauntlet.sh" check "${1:-all}"
