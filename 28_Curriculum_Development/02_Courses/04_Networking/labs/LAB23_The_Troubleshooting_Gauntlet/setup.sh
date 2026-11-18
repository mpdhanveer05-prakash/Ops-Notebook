#!/usr/bin/env bash
# C04-LAB23 setup: build the Brewbase lab network on ubu1 (Ubuntu Server 24.04, netlab) and inject fault(s).
#   sudo bash setup.sh                    one random fault (run again for another; each run starts from a clean network)
#   sudo LAB23_FAULT=4 bash setup.sh      a chosen fault: 1-8 or its name (list them: bash files/gauntlet.sh list)
#   sudo LAB23_FAULT=2,6 bash setup.sh    a multi-fault round
# In CI (CI=true) with no LAB23_FAULT, all eight faults are injected.
# SPOILER WARNING: files/gauntlet.sh shows how each fault is made. STATUS: draft, not yet executed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then exec sudo --preserve-env=LAB23_FAULT,CI bash "$here/setup.sh" "$@"; fi

# Tools the lab needs: command -> Ubuntu package
missing=()
for pair in dnsmasq:dnsmasq-base haproxy:haproxy dig:dnsutils curl:curl busybox:busybox nft:nftables \
            openssl:openssl python3:python3 tcpdump:tcpdump traceroute:traceroute arping:iputils-arping; do
  command -v "${pair%%:*}" >/dev/null 2>&1 || missing+=("${pair##*:}")
done
if [[ ${#missing[@]} -gt 0 ]]; then
  echo "== Installing: ${missing[*]}"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq "${missing[@]}" >/dev/null
fi

echo "== Building a fresh, healthy Brewbase network (this removes any earlier run)"
bash "$here/files/gauntlet.sh" stop >/dev/null 2>&1 || true
bash "$here/files/gauntlet.sh" start

fault=${LAB23_FAULT:-}
if [[ -z $fault ]]; then
  if [[ ${CI:-false} == true ]]; then fault=all; else fault=random; fi
fi
bash "$here/files/gauntlet.sh" break "$fault" >/dev/null
echo "== Fault(s) injected. Which ones is for you to find."

cat <<'TICKET'

=== Ticket BB-3317 (Priority 1) =====================================================
From: Shop 7 manager
"Since this morning the tills cannot open the ordering site https://shop.brewbase.test.
 The manager PC (h1) says it cannot load the menu page either. A new till (h2) we
 plugged in today may also have a problem. The network team did some work overnight."
====================================================================================
Work the method from C04-L23: triage, then the layered checklist, then half-split.
Run commands inside nodes with: sudo ip netns exec <node> <command>
Check your work with: sudo bash check.sh
TICKET
