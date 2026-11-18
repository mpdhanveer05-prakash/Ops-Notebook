#!/usr/bin/env bash
# C04-LAB23 cleanup: stop the lab's services, remove the brewnet23 topology, /run/c04-lab23 and /etc/netns/h1,h2.
# Ubuntu Server 24.04 (ubu1). Packages installed by setup.sh are left in place (they are reused in later labs).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then exec sudo bash "$here/cleanup.sh" "$@"; fi
bash "$here/files/gauntlet.sh" stop
