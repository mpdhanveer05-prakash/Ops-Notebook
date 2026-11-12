# C02-L12 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## morning-report.sh

```bash
#!/usr/bin/env bash
# morning-report.sh [--file JOURNALFILE] [--since TIME] [--until TIME]
# Summarise the last 24 hours (or the given range) of the journal: SSH failures, failed units,
# kernel warnings, OOM kills, journal size and boots. Selection by journalctl; counting by small tools.
set -euo pipefail

src=() range=(--since -24h)
while [[ $# -gt 0 ]]; do
  case $1 in
    --file)  src=(--file "$2"); shift 2 ;;
    --since) range=(--since "$2" "${range[@]:2}"); shift 2 ;;
    --until) range+=(--until "$2"); shift 2 ;;
    *) echo "usage: $0 [--file JOURNALFILE] [--since TIME] [--until TIME]" >&2; exit 1 ;;
  esac
done
jc() { journalctl --no-pager -q "${src[@]}" "${range[@]}" "$@"; }

echo "== Failed SSH password attempts"
failed=$(jc -t sshd -g 'Failed password' -o cat | wc -l)
echo "total: $failed"
jc -t sshd -g 'Failed password' -o cat | sed -E 's/.* from ([0-9a-f.:]+) port .*/\1/' \
  | sort | uniq -c | sort -rn | head -n 3

echo "== Units that failed"
jc -g 'Failed with result' -o cat | sed 's/:.*//' | sort | uniq -c | sort -rn

echo "== Kernel messages at warning or worse"
jc _TRANSPORT=kernel -p warning -o short-iso

echo "== OOM kills"
oom=$(jc _TRANSPORT=kernel -g 'Out of memory: Killed process' -o cat)
if [[ -n $oom ]]; then
  sed -E 's/.*Killed process ([0-9]+) \(([^)]*)\).*/PID \1 (\2)/' <<< "$oom"
else
  echo "none"
fi

echo "== Journal"
journalctl --no-pager "${src[@]}" --disk-usage
boots=$(journalctl --no-pager "${src[@]}" --list-boots | grep -cE '^ *-?[0-9]+ +[0-9a-f]{32}' || true)
echo "boots kept: $boots"
```

`_TRANSPORT=kernel` is used instead of `-k` so that the date range, not "current boot", decides what is shown (and it works with `--file`).

## Expected output against the lab journal (abridged)

```text
$ sudo TZ=UTC ./morning-report.sh --file /var/lib/c02-lab12/brewbase-day.journal --since "2026-11-09 00:00" --until "2026-11-11 00:00"
== Failed SSH password attempts
total: 15
      9 203.0.113.45
      5 198.51.100.23
      1 192.0.2.77
== Units that failed
      4 brewbase-orders.service
      4 brewbase-worker.service
== Kernel messages at warning or worse
2026-11-09T14:03:40+00:00 ubu1-sim kernel: python3 invoked oom-killer: ...
2026-11-09T14:03:40+00:00 ubu1-sim kernel: Out of memory: Killed process 2211 (python3) ...
== OOM kills
PID 2211 (python3)
== Journal
Archived and active journals take up ... in the file system.
boots kept: 2
```

Note that across **both** boots the worker also failed four times (one in the previous boot, three in the current one); the lab's question 1 asked about the previous boot only, which is why `-b -1` mattered there. The counts above come from the synthetic data in `labs/LAB12_Answer_Questions_From_The_Logs/files/make_events.py`.

## Marking notes

- Selection must be done by `journalctl` (fields, `-t`, `-g`, `-p`, time range); `grep` only for counting boot lines.
- The script must not fail when a section has no entries (try it with `--since "-1min"`).
- Accept `-k` for section 3 if the student explains its "current boot" behaviour.
- `shellcheck` clean: arrays quoted as `"${src[@]}"`.
