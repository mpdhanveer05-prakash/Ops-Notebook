#!/usr/bin/env bash
# C02-LAB10 reference solution. Run setup.sh first. No sudo needed.
# In a terminal you would start the export in the foreground, press Ctrl+Z, then 'bg' and 'disown'; a script has
# no terminal, so it starts the export with nohup in a subshell that exits at once (the same end state: the job
# ignores SIGHUP and has outlived the shell that started it).
set -euo pipefail

LAB_DIR="${LAB_DIR:-$HOME/c02-lab10}"
answer() { sed -i "s/^$1=.*/$1=$2/" "$LAB_DIR/answers.txt"; }

echo "== identify"
ps -eo pid,ppid,ni,stat,%cpu,cmd --sort=-%cpu | head -n 4
ps -eo pid,ppid,stat,cmd | awk '$3 ~ /^Z/'
hog=$(pgrep -o -f c02lab10_hog.py)
stubborn=$(pgrep -o -f c02lab10_stubborn.py)
# A <defunct> python3 process; its PPID is the parent that never waited for it.
parent=$(ps -eo pid=,ppid=,stat=,comm= | awk '$3 ~ /^Z/ && $4 == "python3" {print $2; exit}')
ps -o pid,cmd -p "$parent"
answer hog_pid "$hog"
answer zombie_parent_pid "$parent"

echo "== 1 lower the hog's priority (legitimate work: keep it, make it nice)"
renice -n 15 -p "$hog"

echo "== 2 stubborn: TERM first, wait, then KILL"
kill -TERM "$stubborn"
sleep 3
if kill -0 "$stubborn" 2>/dev/null; then
  echo "still running after SIGTERM: sending SIGKILL"
  kill -KILL "$stubborn"
  answer stubborn_final_signal KILL
fi

echo "== 3 zombies: deal with the parent, not the zombies"
kill -TERM "$parent"
sleep 2
ps -eo pid,ppid,stat,cmd | awk '$3 ~ /^Z/' || true

echo "== 4 the export: running, ignoring SIGHUP, independent of this shell"
( nohup bash "$LAB_DIR/c02lab10_export.sh" >/dev/null 2>&1 & )
sleep 4
pgrep -af c02lab10_export.sh
cat "$LAB_DIR/answers.txt"
