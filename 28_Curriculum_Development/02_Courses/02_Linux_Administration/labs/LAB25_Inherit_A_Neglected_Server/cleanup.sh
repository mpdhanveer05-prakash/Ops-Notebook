#!/usr/bin/env bash
# C02-LAB25 cleanup: remove the lab's units and /opt/legacy. It does not rename the VM back or undo your fixes
# (time sync on, kernel rebooted): those are the healthy state. Keep your runbook. Verify: bash check.sh --cleaned
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab25_common.sh
source "$here/files/lab25_common.sh"
for u in "$FAILED_UNIT" "$DEBUG_UNIT"; do
  as_root systemctl disable --now "$u" >/dev/null 2>&1 || true
  as_root rm -f "/etc/systemd/system/$u.service"
done
as_root systemctl daemon-reload
as_root systemctl reset-failed >/dev/null 2>&1 || true
as_root rm -rf "$LEGACY_DIR" /var/tmp/nightly-report.txt
if [[ $IN_CI == true ]]; then rm -f "$RUNBOOK"; fi
echo "C02-LAB25 units and $LEGACY_DIR removed. Check: bash check.sh --cleaned"
