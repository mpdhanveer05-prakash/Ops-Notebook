#!/usr/bin/env bash
# C05-LAB09 setup: install two demo systemd units (a small web server on 127.0.0.1:8091 and a unit
# that fails on every start), start them, and create ~/c05-lab09 with a starter svc_health.py.
#   bash setup.sh      on Ubuntu 24.04 (uses sudo for the units)
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab09"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
user=$(id -un)
for u in c05-demo-web c05-demo-flaky; do
  sed "s/@USER@/$user/" "$here/files/$u.service" | as_root tee "/etc/systemd/system/$u.service" > /dev/null
done
as_root systemctl daemon-reload
as_root systemctl restart c05-demo-web.service c05-demo-flaky.service || true   # flaky fails by design
mkdir -p "$work"
[[ -f $work/svc_health.py ]] || cp "$here/files/svc_health_starter.py" "$work/svc_health.py"
python3 --version
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if python3 -c 'import socket; socket.create_connection(("127.0.0.1", 8091), 1)' 2> /dev/null; then break; fi
  sleep 0.5
done
systemctl is-active c05-demo-web.service
echo "Ready: edit $work/svc_health.py"
