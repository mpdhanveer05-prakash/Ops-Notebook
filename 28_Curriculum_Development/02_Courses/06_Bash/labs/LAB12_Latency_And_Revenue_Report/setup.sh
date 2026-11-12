#!/usr/bin/env bash
# C06-LAB12 setup: install mawk and gawk, generate app.log, orders.csv and prices.csv in ~/c06-lab12.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo to install packages
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab12"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
need=()
command -v mawk >/dev/null || need+=(mawk)
command -v gawk >/dev/null || need+=(gawk)
if (( ${#need[@]} )); then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${need[@]}"
  else
    as_root dnf install -y -q epel-release      # mawk comes from EPEL on Rocky 9
    as_root dnf install -y -q "${need[@]}"
  fi
fi
echo "awk is $(readlink -f "$(command -v awk)")"
mawk -W version 2>&1 | head -n 1
gawk --version | head -n 1

mkdir -p "$work"
python3 "$here/files/gen_brewbase_logs.py" app 5000 "$work/app.log" 12
python3 "$here/files/gen_brewbase_logs.py" orders 3000 "$work/orders.csv" 12
cp "$here/files/prices.csv" "$work/prices.csv"
# Real logs are never perfectly clean: a stack trace and an order for an item that is not on the price list.
cat >> "$work/app.log" <<'EOF'
2026-11-10T09:54:13.002Z ERROR orders-api req=0badc0de unhandled exception
    at OrdersService.create (orders.js:88)
EOF
echo "BB-003001,matcha,1,paid" >> "$work/orders.csv"
[[ -f $work/report.sh ]] || printf '%s\n' '#!/usr/bin/env bash' '# report.sh - latency and revenue report (C06-LAB12). Use awk (and sort) only.' '' > "$work/report.sh"
wc -l "$work"/*.log "$work"/*.csv
