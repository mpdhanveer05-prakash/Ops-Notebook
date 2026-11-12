#!/usr/bin/env bash
# C06-LAB08 setup: build three release archives in ~/c06-lab08/dist, a release layout in
# ~/c06-lab08/srv/brewbase-web (current -> releases/1.0.0) and a starter switch-release.sh.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab08"
for t in curl flock python3 tar; do
  command -v "$t" >/dev/null || { echo "missing $t: sudo apt-get install -y curl util-linux python3 tar" >&2; exit 1; }
done
mkdir -p "$work"
bash "$here/files/make-dist.sh" "$work/dist" "$work/srv/brewbase-web"
cp "$here/files/release_server.py" "$work/release_server.py"
if [[ ! -f $work/switch-release.sh ]]; then
  printf '%s\n' '#!/usr/bin/env bash' '# switch-release.sh - download a release and switch current to it, safely (C06-LAB08)' '' >"$work/switch-release.sh"
  chmod +x "$work/switch-release.sh"
fi
ls -l "$work/dist" "$work/srv/brewbase-web"
cat <<EOF

Start the test server in a second terminal:
  python3 ~/c06-lab08/release_server.py ~/c06-lab08/dist 18088 --log ~/c06-lab08/server.log
Then write ~/c06-lab08/switch-release.sh and try:
  BB_WEB_ROOT=~/c06-lab08/srv/brewbase-web ~/c06-lab08/switch-release.sh -v 1.1.0
Finally: bash check.sh
EOF
