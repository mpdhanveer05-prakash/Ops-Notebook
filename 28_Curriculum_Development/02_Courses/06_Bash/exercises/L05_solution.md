# C06-L05 Practical assignment: reference solution

Open only after you have a complete answer of your own. This is one good answer; yours may be organised differently.

Checked with `bash -n` and ShellCheck 0.11.0 (no findings) and run in Git Bash (Bash 5.3) on the author's workstation; the output below comes from that run.

## bb-du

```bash
#!/usr/bin/env bash
#
# bb-du - show the largest subdirectories of one or more directories.
#
# Usage: bb-du [-n N] [--sort size|name] DIR...
#   -n, --top N        show at most N entries per DIR (default 5)
#   -s, --sort KEY     size (largest first, default) or name
#   -h, --help         show this help and exit
#   -V, --version      show the version and exit
# Output: "SIZE_KIB<TAB>PATH" lines, one block per DIR
# Exit status: 0 all directories reported, 2 usage error, 3 at least one DIR could not be read
#
readonly PROG=bb-du VERSION=0.1.0
readonly EXIT_OK=0 EXIT_USAGE=2 EXIT_INPUT=3

usage() {
  cat <<EOF
usage: $PROG [-n N] [--sort size|name] DIR...
       $PROG -h | -V
EOF
}
warn() { printf '%s: %s\n' "$PROG" "$*" >&2; }
usage_error() { warn "$*"; usage >&2; exit "$EXIT_USAGE"; }

# report DIR TOP KEY: print the TOP largest (or first by name) subdirectories of DIR
report() {
  local dir=$1 top=$2 key=$3 sort_opts=('-k1,1nr')
  [[ $key == name ]] && sort_opts=(-t $'\t' '-k2,2')
  du -sk -- "$dir"/*/ 2>/dev/null | LC_ALL=C sort "${sort_opts[@]}" | head -n "$top"
}

main() {
  local top=5 key=size
  while (($#)); do
    case $1 in
      -n|--top)   [[ -n ${2-} ]] || usage_error "option $1 needs a value"; top=$2; shift 2 ;;
      --top=*)    top=${1#*=}; shift ;;
      -s|--sort)  [[ -n ${2-} ]] || usage_error "option $1 needs a value"; key=$2; shift 2 ;;
      --sort=*)   key=${1#*=}; shift ;;
      -h|--help)  usage; exit "$EXIT_OK" ;;
      -V|--version) echo "$PROG $VERSION"; exit "$EXIT_OK" ;;
      --)         shift; break ;;
      -*)         usage_error "unknown option: $1" ;;
      *)          break ;;
    esac
  done
  (($# > 0)) || usage_error "at least one DIR is required"
  [[ $top =~ ^[1-9][0-9]*$ ]] || usage_error "invalid -n '$top' (a positive whole number)"
  [[ $key == size || $key == name ]] || usage_error "invalid --sort '$key' (size or name)"

  local dir status=$EXIT_OK
  for dir in "$@"; do
    if [[ ! -d $dir || ! -r $dir ]]; then
      warn "cannot read directory: $dir"
      status=$EXIT_INPUT
      continue
    fi
    report "${dir%/}" "$top" "$key"
  done
  exit "$status"
}

main "$@"
```

## Test run

```text
$ ./bb-du -n 2 dt; echo rc=$?; ./bb-du --sort=name dt /nope; echo rc=$?
296	dt/web/
120	dt/old logs/
rc=0
0	dt/cache/
120	dt/old logs/
296	dt/web/
bb-du: cannot read directory: /nope
rc=3
```

## Notes

- `du -sk -- "$dir"/*/` reports only directories because of the trailing slash; `du` prints the path as given, with the slash.
- The sort options live in an array, so one pipeline handles both keys; `LC_ALL=C` makes name order the same on every machine.
- With `nullglob` off, an empty DIR makes `du` complain about the literal pattern; the reference sends that to `/dev/null` and prints nothing for the DIR.

## Marking notes

| Criterion | Marks |
|---|---|
| Parser: short and long forms, `--`, value checks, unknown options | 3 |
| Validation and usage errors (exit 2) | 2 |
| Work function with `local`, correct sorting and limit, names with spaces | 3 |
| Continues after a bad DIR, exit 3 | 1 |
| ShellCheck clean | 1 |
