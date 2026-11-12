#!/usr/bin/env bash
# C06-LAB03 reference solution: install the reference check-orders.sh into ~/c06-lab03.
set -euo pipefail
work="$HOME/c06-lab03"
mkdir -p "$work"
cat >"$work/check-orders.sh" <<'EOF'
#!/usr/bin/env bash
#
# check-orders.sh - one-line health check for the brewbase-orders service.
#
# Usage:   check-orders.sh            (no arguments; -h shows this help)
# Checks:  1. the systemd unit is active  2. something listens on the port
#          3. GET /healthz answers HTTP 200 within the time budget
# Config (environment, with defaults):
#   ORDERS_UNIT=brewbase-orders  ORDERS_PORT=3000  ORDERS_HOST=127.0.0.1  ORDERS_TIMEOUT=2
# Output:  one line starting OK:, DEGRADED:, DOWN: or UNKNOWN:
# Exit status:
#   0  healthy    1  degraded (running but /healthz slow or failing)
#   2  down (unit not active or port not listening)    3  usage error or missing tool

readonly UNIT=${ORDERS_UNIT:-brewbase-orders}
readonly PORT=${ORDERS_PORT:-3000}
readonly HOST=${ORDERS_HOST:-127.0.0.1}
readonly TIMEOUT=${ORDERS_TIMEOUT:-2}
readonly URL="http://${HOST}:${PORT}/healthz"

readonly EXIT_OK=0 EXIT_DEGRADED=1 EXIT_DOWN=2 EXIT_UNKNOWN=3

usage() {
  echo "usage: ${0##*/}   (configure with ORDERS_UNIT, ORDERS_PORT, ORDERS_HOST, ORDERS_TIMEOUT)" >&2
}

main() {
  case $# in
    0) ;;
    1) if [[ $1 == -h || $1 == --help ]]; then usage; exit "$EXIT_OK"; fi
       usage; exit "$EXIT_UNKNOWN" ;;
    *) usage; exit "$EXIT_UNKNOWN" ;;
  esac

  local tool
  for tool in systemctl ss curl; do
    if ! command -v "$tool" >/dev/null; then
      echo "UNKNOWN: $tool is not installed"
      exit "$EXIT_UNKNOWN"
    fi
  done

  if ! systemctl is-active --quiet "$UNIT"; then
    echo "DOWN: unit $UNIT is $(systemctl is-active "$UNIT")"
    exit "$EXIT_DOWN"
  fi

  if [[ -z $(ss -ltnH "sport = :$PORT") ]]; then
    echo "DOWN: unit $UNIT is active but nothing listens on port $PORT"
    exit "$EXIT_DOWN"
  fi

  local code rc
  code=$(curl --fail --silent --show-error --max-time "$TIMEOUT" \
              --output /dev/null --write-out '%{http_code}' "$URL" 2>/dev/null)
  rc=$?
  case $rc in
    0)  echo "OK: $UNIT active, port $PORT listening, /healthz HTTP $code"
        exit "$EXIT_OK" ;;
    28) echo "DEGRADED: /healthz did not answer within ${TIMEOUT}s"
        exit "$EXIT_DEGRADED" ;;
    22) echo "DEGRADED: /healthz returned HTTP $code"
        exit "$EXIT_DEGRADED" ;;
    *)  echo "DEGRADED: /healthz request failed (curl exit status $rc)"
        exit "$EXIT_DEGRADED" ;;
  esac
}

main "$@"
EOF
chmod +x "$work/check-orders.sh"
echo "Reference script installed: $work/check-orders.sh"
