#!/usr/bin/env bash
# C06-LAB13 setup: install gawk if needed and put the broken bb-monitor and a sample log in ~/c06-lab13.
#   bash setup.sh      on ubu1 (Ubuntu 24.04) or rocky1 (Rocky Linux 9); uses sudo only to install gawk
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab13"
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

if ! command -v gawk >/dev/null; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} == ubuntu || ${ID:-} == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gawk
  else
    as_root dnf install -y -q gawk
  fi
fi
mkdir -p "$work/samples"
cp "$here/files/monitor.sh" "$work/monitor.sh"        # always restore the broken version
chmod +x "$work/monitor.sh"
cp "$here/files/edge-sample.log" "$work/samples/edge-sample.log"
rm -f "$work/samples/regression.log"
cat <<EOF
The monitor is in $work/monitor.sh. It never raises an alert. Try it:
  cd $work && : > test.log && BB_ALERT_FILE=alerts.txt ./monitor.sh test.log
and in a second terminal append samples/edge-sample.log to test.log. Then: bash check.sh
EOF
