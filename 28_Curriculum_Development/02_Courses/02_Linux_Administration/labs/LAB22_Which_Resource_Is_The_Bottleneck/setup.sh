#!/usr/bin/env bash
# C02-LAB22 setup: install sysstat and stress-ng, make sure swap exists (the memory workload needs it), and create
# ~/lab22. It does NOT enable sysstat's background collection: that is step 1 of the lab.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9), as your normal user (uses sudo)
set -euo pipefail
work="$HOME/lab22"
swapfile=/var/tmp/lab22.swap
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
# shellcheck disable=SC1091
. /etc/os-release

echo "== 1/3 packages: sysstat (sar, iostat, mpstat, pidstat) and stress-ng"
if [[ ${ID:-} == ubuntu ]]; then
  if ! command -v sar >/dev/null || ! command -v stress-ng >/dev/null; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq sysstat stress-ng
  fi
else
  command -v sar >/dev/null || as_root dnf install -y -q sysstat
  if ! command -v stress-ng >/dev/null; then
    as_root dnf install -y -q stress-ng || { as_root dnf install -y -q epel-release && as_root dnf install -y -q stress-ng; }
  fi
fi
sar -V 2>&1 | head -n 1
stress-ng --version | head -n 1

echo "== 2/3 swap"
if [[ -z $(swapon --noheadings --show=NAME) ]]; then
  echo "no swap found: creating a 1 GiB lab swap file at $swapfile (cleanup.sh removes it)"
  as_root dd if=/dev/zero of="$swapfile" bs=1M count=1024 status=none
  as_root chmod 600 "$swapfile"
  as_root mkswap -q "$swapfile"
  as_root swapon "$swapfile"
fi
swapon --show

echo "== 3/3 work directory $work"
mkdir -p "$work"
rm -f "$work"/W?.sa "$work/answers.txt"
cat <<EOF

Ready. Your CPUs: $(nproc). Load average now: $(cut -d' ' -f1-3 /proc/loadavg)
Next: enable sysstat collection (README step 1), then run each workload while you watch it:
  bash files/workload.sh W1      (and W2, W3, W4)
Write your answers to $work/answers.txt and your report to $work/report.md, then: bash check.sh
EOF
