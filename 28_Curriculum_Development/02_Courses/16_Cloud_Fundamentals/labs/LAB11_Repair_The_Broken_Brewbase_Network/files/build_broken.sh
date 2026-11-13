#!/usr/bin/env bash
# build_broken.sh: rebuilds the LAB08/LAB09 network with the data subnet and injects the three LAB11 faults. Run as root.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NL_RUN="${NL_RUN:-/tmp/c16-netlab}" WITH_DB=1
# shellcheck disable=SC1091
source "$HERE/netlab.sh"
# shellcheck disable=SC1091
source "$HERE/rules.sh"
nl_up
rules_app_stateful                      # stateful, security-group-like rules on the app namespace
SKIP_DB_APP_RETURN=1 rules_router_stateless   # FAULT 2: no db -> app reply rule on the stateless router
nl_ns "$NS_APP" ip route del default    # FAULT 1: the private app subnet has lost its default route
mkdir -p "$NL_RUN/db"
nl_bg db "$NS_DB" python3 "$HERE/db_stub.py" --bind 127.0.0.1 --port 5432 --log "$NL_RUN/db/orders.log"   # FAULT 3
sleep 1
echo "network rebuilt with three faults"
