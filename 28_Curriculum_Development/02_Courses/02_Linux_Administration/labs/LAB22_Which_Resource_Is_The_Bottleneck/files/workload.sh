#!/usr/bin/env bash
# C02-LAB22 workloads. Usage:  bash workload.sh W1|W2|W3|W4   (uses sudo; about DURATION seconds, default 60)
# Each workload loads one or two resources with stress-ng while sar records every second into ~/lab22/Wn.sa.
# Watch it live from a second terminal with uptime, top, vmstat 1, mpstat -P ALL 1, pidstat 1, iostat -xz 1.
# Please answer the lab's questions before reading the cases below: they give the answers away.
# Safety: memory pressure is created inside a systemd scope with its own memory limit, so the rest of the
# system (your VM or a CI runner) keeps its memory; disk load writes at most a few hundred MB under ~/lab22/tmp.
set -euo pipefail
w=${1:-}
dur=${DURATION:-60}
work="$HOME/lab22"
[[ $w =~ ^W[1-4]$ ]] || { echo "usage: bash workload.sh W1|W2|W3|W4" >&2; exit 2; }
if ! command -v stress-ng >/dev/null || ! command -v sar >/dev/null; then echo "ERROR: run setup.sh first" >&2; exit 1; fi
mkdir -p "$work/tmp"
cpus=$(nproc)

echo "== $w: running for ${dur}s, recording to $work/$w.sa"
LC_ALL=C sar -o "$work/$w.sa" 1 "$dur" >/dev/null 2>&1 &
recorder=$!
sleep 1

case $w in
  W1) # synchronous writes: every write waits for the device
      stress-ng --hdd 2 --hdd-bytes 128M --hdd-opts dsync --temp-path "$work/tmp" --timeout "${dur}s" --quiet || true ;;
  W2) # one busy worker per CPU
      stress-ng --cpu "$cpus" --cpu-method matrixprod --timeout "${dur}s" --quiet || true ;;
  W3) # a process that needs 384 MiB but may only use 128 MiB of RAM: the rest goes to swap and back, constantly
      sudo systemd-run --scope --quiet -p MemoryMax=128M -p MemorySwapMax=infinity \
        stress-ng --vm 1 --vm-bytes 384M --vm-keep --timeout "${dur}s" --quiet || true ;;
  W4) # every CPU busy at low priority, plus synchronous writes
      nice -n 19 stress-ng --cpu "$cpus" --cpu-method matrixprod --timeout "${dur}s" --quiet &
      cpu_job=$!
      stress-ng --hdd 2 --hdd-bytes 128M --hdd-opts dsync --temp-path "$work/tmp" --timeout "${dur}s" --quiet || true
      wait "$cpu_job" || true ;;
esac

wait "$recorder" || true
rm -rf "$work/tmp"
echo "== $w finished. Read the recording with: sar -u -f $work/$w.sa  (also -r, -W, -q, -d -p, -n DEV)"
