#!/usr/bin/env bash
# C02-LAB02 setup: run as your normal user (learner) inside ubu1 or rocky1. No sudo needed.
# Creates ~/c02-lab02 (or $C02_LAB02_DIR) with the cloud-init templates and the lab inventory template.
# Re-running keeps files you have already edited.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB="${C02_LAB02_DIR:-$HOME/c02-lab02}"

if [[ -e "$LAB" && ! -e "$LAB/.c02-lab02" ]]; then
  echo "FAIL $LAB exists but was not created by this lab; move it away or set C02_LAB02_DIR." >&2
  exit 1
fi

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  case "${ID:-}:${VERSION_ID:-}" in
    ubuntu:24.04|rocky:9*) echo "OS: ${PRETTY_NAME:-$ID}" ;;
    *) echo "WARN this lab is written for Ubuntu 24.04 and Rocky Linux 9; found ${PRETTY_NAME:-unknown}" ;;
  esac
fi

mkdir -p "$LAB"
touch "$LAB/.c02-lab02"
for f in ubu1-autoinstall.yaml ubu1-user-data.yaml meta-data lab-inventory.md; do
  if [[ -e "$LAB/$f" ]]; then
    echo "kept   $LAB/$f (already exists)"
  else
    cp "$here/files/$f" "$LAB/$f"
    echo "copied $LAB/$f"
  fi
done
echo "Lab ready in $LAB. Next: follow Part D of the README, then run: bash check.sh"
