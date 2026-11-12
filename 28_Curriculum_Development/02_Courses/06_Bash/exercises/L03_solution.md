# C06-L03 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3, GNU coreutils `stat` and `touch`) on the author's workstation against test files created with `touch -d`; the outputs below come from that run (the directory path is shortened).

## check-backup-age.sh

```bash
#!/usr/bin/env bash
#
# check-backup-age.sh - is the newest Brewbase backup recent and non-empty?
#
# Usage:   check-backup-age.sh [-h] DIR
# Config:  WARN_HOURS (default 26)  CRIT_HOURS (default 50)
# Output:  one line starting OK:, WARNING:, CRITICAL: or UNKNOWN:
# Exit status: 0 ok, 1 warning (old or empty), 2 critical (none or very old), 3 unknown/usage

readonly WARN_HOURS=${WARN_HOURS:-26}
readonly CRIT_HOURS=${CRIT_HOURS:-50}
readonly EXIT_OK=0 EXIT_WARN=1 EXIT_CRIT=2 EXIT_UNKNOWN=3

usage() { echo "usage: ${0##*/} [-h] DIR   (WARN_HOURS, CRIT_HOURS configure the limits)" >&2; }

main() {
  if [[ ${1:-} == -h || ${1:-} == --help ]]; then usage; exit "$EXIT_OK"; fi
  if [[ $# -ne 1 ]]; then usage; exit "$EXIT_UNKNOWN"; fi
  local dir=$1
  if [[ ! $WARN_HOURS =~ ^[0-9]+$ || ! $CRIT_HOURS =~ ^[0-9]+$ ]] || (( WARN_HOURS >= CRIT_HOURS )); then
    echo "UNKNOWN: WARN_HOURS and CRIT_HOURS must be whole numbers with WARN_HOURS < CRIT_HOURS"
    exit "$EXIT_UNKNOWN"
  fi
  if [[ ! -d $dir || ! -r $dir ]]; then
    echo "UNKNOWN: $dir is not a readable directory"
    exit "$EXIT_UNKNOWN"
  fi

  local newest="" f
  for f in "$dir"/*; do
    [[ -f $f ]] || continue
    if [[ -z $newest || $f -nt $newest ]]; then newest=$f; fi
  done
  if [[ -z $newest ]]; then
    echo "CRITICAL: no backup files in $dir"
    exit "$EXIT_CRIT"
  fi

  local now mtime age_h
  now=$(date +%s)
  mtime=$(stat -c %Y -- "$newest")
  age_h=$(( (now - mtime) / 3600 ))

  if (( age_h >= CRIT_HOURS )); then
    echo "CRITICAL: newest backup ${newest##*/} is ${age_h}h old (limit ${CRIT_HOURS}h)"
    exit "$EXIT_CRIT"
  elif [[ ! -s $newest ]]; then
    echo "WARNING: newest backup ${newest##*/} is empty"
    exit "$EXIT_WARN"
  elif (( age_h >= WARN_HOURS )); then
    echo "WARNING: newest backup ${newest##*/} is ${age_h}h old (limit ${WARN_HOURS}h)"
    exit "$EXIT_WARN"
  fi
  echo "OK: newest backup ${newest##*/} is ${age_h}h old"
  exit "$EXIT_OK"
}

main "$@"
```

## Test run

```text
$ ./check-backup-age.sh bk; echo rc=$?                       # empty directory
CRITICAL: no backup files in bk
rc=2
$ echo data > bk/menu-1.tar.gz; touch -d '30 hours ago' bk/menu-1.tar.gz
$ ./check-backup-age.sh bk; echo rc=$?
WARNING: newest backup menu-1.tar.gz is 30h old (limit 26h)
rc=1
$ : > bk/menu-2.tar.gz; ./check-backup-age.sh bk; echo rc=$?
WARNING: newest backup menu-2.tar.gz is empty
rc=1
$ echo x > bk/menu-2.tar.gz; ./check-backup-age.sh bk; echo rc=$?
OK: newest backup menu-2.tar.gz is 0h old
rc=0
$ WARN_HOURS=x ./check-backup-age.sh bk; echo rc=$?
UNKNOWN: WARN_HOURS and CRIT_HOURS must be whole numbers with WARN_HOURS < CRIT_HOURS
rc=3
$ ./check-backup-age.sh; echo rc=$?
usage: check-backup-age.sh [-h] DIR   (WARN_HOURS, CRIT_HOURS configure the limits)
rc=3
```

## Marking notes

| Criterion | Marks |
|---|---|
| Header with exit table, `readonly` constants, `main "$@"` | 2 |
| Validation of limits and directory (UNKNOWN, 3) | 2 |
| Newest file found with a glob and `-nt`, empty directory handled | 2 |
| Correct severity order and one-line messages with name and age | 3 |
| ShellCheck clean | 1 |

Common mistakes: comparing ages with `[[ $age > $limit ]]` (string comparison); using `ls -t | head -1` (breaks on unusual names and is flagged by ShellCheck); forgetting that an empty glob leaves the pattern itself in the loop variable.
