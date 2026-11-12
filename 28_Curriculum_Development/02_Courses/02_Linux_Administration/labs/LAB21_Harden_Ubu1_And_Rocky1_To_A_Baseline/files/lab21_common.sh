# shellcheck shell=bash disable=SC2034
# C02-LAB21 shared settings and helpers, sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# Works on ubu1 (Ubuntu 24.04) and rocky1 (Rocky Linux 9). In CI (CI=true) nothing that could cut the runner off
# is applied: ufw rules are added but ufw is not enabled, and the "fully patched" item is skipped.
NET=${LAB21_NET:-192.168.56.0/24}     # your host-only network (C02-L18 inventory)
APP_PORT=3000                          # brewbase-orders
WORK="$HOME/lab21"                     # Lynis reports and notes
LEGACY_UNIT=lab21-legacy-ftp           # stand-in for an unused service found on the server
LEGACY_PORT=2121
JAIL=/etc/fail2ban/jail.d/50-baseline-sshd.local
SUDOERS_LOG=/etc/sudoers.d/50-baseline-logging
PWQ=/etc/security/pwquality.conf.d/50-baseline.conf
SSHD_DROPIN=/etc/ssh/sshd_config.d/10-baseline.conf   # sorts before 50-cloud-init.conf and 50-redhat.conf
IN_CI=${CI:-false}

as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}" in
  ubuntu) FAMILY=debian ;;
  rocky | almalinux | rhel) FAMILY=rhel ;;
  *) echo "ERROR: C02-LAB21 supports Ubuntu 24.04 and Rocky Linux 9 (found ${ID:-unknown})" >&2; exit 1 ;;
esac

pkg_install() {
  if [[ $FAMILY == debian ]]; then
    as_root apt-get update -qq
    as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$@"
  else
    as_root dnf install -y -q "$@"
  fi
}

# Run Lynis and keep its report: lynis_run before|after
lynis_run() {
  mkdir -p "$WORK"
  as_root lynis audit system --quick --no-colors >"$WORK/lynis-$1.txt" 2>&1 || true
  as_root cat /var/log/lynis-report.dat >"$WORK/lynis-$1.dat"
  echo "Lynis $1: hardening index $(lynis_index "$1")"
}
lynis_index() { sed -n 's/^hardening_index=//p' "$WORK/lynis-$1.dat" 2>/dev/null | head -n 1; }

ssh_unit() { if [[ $FAMILY == debian ]]; then echo ssh; else echo sshd; fi; }
