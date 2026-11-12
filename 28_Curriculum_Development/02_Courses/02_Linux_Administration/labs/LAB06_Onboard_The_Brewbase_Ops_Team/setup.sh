#!/usr/bin/env bash
# C02-LAB06 setup (ubu1 or rocky1): checks the tools, records which lab accounts already exist,
# and prints the onboarding request. It creates no accounts: that is your job. Re-runs itself with sudo.
set -euo pipefail
if [[ $EUID -ne 0 ]]; then exec sudo bash "$0" "$@"; fi
STATE=/var/lib/c02-lab06
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v sudo >/dev/null || ! command -v visudo >/dev/null; then
  echo "Installing sudo"
  if command -v dnf >/dev/null; then dnf install -y -q sudo; else apt-get install -y -qq sudo; fi
fi
command -v useradd >/dev/null || { echo "FAIL useradd not found (shadow-utils / passwd package)" >&2; exit 1; }

mkdir -p "$STATE"
: > "$STATE/preexisting"
for name in asha ravi lena tom brewbase ops dev; do
  if getent passwd "$name" >/dev/null || getent group "$name" >/dev/null; then echo "$name" >> "$STATE/preexisting"; fi
done
if [[ -s $STATE/preexisting ]]; then
  echo "NOTE these names already exist and will be reused, never deleted by cleanup.sh: $(tr '\n' ' ' < "$STATE/preexisting")"
fi
cat "$here/files/request.md"
echo
echo "When you have done everything in the request, run: bash check.sh"
