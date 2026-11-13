#!/usr/bin/env bash
# C05-LAB09 cleanup: stop and remove the demo units and delete ~/c05-lab09.
set -euo pipefail
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
for u in c05-demo-web c05-demo-flaky; do
  as_root systemctl stop "$u.service" 2> /dev/null || true
  as_root rm -f "/etc/systemd/system/$u.service"
done
as_root systemctl daemon-reload
as_root systemctl reset-failed c05-demo-web.service c05-demo-flaky.service 2> /dev/null || true
rm -rf "$HOME/c05-lab09"
echo "C05-LAB09 cleaned up"
