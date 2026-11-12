#!/usr/bin/env bash
# C02-LAB20 Part B: give ubu1 a wrong /etc/hosts entry for rocky1. Run ON ubu1:  sudo bash break_ubu1.sh
# The new address is in the same host-only network but (almost certainly) unused, so connections fail.
set -euo pipefail
((EUID == 0)) || { echo "ERROR: run with sudo" >&2; exit 1; }
target=${LAB_TARGET:-rocky1}
line=$(grep -E "^[0-9.]+[[:space:]]+([^#]*[[:space:]])?${target}([[:space:]]|\$)" /etc/hosts | head -n 1 || true)
[[ -n $line ]] || { echo "ERROR: /etc/hosts has no line for $target (C02-LAB18 adds it)" >&2; exit 1; }
old=${line%%[[:space:]]*}
last=${old##*.}
new="${old%.*}.$(( (last + 100) % 250 + 2 ))"
cp -p /etc/hosts /etc/hosts.before-lab20
sed -i "s/^${old//./\\.}\([[:space:]].*${target}\)/${new}\1/" /etc/hosts
echo "ubu1: /etc/hosts maps $target to $new (it was $old). Copy kept: /etc/hosts.before-lab20" >/root/.lab20-faults
echo "ubu1 is broken (1 fault). Ticket: \"ssh rocky1 stopped working after last night's hardening change.\""
