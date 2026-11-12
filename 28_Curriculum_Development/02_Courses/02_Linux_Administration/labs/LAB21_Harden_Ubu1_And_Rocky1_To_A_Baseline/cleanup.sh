#!/usr/bin/env bash
# C02-LAB21 cleanup: remove the lab's own artefacts (the legacy stand-in service, /srv/lab21-legacy and ~/lab21).
# The hardening baseline itself is meant to stay on ubu1 and rocky1: later labs and project P01 build on it.
# Verify with: bash check.sh --cleaned
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab21_common.sh
source "$here/files/lab21_common.sh"
as_root systemctl disable --now "$LEGACY_UNIT" >/dev/null 2>&1 || true
as_root rm -f "/etc/systemd/system/$LEGACY_UNIT.service"
as_root systemctl daemon-reload
as_root rm -rf /srv/lab21-legacy
rm -rf "$WORK"
echo "C02-LAB21 artefacts removed (baseline kept). Check: bash check.sh --cleaned"
