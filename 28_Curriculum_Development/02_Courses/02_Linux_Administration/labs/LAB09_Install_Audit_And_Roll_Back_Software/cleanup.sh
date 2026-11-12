#!/usr/bin/env bash
# C02-LAB09 cleanup: remove the Kubernetes repository, key and kubectl, and the packages and settings the lab added.
# Packages that were installed before setup.sh ran are kept; saved automatic-update settings are restored.
# Verify with: sudo bash check.sh --cleaned
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/files/lab09-common.sh"
os=$(distro)
before() { [[ -f $STATE/before ]] && grep -qx "$1" "$STATE/before"; }
added() { installed "$1" && ! before "$1"; }

if [[ $os == debian ]]; then
  apt-mark unhold kubectl >/dev/null 2>&1 || true
  if added kubectl; then apt-get purge -y -q kubectl; fi
  rm -f "$APT_SOURCES" "$APT_KEYRING"
  for p in nginx nginx-common unattended-upgrades; do
    if added "$p"; then apt-get purge -y -q "$p"; fi
  done
  apt-get autoremove -y -q
  if [[ -f $STATE/20auto-upgrades.orig ]]; then cp -p "$STATE/20auto-upgrades.orig" /etc/apt/apt.conf.d/20auto-upgrades
  elif ! before unattended-upgrades; then rm -f /etc/apt/apt.conf.d/20auto-upgrades; fi
  apt-get update -q || true
else
  if installed python3-dnf-plugin-versionlock; then dnf versionlock delete kubectl >/dev/null 2>&1 || true; fi
  if added kubectl; then dnf remove -y -q kubectl; fi
  rm -f "$DNF_REPO"
  if [[ -f $STATE/automatic.conf.orig ]]; then cp -p "$STATE/automatic.conf.orig" /etc/dnf/automatic.conf; fi
  if ! before timer-enabled; then systemctl disable --now dnf-automatic.timer >/dev/null 2>&1 || true; fi
  for p in dnf-automatic python3-dnf-plugin-versionlock nginx; do
    if added "$p"; then dnf remove -y -q "$p"; fi
  done
fi
rm -rf "$STATE" "$here/answers.txt"
echo "cleanup: done"
