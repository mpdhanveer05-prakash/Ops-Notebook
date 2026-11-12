#!/usr/bin/env bash
# C02-LAB23 Part A cleanup: unmount the image if needed and remove ~/lab23 and /mnt/rocky1-root.
# Verify with: bash check.sh --cleaned
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab23_common.sh
source "$here/files/lab23_common.sh"
if mountpoint -q "$MNT" 2>/dev/null; then as_root umount "$MNT"; fi
[[ -d $MNT ]] && as_root rmdir "$MNT"
rm -rf "$WORK"
echo "C02-LAB23 Part A removed. Check: bash check.sh --cleaned"
