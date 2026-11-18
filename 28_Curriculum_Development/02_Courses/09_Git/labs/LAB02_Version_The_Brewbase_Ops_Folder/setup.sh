#!/usr/bin/env bash
# C09-LAB02 setup: builds ~/c09-work/lab02/brewbase-ops, a Brewbase operations folder that is NOT yet a repository.
# It holds scripts and configuration (to version), plus logs, a .env secret, a swap file and tmp/ (to ignore).
# Re-running deletes the folder (and any repository in it) and starts again.
#   C09_WORK=/some/dir   build somewhere else (default ~/c09-work)
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab02"
REPO="$DIR/brewbase-ops"

if [[ -e "$DIR" && ! -e "$DIR/.c09-lab02" ]]; then
  echo "FAIL $DIR exists but was not created by this lab; move it away first." >&2
  exit 1
fi
rm -rf -- "$DIR"
mkdir -p "$REPO"/{bin,config,lib,logs/archive,tmp}
touch "$DIR/.c09-lab02"
cd "$REPO"

cat > README.md <<'EOF'
# brewbase-ops

Scripts and configuration used by the Brewbase operations team.
EOF

cat > bin/check-orders <<'EOF'
#!/usr/bin/env bash
# check-orders: report whether the Brewbase orders API is healthy.
#
# Usage: check-orders [URL]
#   URL         health endpoint (default: http://localhost:8080/health)
#
# Exit status: 0 when the API answers, 1 when it does not.
set -euo pipefail
. "$(dirname "$0")/../lib/common.sh"

url="${1:-http://localhost:8080/health}"
timeout="${BB_TIMEOUT:-5}"

log "checking $url (timeout ${timeout}s)"
if curl -sS --max-time "$timeout" "$url" >/dev/null; then
  echo "orders-api OK"
else
  echo "orders-api DOWN ($url)"
  exit 1
fi
EOF

cat > bin/bb-logs <<'EOF'
#!/usr/bin/env bash
# bb-logs: show the latest lines of the Brewbase orders log.
# Usage: bb-logs [LINES]
set -euo pipefail
log_dir="${BB_LOG_DIR:-/var/log/brewbase}"
lines="${1:-20}"
tail -n "$lines" "$log_dir/orders.log"
EOF

cat > lib/common.sh <<'EOF'
# common.sh: helpers shared by the brewbase-ops scripts (source it, do not run it).
log() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" >&2; }
EOF

printf '%s\n' '# brewbase orders service' 'listen_port=8080' 'currency=INR' 'orders_api=http://localhost:8080' > config/app.conf
printf '%s\n' '# Copy to .env and fill in real values. Never commit .env.' 'DB_PASSWORD=change-me' 'PAYMENT_API_KEY=change-me' > .env.example
printf '%s\n' 'DB_PASSWORD=Lab02-not-a-real-password' 'PAYMENT_API_KEY=lab02-fake-key-0000' > .env
printf '%s\n' '2026-11-12T08:59:58Z order 1041 accepted' '2026-11-12T09:01:12Z order 1042 accepted' > logs/orders.log
printf '%s\n' '2026-11-01T10:00:00Z order 0001 accepted' > logs/archive/orders-2026-11-01.log
printf 'swap file left by an editor\n' > bin/.check-orders.swp
printf '{"cached": true}\n' > tmp/report-cache.json
chmod +x bin/check-orders bin/bb-logs

cat <<EOF
Created $REPO (not yet a Git repository):
$(cd "$REPO" && find . -type f | sort | sed 's/^/  /')

Next: README steps 2-3 (ignore rules, git init, import commit), then: bash afternoon.sh
When you think you are done:  bash check.sh
EOF
