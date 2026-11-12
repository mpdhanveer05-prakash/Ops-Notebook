# C06-L07 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the output below comes from that run.

## prune-archives.sh

```bash
#!/usr/bin/env bash
#
# prune-archives.sh - delete old Brewbase backup archives, keeping the newest ones.
#
# Usage:   prune-archives.sh [--dry-run] DIR KEEP
#          deletes DIR/menu-*.tar.gz except the KEEP newest (by name, which sorts by date)
# Exit status: 0 done, 1 a deletion failed, 2 usage or unsafe argument
#
set -euo pipefail
shopt -s inherit_errexit nullglob

readonly EXIT_FAIL=1 EXIT_USAGE=2
die() { local status=$1; shift; printf '%s: ERROR: %s\n' "${0##*/}" "$*" >&2; exit "$status"; }

main() {
  local dry_run=false
  if [[ ${1-} == --dry-run ]]; then dry_run=true; shift; fi
  (($# == 2)) || die "$EXIT_USAGE" "usage: ${0##*/} [--dry-run] DIR KEEP"
  local dir=${1%/} keep=$2
  [[ -n $dir && -d $dir ]] || die "$EXIT_USAGE" "not a directory: '$dir'"
  local real
  real=$(cd "$dir" && pwd -P) || die "$EXIT_USAGE" "cannot enter $dir"
  [[ $real != / && $real != "$(cd ~ && pwd -P)" ]] || die "$EXIT_USAGE" "refusing to prune $real"
  if [[ ! $keep =~ ^[0-9]+$ ]] || ((keep < 1)); then
    die "$EXIT_USAGE" "KEEP must be a whole number >= 1, got '$keep'"
  fi

  local archives=("$real"/menu-*.tar.gz)
  local count=${#archives[@]}
  if ((count <= keep)); then
    echo "nothing to prune: $count archive(s), keeping $keep"
    return 0
  fi
  local f status=0
  for f in "${archives[@]:0:count-keep}"; do        # glob results are sorted, oldest first
    if $dry_run; then
      echo "would delete ${f##*/}"
    elif rm -f -- "${f:?}"; then
      echo "deleted ${f##*/}"
    else
      printf '%s: cannot delete %s\n' "${0##*/}" "$f" >&2
      status=$EXIT_FAIL
    fi
  done
  return "$status"
}

main "$@"
```

## Test run

```text
$ ./prune-archives.sh --dry-run bk 3; ... (five runs, see the acceptance criteria)
would delete menu-20261101-020000.tar.gz
would delete menu-20261102-020000.tar.gz
rc=0
deleted menu-20261101-020000.tar.gz
deleted menu-20261102-020000.tar.gz
rc=0
nothing to prune: 3 archive(s), keeping 3
rc=0
prune-archives.sh: ERROR: not a directory: ''
rc=2
prune-archives.sh: ERROR: KEEP must be a whole number >= 1, got '0'
rc=2
```

## Notes

- Every check runs before the glob is expanded, so no input can reach `rm` unvalidated.
- `pwd -P` resolves symbolic links: a link named `bk` pointing at `/` is refused too.
- `rm -f -- "${f:?}"` is belt and braces: `f` always comes from the glob, but the guard costs nothing.
- `if rm ...` keeps a single failed deletion from stopping the loop under `set -e`; the status is reported at the end.

## Marking notes

| Criterion | Marks |
|---|---|
| All validation before any deletion, exit 2 with messages | 3 |
| Correct selection of the KEEP newest, only `menu-*.tar.gz` | 2 |
| Dry run, per-file output, continue-on-failure with exit 1 | 2 |
| Strict mode plus explicit checks, `--` and `:?` guard | 2 |
| ShellCheck clean | 1 |
