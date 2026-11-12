#!/usr/bin/env bash
# C02-LAB24 setup: install ShellCheck and prepare ~/lab24 with a sample CSV and an empty script to start from.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo to install ShellCheck
# Works as root without sudo too (as in a Rocky Linux container).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/lab24"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
# shellcheck disable=SC1091
. /etc/os-release

echo "== 1/2 ShellCheck"
if ! command -v shellcheck >/dev/null; then
  if [[ ${ID:-} == ubuntu ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq shellcheck
  else
    as_root dnf install -y -q epel-release
    as_root dnf install -y -q ShellCheck
  fi
fi
shellcheck --version | sed -n 2p

echo "== 2/2 work folder $work"
mkdir -p "$work"
cp "$here/files/users.csv" "$work/users.csv"
if [[ ! -f $work/onboard.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# onboard.sh - create missing groups and users from a CSV file (C02-LAB24)' '' >"$work/onboard.sh"
  chmod +x "$work/onboard.sh"
fi
ls -l "$work"
cat <<EOF

Write $work/onboard.sh (README, "The specification"). Try it on $work/users.csv:
  sudo ~/lab24/onboard.sh ~/lab24/users.csv
Then let the checker test it with its own data:  bash check.sh
EOF
