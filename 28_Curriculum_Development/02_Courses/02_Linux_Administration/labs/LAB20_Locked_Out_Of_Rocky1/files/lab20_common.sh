# shellcheck shell=bash disable=SC2034
# C02-LAB20 Part A shared settings and helpers. Sourced by setup.sh, solution.sh, check.sh and cleanup.sh.
# The practice server "rocky1-lab" is a second sshd on 127.0.0.20:2222. Nothing here touches the system sshd.
LAB_ETC=/etc/lab20
LAB_UNIT=lab20-sshd
LAB_UNIT_FILE=/etc/systemd/system/lab20-sshd.service
LAB_USER=lab20ops
LAB_ADDR=127.0.0.20
LAB_WRONG_ADDR=127.0.0.21
LAB_PORT=2222
LAB_NAME=rocky1-lab
LAB_FAMILY=inet
LAB_TABLE=lab20
CLIENT_DIR="$HOME/lab20"
DROPIN="$LAB_ETC/sshd_config.d/50-hardening.conf"

as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }

require_ubuntu() {
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ ${ID:-} != ubuntu ]]; then
    echo "ERROR: Part A is written for ubu1 (Ubuntu 24.04). On rocky1, do Part B instead (see README)." >&2
    exit 1
  fi
}

# Does a TCP connection to the practice server open within 3 seconds?
port_open() { timeout 3 bash -c "exec 3<>/dev/tcp/$1/$LAB_PORT" 2>/dev/null; }

# Remove everything Part A creates (used by setup.sh for a fresh start and by cleanup.sh).
lab_reset() {
  as_root systemctl disable --now "$LAB_UNIT" >/dev/null 2>&1 || true
  as_root systemctl reset-failed "$LAB_UNIT" >/dev/null 2>&1 || true
  as_root rm -f "$LAB_UNIT_FILE"
  as_root systemctl daemon-reload
  if command -v nft >/dev/null && as_root nft list table "$LAB_FAMILY" "$LAB_TABLE" >/dev/null 2>&1; then
    as_root nft delete table "$LAB_FAMILY" "$LAB_TABLE"
  fi
  as_root sed -i "/[[:space:]]${LAB_NAME}[[:space:]]*# C02-LAB20$/d" /etc/hosts
  if id "$LAB_USER" >/dev/null 2>&1; then as_root userdel -r "$LAB_USER" >/dev/null 2>&1 || true; fi
  if getent group "$LAB_USER" >/dev/null; then as_root groupdel "$LAB_USER" || true; fi
  as_root rm -rf "$LAB_ETC"
  rm -rf "$CLIENT_DIR"
}
