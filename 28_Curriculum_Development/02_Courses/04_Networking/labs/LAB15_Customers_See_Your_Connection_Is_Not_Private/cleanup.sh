#!/usr/bin/env bash
# C04-LAB15 cleanup: remove the container and ~/c04-lab15 (CA keys, certificates, capture, key log, notes).
# The nginx:stable-alpine image and the installed packages are kept; remove the image with
#   docker rmi nginx:stable-alpine   if you want the disk space back.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/pki.sh
source "$LAB_DIR/files/pki.sh"

if command -v docker > /dev/null 2>&1; then
  dk rm -f "$CONTAINER" > /dev/null 2>&1 || true
fi
if [[ -n ${HOME:-} && -d $HOME/c04-lab15 ]]; then
  sudo rm -rf -- "$HOME/c04-lab15"     # sudo: the capture file may be owned by root
fi
echo "C04-LAB15 cleaned up: container $CONTAINER and $HOME/c04-lab15 removed."
