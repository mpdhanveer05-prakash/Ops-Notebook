# shellcheck shell=bash disable=SC2034
# C02-LAB25 shared settings, sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# The lab turns a fresh Rocky Linux 9 VM (a clone of rocky1, or rocky1 itself after a snapshot) into "legacy1".
# On a CI runner (CI=true) only the faults that cannot hurt the runner are applied: the failed unit and the
# unknown listener. The clock, kernel and hostname faults need a VM you can reboot.
IN_CI=${CI:-false}
FAILED_UNIT=nightly-report
DEBUG_UNIT=legacy-debug
DEBUG_PORT=8081
LEGACY_DIR=/opt/legacy
RUNBOOK=${LAB25_RUNBOOK:-$HOME/runbook-legacy1.md}

as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}" in
  ubuntu) FAMILY=debian ;;
  rocky | almalinux | rhel) FAMILY=rhel ;;
  *) echo "ERROR: C02-LAB25 supports Rocky Linux 9 (and Ubuntu 24.04 for the CI subset)" >&2; exit 1 ;;
esac

# The time service of each family
time_unit() { if [[ $FAMILY == rhel ]]; then echo chronyd; else echo systemd-timesyncd; fi; }

# Newest installed kernel version string, comparable with uname -r
newest_kernel() {
  if [[ $FAMILY == rhel ]]; then
    rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core | sort -V | tail -n 1
  else
    find /boot -maxdepth 1 -name 'vmlinuz-*' -printf '%f\n' | sed 's/^vmlinuz-//' | sort -V | tail -n 1
  fi
}

# Is a reboot pending? Exit 0 = yes.
reboot_pending() {
  if [[ $FAMILY == rhel ]]; then
    ! dnf -q needs-restarting -r >/dev/null 2>&1
  else
    [[ -e /var/run/reboot-required ]]
  fi
}
