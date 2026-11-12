# C06-L06 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the output below comes from that run.

## script-doctor.sh

```bash
#!/usr/bin/env bash
#
# script-doctor.sh - find the classic "works on my laptop" faults in shell scripts before deploying them.
#
# Usage:   script-doctor.sh FILE...
# Checks:  CRLF line endings, shebang present and naming bash or sh, Bash features in a #!/bin/sh script,
#          execute bit, syntax (bash -n or sh -n), ShellCheck findings (if shellcheck is installed)
# Output:  "FILE: OK" or one "FILE: problem" line per problem
# Exit status: 0 no problems, 1 problems found, 2 usage error
#
readonly EXIT_OK=0 EXIT_PROBLEMS=1 EXIT_USAGE=2

problems=0
report() { printf '%s: %s\n' "$1" "$2"; problems=$((problems + 1)); }

# check FILE: print one line per problem found in FILE
check() {
  local f=$1 first interp before=$problems
  if [[ ! -f $f || ! -r $f ]]; then report "$f" "not a readable file"; return; fi

  [[ $(tr -dc '\r' <"$f" | wc -c) -eq 0 ]] || report "$f" "CRLF line endings (fix: sed -i 's/\r\$//' $f)"

  IFS= read -r first <"$f" || true
  first=${first%$'\r'}
  case $first in
    '#!/usr/bin/env bash'|'#!/bin/bash') interp='bash' ;;
    '#!/bin/sh'|'#!/usr/bin/env sh')     interp='sh' ;;
    '#!'*) interp=other; report "$f" "unusual interpreter: $first" ;;
    *)     interp=none;  report "$f" "no shebang on line 1" ;;
  esac

  if [[ $interp == sh ]] && grep -Eq '\[\[|^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=\(|\$\{[A-Za-z_][A-Za-z0-9_]*(,,|\^\^|//)|(^|[[:space:]])(source|local -n|mapfile|declare)[[:space:]]' "$f"; then
    report "$f" "Bash features in a #!/bin/sh script (use #!/usr/bin/env bash)"
  fi

  [[ -x $f ]] || report "$f" "not executable (fix: chmod +x $f)"

  if [[ $interp == sh ]]; then
    sh -n "$f" 2>/dev/null || report "$f" "syntax error under sh (run: sh -n $f)"
  else
    bash -n "$f" 2>/dev/null || report "$f" "syntax error (run: bash -n $f)"
  fi

  if command -v shellcheck >/dev/null && ! shellcheck "$f" >/dev/null 2>&1; then
    report "$f" "ShellCheck findings (run: shellcheck $f)"
  fi

  ((problems > before)) || printf '%s: OK\n' "$f"
}

main() {
  if (($# == 0)); then
    echo "usage: ${0##*/} FILE..." >&2
    exit "$EXIT_USAGE"
  fi
  local f
  for f in "$@"; do check "$f"; done
  ((problems == 0)) && exit "$EXIT_OK"
  exit "$EXIT_PROBLEMS"
}

main "$@"
```

## Test run

```text
$ ../script-doctor.sh *.sh; echo rc=$?
disk-report.sh: CRLF line endings (fix: sed -i 's/\r$//' disk-report.sh)
disk-report.sh: ShellCheck findings (run: shellcheck disk-report.sh)
menu-count.sh: Bash features in a #!/bin/sh script (use #!/usr/bin/env bash)
menu-count.sh: ShellCheck findings (run: shellcheck menu-count.sh)
sync-status.sh: OK
welcome-letters.sh: ShellCheck findings (run: shellcheck welcome-letters.sh)
rc=1
```

## Notes

- The test run above was made in Git Bash on Windows, where every file counts as executable and `sh` is Bash. On ubu1 the same run also reports `welcome-letters.sh: not executable (fix: chmod +x welcome-letters.sh)` and `menu-count.sh: syntax error under sh (run: sh -n menu-count.sh)` (expected, not captured here).
- `sync-status.sh` passes: a static check cannot know that `bbstat` is an alias that exists only in the author's shell. Only running it under `env -i` finds that, which is why the lab's harness runs scripts as well as inspecting them.
- The Bash-feature regex is a heuristic; for real projects let ShellCheck do it (`shellcheck -s sh`).

## Marking notes

| Criterion | Marks |
|---|---|
| CRLF, shebang and executable checks | 3 |
| Bash-in-sh detection and syntax check with the right shell | 3 |
| ShellCheck integration, one line per problem, OK line | 2 |
| Exit statuses and usage; passes its own check | 2 |
