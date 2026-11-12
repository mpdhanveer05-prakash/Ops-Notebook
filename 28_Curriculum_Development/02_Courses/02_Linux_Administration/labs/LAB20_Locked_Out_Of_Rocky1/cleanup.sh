#!/usr/bin/env bash
# C02-LAB20 Part A cleanup: remove the practice server, its account, unit, hosts entry, nftables table and the
# client files in ~/lab20. Uses sudo. Verify with: bash check.sh --cleaned
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab20_common.sh
source "$here/files/lab20_common.sh"
lab_reset
echo "C02-LAB20 Part A removed. Check: bash check.sh --cleaned"
