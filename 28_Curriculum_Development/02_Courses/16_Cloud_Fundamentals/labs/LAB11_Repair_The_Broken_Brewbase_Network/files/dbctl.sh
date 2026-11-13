#!/usr/bin/env bash
# dbctl.sh: stand-in for "edit listen_addresses in postgresql.conf and restart the service".
#   sudo bash dbctl.sh restart --bind ADDR     (the default bind is 127.0.0.1, like the broken start)
#   sudo bash dbctl.sh status
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}"
# shellcheck disable=SC1091
source "$HERE/netlab.sh"
case "${1:-}" in
  restart)
    shift; BIND=127.0.0.1
    [ "${1:-}" = "--bind" ] && BIND="${2:?address}"
    nl_kill db
    # processes started through ip netns exec can outlive the wrapper
    ip netns pids "$NS_DB" 2>/dev/null | xargs -r kill 2>/dev/null || true
    sleep 1
    mkdir -p "$NL_RUN/db"
    nl_bg db "$NS_DB" python3 "$HERE/db_stub.py" --bind "$BIND" --port 5432 --log "$NL_RUN/db/orders.log"
    sleep 1; echo "db restarted, bind=$BIND" ;;
  status) ip netns exec "$NS_DB" ss -ltn ;;
  *) echo "usage: sudo bash dbctl.sh restart [--bind ADDR] | status" >&2; exit 2 ;;
esac
