# C06-L01 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the outputs below come from that run (your home path will differ).

## argv-report.sh

```bash
#!/usr/bin/env bash
# argv-report.sh - show the argument list a command line would produce, without running the command.
# Usage: argv-report.sh [-C DIR] 'COMMAND LINE'
# Exit status: 0 = report printed, 2 = usage error
usage() { echo "usage: ${0##*/} [-C DIR] 'COMMAND LINE'" >&2; exit 2; }

dir=.
if [[ ${1:-} == -C ]]; then
  [[ -n ${2:-} ]] || usage
  dir=$2
  shift 2
fi
[[ $# -eq 1 && -n $1 ]] || usage
line=$1

# Warn about $ outside quotes: delete '...' and "..." parts, then look for a remaining $
unquoted=$(sed -e "s/'[^']*'//g" -e 's/"[^"]*"//g' <<<"$line")
if [[ $unquoted == *'$'* ]]; then
  echo "warning: unquoted \$ expansion - it will be word-split and globbed; consider double quotes" >&2
fi

# Replace the command name with printargs, so nothing is executed for real
case $line in
  *' '*) rest=${line#* } ;;
  *) rest= ;;
esac
# shellcheck disable=SC2329  # called inside the child bash via declare -f
printargs() {
  { set +x; } 2>/dev/null
  local i=0 a
  printf '%d argument(s)\n' "$#"
  for a in "$@"; do
    i=$((i + 1))
    printf '%3d <%s>\n' "$i" "$a"
  done
}
cd "$dir" || exit 2
bash -c "$(declare -f printargs); PS4='+ expanded: '; set -x; printargs $rest"
exit 0
```

## Sample runs

```text
$ ./argv-report.sh 'rm "$HOME"/*.nothing'
+ expanded: printargs '/home/learner/*.nothing'
1 argument(s)
  1 </home/learner/*.nothing>

$ export f="a b"; ./argv-report.sh 'rm $f'
warning: unquoted $ expansion - it will be word-split and globbed; consider double quotes
+ expanded: printargs a b
2 argument(s)
  1 <a>
  2 <b>

$ ./argv-report.sh; echo $?
usage: argv-report.sh [-C DIR] 'COMMAND LINE'
2
```

## How it works

- The command name is cut off with `${line#* }` and replaced by `printargs`, so `rm`, `mv` or `cp` never run. The remaining words go through the normal pipeline in a **child** Bash, which is exactly what we want to observe.
- `declare -f printargs` prints the function's source so the child shell gets the same function. ShellCheck cannot see that call, hence the documented `disable=SC2329`.
- `{ set +x; } 2>/dev/null` inside the function stops tracing after the one line that matters.
- The warning removes quoted parts with `sed` and looks for any `$` left. It is deliberately simple: it does not understand escaped quotes or `$` inside `$( )`; the requirement allowed that.

## Marking notes

| Criterion | Marks |
|---|---|
| Command is never executed (first word replaced) | 3 |
| Correct, numbered argument list including empty arguments | 3 |
| Warning for unquoted `$`, on standard error | 2 |
| `-C DIR`, usage and exit 2 | 1 |
| ShellCheck clean | 1 |

A common weaker answer runs `eval "printargs $rest"` in the script's own shell: it works, but the line can then change the script's variables (try `'x IFS=,'`). A child Bash isolates it. Accept either if the learner explains the risk.
