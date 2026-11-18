#!/usr/bin/env bash
# C09-LAB02 "afternoon": replays an afternoon of untidy work in brewbase-ops, all at once:
#   - a bug fix and a documentation change in bin/check-orders (two separate hunks)
#   - a new option in bin/bb-logs
#   - a new section in README.md
#   - more log lines and a temporary file (which your ignore rules should hide)
# Run it once, after your import commit (README step 4).
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab02"
REPO="$DIR/brewbase-ops"

[[ -e "$DIR/.c09-lab02" ]] || { echo "FAIL $DIR not found: run setup.sh first" >&2; exit 1; }
if ! git -C "$REPO" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  echo "FAIL $REPO has no commit yet: make the import commit first (README step 3)" >&2; exit 1
fi
if [[ -e "$DIR/.afternoon-done" ]]; then
  echo "FAIL the afternoon's changes were already applied; run setup.sh to start the lab again" >&2; exit 1
fi
cd "$REPO"

# bin/check-orders: hunk 1 documents BB_TIMEOUT (docs); hunk 2 adds -f so HTTP errors count as failures (fix).
sed -i 's|^#   URL         health endpoint (default: http://localhost:8080/health)$|&\n#   BB_TIMEOUT  seconds to wait for an answer (default: 5)|' bin/check-orders
sed -i 's|^if curl -sS --max-time|if curl -fsS --max-time|' bin/check-orders

# bin/bb-logs: new --since option (feat).
cat > bin/bb-logs <<'EOF'
#!/usr/bin/env bash
# bb-logs: show the latest lines of the Brewbase orders log.
# Usage: bb-logs [--since TIMESTAMP] [LINES]
#   --since  only lines at or after TIMESTAMP (ISO 8601, for example 2026-11-12T09:00)
set -euo pipefail
log_dir="${BB_LOG_DIR:-/var/log/brewbase}"
lines=20
since=""
while [[ $# -gt 0 ]]; do
  case $1 in
    --since) since=$2; shift 2 ;;
    *) lines=$1; shift ;;
  esac
done
if [[ -n $since ]]; then
  awk -v s="$since" '$1 >= s' "$log_dir/orders.log" | tail -n "$lines"
else
  tail -n "$lines" "$log_dir/orders.log"
fi
EOF

# README.md: a table of scripts (docs).
cat >> README.md <<'EOF'

## Scripts

| Script | Purpose |
|---|---|
| `bin/check-orders` | Is the orders API healthy? `BB_TIMEOUT` sets how long to wait. |
| `bin/bb-logs` | Recent lines of the orders log, optionally only those after a given time. |
EOF

# Noise that the ignore rules should keep out of Git.
printf '%s\n' '2026-11-12T14:05:40Z order 1077 accepted' >> logs/orders.log
printf 'scratch\n' > tmp/afternoon-notes.tmp

touch "$DIR/.afternoon-done"
echo "Afternoon applied. Run git status, then split the work into three commits (README step 4)."
