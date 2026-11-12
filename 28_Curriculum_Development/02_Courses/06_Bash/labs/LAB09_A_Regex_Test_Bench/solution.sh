#!/usr/bin/env bash
# C06-LAB09 reference solution: writes working patterns.conf and bench.sh into ~/c06-lab09.
set -euo pipefail
work="$HOME/c06-lab09"
cd "$work"
cat > patterns.conf <<'EOF'
# One ERE per field: NAME=REGEX (everything after the first = is the regex). Anchor with ^ and $.
timestamp=^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]\.[0-9]{3}Z$
ipv4=^((25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}(25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])$
request=^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) /[^ ]*$
status=^[1-5][0-9]{2}$
latency=^[0-9]+ms$
order=^BB-[0-9]{6}$
level=^(INFO|WARN|ERROR)$
email=^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$
EOF
cat > bench.sh <<'EOF'
#!/usr/bin/env bash
# bench.sh - test every pattern in patterns.conf against samples/<name>.match and .nomatch (C06-LAB09)
# Usage: bench.sh [PATTERNS_FILE]    Exit: 0 every sample classified correctly, 1 otherwise, 2 usage error
set -uo pipefail
conf=${1:-patterns.conf}
dir=$(dirname "$conf")
[[ -r $conf ]] || { echo "usage: $0 [PATTERNS_FILE]  ($conf not readable)" >&2; exit 2; }

bad=0 fields=0
while IFS= read -r entry || [[ -n $entry ]]; do
  [[ $entry =~ ^[[:space:]]*(#|$) ]] && continue      # skip comments and blank lines
  name=${entry%%=*} re=${entry#*=}
  fields=$((fields + 1))
  if [[ -z $re ]]; then echo "EMPTY    $name"; bad=1; continue; fi
  ok=1
  while IFS= read -r s; do
    [[ $s =~ $re ]] || { echo "MISSED   $name: '$s'"; ok=0; }
  done < "$dir/samples/$name.match"
  while IFS= read -r s; do
    [[ $s =~ $re ]] && { echo "WRONGLY  $name: '$s'"; ok=0; }
  done < "$dir/samples/$name.nomatch"
  if (( ok )); then echo "OK       $name"; else bad=1; fi
done < "$conf"

(( fields > 0 )) || { echo "no patterns found in $conf" >&2; exit 2; }
exit "$bad"
EOF
chmod +x bench.sh
./bench.sh
