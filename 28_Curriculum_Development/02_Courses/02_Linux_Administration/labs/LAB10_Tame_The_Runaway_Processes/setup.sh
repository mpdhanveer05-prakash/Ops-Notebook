#!/usr/bin/env bash
# C02-LAB10 setup: copy the lab programs to ~/c02-lab10 and start three misbehaving processes in the background
# (CPU hog, SIGTERM-ignorer, zombie-producing parent). You start the fourth, the export, yourself.
# Ubuntu 24.04 (also Rocky 9). No sudo needed. Safe to run again: it stops an earlier run first.
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c02-lab10}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pattern='c02lab10_(hog|stubborn|spawner|export)'

for tool in python3 ps pgrep pkill setsid nohup; do
  command -v "$tool" >/dev/null || { echo "setup: '$tool' is required but not installed" >&2; exit 1; }
done

pkill -KILL -f "$pattern" 2>/dev/null || true
sleep 1
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR/.state"
cp "$here"/files/c02lab10_* "$LAB_DIR"/
chmod +x "$LAB_DIR"/c02lab10_*
printf '# C02-LAB10 answers: fill in the values after the = signs.\nhog_pid=\nzombie_parent_pid=\nstubborn_final_signal=\n' \
  > "$LAB_DIR/answers.txt"

# Each runs in its own session (setsid) with no terminal, like a daemon started by someone else.
for prog in hog stubborn spawner; do
  nohup setsid python3 "$LAB_DIR/c02lab10_$prog.py" >/dev/null 2>&1 &
done

for _ in $(seq 1 20); do
  if pgrep -f c02lab10_hog.py >/dev/null && pgrep -f c02lab10_stubborn.py >/dev/null \
     && [[ $(grep -c 'never waited' "$LAB_DIR/spawner.log" 2>/dev/null || true) -ge 2 ]]; then
    break
  fi
  sleep 0.5
done
for prog in hog stubborn spawner; do
  pgrep -o -f "c02lab10_$prog.py" > "$LAB_DIR/.state/$prog.pid" || { echo "setup: $prog did not start" >&2; exit 1; }
done

cat <<EOF
setup: lab ready in $LAB_DIR.
Something on this server is eating a CPU, something will not stop when asked, and something is leaving
<defunct> processes behind. Find them, fill in answers.txt, and deal with each as README.md describes.
Then start the nightly export in the foreground:  $LAB_DIR/c02lab10_export.sh
EOF
