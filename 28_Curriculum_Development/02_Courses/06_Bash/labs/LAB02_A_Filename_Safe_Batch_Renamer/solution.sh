#!/usr/bin/env bash
# C06-LAB02 reference solution: install the reference rename-receipts.sh into ~/c06-lab02.
set -euo pipefail
work="$HOME/c06-lab02"
[[ -d $work ]] || { echo "run setup.sh first" >&2; exit 1; }
cat >"$work/rename-receipts.sh" <<'EOF'
#!/usr/bin/env bash
# rename-receipts.sh - normalise Brewbase receipt export names in a directory.
# Usage:   rename-receipts.sh [--dry-run] DIR
# Scheme:  lower case; every character other than a-z 0-9 . becomes "-"; runs of "-" collapse to one;
#          leading/trailing "-" and "." are removed from the name before the .csv extension.
# Only files whose name ends in .csv (any case) are touched. Uses parameter expansion only.
# Exit status: 0 = done (or nothing to do), 1 = some files skipped because the target exists, 2 = usage error
shopt -s nullglob

dry_run=false
if [[ ${1:-} == --dry-run ]]; then
  dry_run=true
  shift
fi
if [[ $# -ne 1 || ! -d $1 ]]; then
  printf 'usage: %s [--dry-run] DIR\n' "${0##*/}" >&2
  exit 2
fi
dir=${1%/}

normalise() {
  local n=${1,,} stem
  n=${n//[^a-z0-9.]/-}
  while [[ $n == *--* ]]; do n=${n//--/-}; done
  stem=${n%.csv}
  while [[ $stem == [-.]* ]]; do stem=${stem#?}; done
  while [[ $stem == *[-.] ]]; do stem=${stem%?}; done
  printf '%s.csv' "$stem"
}

renamed=0 skipped=0
for path in "$dir"/*; do
  [[ -f $path ]] || continue
  old=${path##*/}
  [[ ${old,,} == *.csv ]] || continue
  new=$(normalise "$old")
  [[ $new == "$old" ]] && continue
  if [[ -e $dir/$new ]]; then
    printf 'skip: %q -> %q (target exists)\n' "$old" "$new" >&2
    skipped=$((skipped + 1))
    continue
  fi
  if $dry_run; then
    printf 'would rename: %q -> %q\n' "$old" "$new"
  else
    mv -n -- "$path" "$dir/$new"
    printf 'renamed: %q -> %q\n' "$old" "$new"
  fi
  renamed=$((renamed + 1))
done
printf '%d to rename, %d skipped%s\n' "$renamed" "$skipped" "$($dry_run && printf ' (dry run, nothing changed)')"
((skipped == 0)) || exit 1
exit 0
EOF
chmod +x "$work/rename-receipts.sh"
echo "Reference script installed: $work/rename-receipts.sh"
