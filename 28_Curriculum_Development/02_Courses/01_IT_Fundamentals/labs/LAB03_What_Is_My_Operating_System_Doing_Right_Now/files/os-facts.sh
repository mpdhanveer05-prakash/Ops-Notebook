# C01-LAB03 helper functions, sourced by solution.sh and check.sh (not run on its own).
# Each function reads one fact from the running Linux system. Paths can be redirected with
# environment variables so the logic can be tested against a sample tree.
# shellcheck shell=bash

SYS="${C01_LAB03_SYSFS:-/sys}"
OS_RELEASE="${C01_LAB03_OS_RELEASE:-/etc/os-release}"
APT_LOG="${C01_LAB03_APT_LOG:-/var/log/apt/history.log}"

# Value of KEY in /etc/os-release, without quotes.
osrel_get() {
  sed -n "s/^$1=//p" "$OS_RELEASE" 2>/dev/null | head -n 1 | sed 's/^"//; s/"$//'
}

# Print the driver of PATH and of every parent device above it, one per line.
# A storage disk sits below its controller, so the chain is for example "sd", then "ahci".
drivers_up() {
  local d=$1
  while [ -n "$d" ] && [ "$d" != "/" ] && [ "$d" != "$SYS" ] && [ "$d" != "." ]; do
    if [ -L "$d/driver" ]; then
      basename "$(readlink -f "$d/driver")"
    fi
    d=$(dirname "$d")
  done
}

# Drivers of every network interface that is backed by a device (skips lo, bridges, VPNs).
net_drivers() {
  local n
  for n in "$SYS"/class/net/*; do
    [ -e "$n/device" ] || continue
    drivers_up "$(readlink -f "$n/device")"
  done | awk '!seen[$0]++'
}

# Name of the disk that holds the root filesystem (for example sda, nvme0n1, vda).
root_disk() {
  local src disk=""
  if command -v findmnt >/dev/null 2>&1 && command -v lsblk >/dev/null 2>&1; then
    src=$(findmnt -n -o SOURCE / 2>/dev/null || true)
    if [ -n "$src" ]; then
      disk=$(lsblk -r -n -s -o NAME,TYPE "$src" 2>/dev/null | awk '$2 == "disk" {print $1}' | tail -n 1 || true)
    fi
  fi
  if [ -z "$disk" ]; then
    disk=$(for b in "$SYS"/block/*; do basename "$b"; done 2>/dev/null \
      | grep -vE '^(loop|ram|zram|sr|fd|dm-|md)' | head -n 1 || true)
  fi
  printf '%s' "$disk"
}

# Drivers for the root disk and the controllers above it.
storage_drivers() {
  local disk
  disk=$(root_disk)
  [ -n "$disk" ] && [ -e "$SYS/block/$disk" ] || return 0
  drivers_up "$(readlink -f "$SYS/block/$disk")" | awk '!seen[$0]++'
}

process_count() { ps -e | tail -n +2 | wc -l | tr -d ' '; }
user_count() { who | awk '{print $1}' | sort -u | wc -l | tr -d ' '; }

# Date (YYYY-MM-DD) of the most recent apt run in the history log, or nothing.
last_apt_date() {
  grep '^Start-Date:' "$APT_LOG" 2>/dev/null | tail -n 1 | awk '{print $2}'
}

# End of standard security maintenance (YYYY-MM) for Ubuntu LTS releases, from
# ubuntu.com/about/release-cycle (checked 2026-11-12). Empty for anything else.
support_end_for() {
  case "$1" in
    22.04) echo 2027-05 ;;
    24.04) echo 2029-05 ;;
    26.04) echo 2031-05 ;;
    *) echo "" ;;
  esac
}
