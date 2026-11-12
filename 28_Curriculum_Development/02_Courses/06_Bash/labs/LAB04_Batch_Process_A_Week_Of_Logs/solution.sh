#!/usr/bin/env bash
# C06-LAB04 reference solution: install the reference count-errors.sh into ~/c06-lab04.
set -euo pipefail
work="$HOME/c06-lab04"
mkdir -p "$work"
cat >"$work/count-errors.sh" <<'EOF'
#!/usr/bin/env bash
# count-errors.sh - count ERROR lines (level field = ERROR) per log file and in total.
# Usage:   count-errors.sh DIR
# Reads:   DIR/*.log and DIR/*.log.gz (names may contain spaces; last line may lack a newline)
# Output:  "NAME<TAB>COUNT" per file in byte order of the name, then "TOTAL<TAB>N"
# Exit status: 0 = report printed, 2 = usage error
export LC_ALL=C          # byte-order globbing, so the report order is the same everywhere
shopt -s nullglob

if [[ $# -ne 1 || ! -d $1 ]]; then
  printf 'usage: %s DIR\n' "${0##*/}" >&2
  exit 2
fi
dir=$1

# count_file FILE: print the number of lines whose second field is exactly ERROR
count_file() {
  local file=$1 n=0 _ts level _rest
  while IFS=' ' read -r _ts level _rest || [[ -n $_ts ]]; do
    [[ $level == ERROR ]] && n=$((n + 1))
  done < <(if [[ $file == *.gz ]]; then gzip -dc -- "$file"; else cat -- "$file"; fi)
  printf '%d\n' "$n"
}

total=0
files=("$dir"/*.log "$dir"/*.log.gz)
mapfile -t names < <(printf '%s\n' "${files[@]##*/}" | sort)
for name in "${names[@]}"; do
  count=$(count_file "$dir/$name")
  printf '%s\t%d\n' "$name" "$count"
  total=$((total + count))
done
printf 'TOTAL\t%d\n' "$total"
EOF
chmod +x "$work/count-errors.sh"
echo "Reference script installed: $work/count-errors.sh"
