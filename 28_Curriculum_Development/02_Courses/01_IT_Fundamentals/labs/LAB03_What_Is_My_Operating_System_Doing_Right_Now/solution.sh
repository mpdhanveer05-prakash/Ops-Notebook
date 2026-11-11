#!/usr/bin/env bash
# C01-LAB03 reference solution (Linux host path).
# Writes os-profile.txt from the commands in README.md. Writes only inside the lab folder.
set -euo pipefail

LAB_DIR="${C01_LAB03_DIR:-$HOME/c01-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/os-facts.sh
. "$HERE/files/os-facts.sh"
mkdir -p "$LAB_DIR"

os_name="$(osrel_get NAME)"
os_version="$(osrel_get VERSION)"
version_id="$(osrel_get VERSION_ID)"

net="$(net_drivers | head -n 1)"
storage="$(storage_drivers | head -n 1)"
last="$(last_apt_date)"
end="$(support_end_for "$version_id")"
if [ -z "$end" ]; then
  end="unknown"
  supported="unknown"
elif [[ "$end" > "$(date +%Y-%m)" || "$end" == "$(date +%Y-%m)" ]]; then
  supported="yes"
else
  supported="no"
fi

cat > "$LAB_DIR/os-profile.txt" <<EOF
# C01-LAB03 operating system profile (reference solution)
os_name: ${os_name:-unknown}
os_version: ${os_version:-unknown}
kernel_release: $(uname -r)
architecture: $(uname -m)
process_count: $(process_count)
users_logged_in: $(user_count)
network_driver: ${net:-none}
storage_driver: ${storage:-none}
last_update: ${last:-none}
support_end: $end
supported: $supported
EOF

echo "Wrote $LAB_DIR/os-profile.txt"
cat "$LAB_DIR/os-profile.txt"
