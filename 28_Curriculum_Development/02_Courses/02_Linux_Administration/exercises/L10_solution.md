# C02-L10 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## Collecting the facts

```bash
ps -o pid,ppid,stat,ni,%cpu,rss,cmd -p "$A,$B,$C"     # A, B, C hold the PIDs from $! or jobs -l
```

Example `triage.md` table (your numbers differ):

| Workload | PID | PPID | STAT | NI | %CPU | RSS (KiB) | Command | Affects others? | Plan |
|---|---|---|---|---|---|---|---|---|---|
| A | 5101 | 4890 | R | 0 | 99.5 | 1900 | `sha256sum /dev/zero` | Yes: occupies a whole CPU | Keep but `renice -n 19` (or stop with `safe-stop.sh` if it has no purpose: it does no useful work) |
| B | 5102 | 4890 | S | 0 | 0.0 | 9000 | `python3 -c ...SIG_IGN...` | No (sleeping), but it is an unwanted process | Stop: TERM, wait, then KILL (it ignores TERM: `SigIgn` contains `0x4000`) |
| C | 5103 | 4890 | S | 0 | 0.0 | 3500 | `bash -c while sleep 2; do date; done` | No | Keep; it already ignores SIGHUP (`nohup`) |

## safe-stop.sh

```bash
#!/usr/bin/env bash
# safe-stop.sh PID [SECONDS]: SIGTERM, wait up to SECONDS (default 10), SIGKILL only if still running.
# Exit 0 if the process is gone, 1 otherwise (including a bad or missing PID).
set -euo pipefail

if [[ $# -lt 1 || ! $1 =~ ^[0-9]+$ ]]; then
  echo "usage: $0 PID [SECONDS]" >&2; exit 1
fi
pid=$1 wait_s=${2:-10}
if ! kill -0 "$pid" 2>/dev/null; then
  echo "no process $pid (or not yours to signal)" >&2; exit 1
fi
if [[ -r /proc/$pid/cmdline ]]; then
  echo "stopping $pid: $(tr '\0' ' ' < "/proc/$pid/cmdline")"
fi

kill -TERM "$pid"
for ((i = 0; i < wait_s; i++)); do
  if ! kill -0 "$pid" 2>/dev/null; then echo "ended by SIGTERM after ${i}s"; exit 0; fi
  sleep 1
done
echo "still running after ${wait_s}s: sending SIGKILL"
kill -KILL "$pid" 2>/dev/null || true
sleep 1
if kill -0 "$pid" 2>/dev/null; then
  echo "process $pid survived SIGKILL (state $(ps -o stat= -p "$pid")): look for D state or a zombie" >&2
  exit 1
fi
echo "ended by SIGKILL"
```

Results to record: `./safe-stop.sh $B 5` → `still running after 5s: sending SIGKILL` / `ended by SIGKILL`. `renice -n 19 -p $A` → `old priority 0, new priority 19` (or `./safe-stop.sh $A` → `ended by SIGTERM after 0s`, since `sha256sum` does not handle SIGTERM). C keeps running: `pgrep -af 'while sleep 2'`.

**Edge case worth noticing:** a zombie still answers `kill -0` (its PID exists) until its parent reaps it. If B were a child of a shell that is busy, `kill -0` could keep succeeding for a moment after it died; the final `ps -o stat=` message tells the user why.

## Marking notes

- The `ps` command must use `-o` with explicit columns and `-p` (no `grep`).
- `safe-stop.sh` must try TERM first, poll with `kill -0` (or `/proc/PID`), and send KILL only after the wait; it must reject a non-numeric or missing PID.
- Accept renicing or stopping A, with a sentence of justification.
- C must still be running at the end; stopping it fails the assignment.
