#!/usr/bin/env bash
# C06-LAB11 reference solution: writes redact.sh and set-config.sh into ~/c06-lab11.
set -euo pipefail
cd "$HOME/c06-lab11"

cat > redact.sh <<'EOF'
#!/usr/bin/env bash
# redact.sh - copy a Brewbase log from stdin to stdout with bearer tokens, email addresses and
# card-like numbers (13-19 digits, optionally grouped by spaces or dashes) replaced by labels.
# Usage: redact.sh < app.log > app-redacted.log
set -euo pipefail
token='s/([Bb][Ee][Aa][Rr][Ee][Rr])[ =:]+[A-Za-z0-9._~+/-]+=*/\1 [REDACTED-TOKEN]/g'
email='s/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/[REDACTED-EMAIL]/g'
card='s/(^|[^0-9A-Za-z-])[0-9]{4}([ -]?[0-9]{4}){2}[ -]?[0-9]{1,7}([^0-9]|$)/\1[REDACTED-CARD]\3/g'
exec sed -E -e "$token" -e "$email" -e "$card"
EOF

cat > set-config.sh <<'EOF'
#!/usr/bin/env bash
# set-config.sh - make sure an orders-api INI file has workers = 4 and timeout = 30 in [server]
# and ttl = 60 in [cache]. Idempotent: changes keys that exist, adds keys and sections that do not.
# Usage: set-config.sh FILE       Exit: 0 done, 2 usage error
set -euo pipefail
(( $# == 1 )) && [[ -f $1 && -w $1 ]] || { echo "usage: $0 FILE   (writable INI file)" >&2; exit 2; }
file=$1

set_key() {   # set_key SECTION KEY VALUE - section and key are fixed names here; values contain no / & or \
  local section=$1 key=$2 value=$3
  local header="^\[$section\][[:space:]]*\$"
  local range="/$header/,/^\[/"
  if ! grep -q "$header" "$file"; then
    printf '\n[%s]\n%s = %s\n' "$section" "$key" "$value" >> "$file"
  elif sed -n "${range}p" "$file" | grep -qE "^[[:space:]]*${key}[[:space:]]*="; then
    sed -i.bak -E "${range}s/^[[:space:]]*${key}[[:space:]]*=.*/$key = $value/" "$file"
  else
    sed -i.bak "/$header/a\
$key = $value" "$file"
  fi
}

set_key server workers 4
set_key server timeout 30
set_key cache ttl 60
rm -f "$file.bak"
EOF
chmod +x redact.sh set-config.sh
echo "wrote redact.sh and set-config.sh"
