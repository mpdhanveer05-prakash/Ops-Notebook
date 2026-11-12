#!/usr/bin/env bash
# C02-LAB02 check. Run inside ubu1 and inside rocky1 as learner: bash check.sh
#   bash check.sh            OS, hostname, addresses, peer reachability, admin user, SSH, packages, lab files
#   bash check.sh --rebuilt  also proves ubu1 was rebuilt from code (cloud-init finished, markers present)
#   bash check.sh --cleaned  checks that cleanup.sh removed ~/c02-lab02
# On a machine that is not called ubu1 or rocky1 (for example a CI runner) the VM-only checks print SKIP.
# Addresses can be overridden: C02_UBU1_IP=... C02_ROCKY1_IP=... (UTM or Multipass users).
set -euo pipefail
LAB="${C02_LAB02_DIR:-$HOME/c02-lab02}"
mode="${1:-}"

if [[ $mode == --cleaned ]]; then
  if [[ -e "$LAB" ]]; then echo "FAIL $LAB still exists"; exit 1; fi
  echo "PASS $LAB removed"; exit 0
fi

# Some checks read root-only state (/etc/shadow via passwd -S); re-run once with sudo, keeping our settings.
if [[ $EUID -ne 0 ]] && command -v sudo >/dev/null; then
  exec sudo env C02_LAB02_DIR="$LAB" C02_UBU1_IP="${C02_UBU1_IP:-}" C02_ROCKY1_IP="${C02_ROCKY1_IP:-}" \
    C02_ADMIN_USER="${C02_ADMIN_USER:-}" bash "$0" "$@"
fi

UBU1_IP="${C02_UBU1_IP:-192.168.56.11}"
ROCKY1_IP="${C02_ROCKY1_IP:-192.168.56.12}"
ADMIN="${C02_ADMIN_USER:-learner}"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
skip() { echo "SKIP $*"; }

# shellcheck disable=SC1091
. /etc/os-release
host=$(hostname -s)
case "$host" in
  ubu1)   role=ubu1;   my_ip=$UBU1_IP;   peer=rocky1; peer_ip=$ROCKY1_IP ;;
  rocky1) role=rocky1; my_ip=$ROCKY1_IP; peer=ubu1;   peer_ip=$UBU1_IP ;;
  *)      role=generic ;;
esac

# --- 1. operating system ------------------------------------------------------------------
os="${ID:-}:${VERSION_ID:-}"
case "$role:$os" in
  ubu1:ubuntu:24.04|rocky1:rocky:9*|generic:ubuntu:24.04|generic:rocky:9*) pass "OS is ${PRETTY_NAME}" ;;
  *) fail "OS is ${PRETTY_NAME:-unknown}; expected Ubuntu 24.04 on ubu1 and Rocky Linux 9 on rocky1" ;;
esac
echo "INFO kernel $(uname -r)"

# --- 2. identity and network (VM only) ------------------------------------------------------
if [[ $role == generic ]]; then
  skip "hostname is '$host', not ubu1 or rocky1: hostname, address, peer, user and SSH checks need a lab VM"
else
  pass "hostname is $host"
  if ip -o -4 addr show | awk '{print $4}' | grep -x "$my_ip/24" >/dev/null; then
    pass "host-only address $my_ip/24 is configured"
  else
    fail "no interface has $my_ip/24 (ip -br address; lesson 4.3/4.4 or README B4/C3)"
  fi
  if ip route show default | grep . >/dev/null; then pass "default route via the NAT network exists"; else fail "no default route: the NAT adapter is down or has no DHCP address"; fi
  if getent hosts "$( [[ $role == ubu1 ]] && echo archive.ubuntu.com || echo download.rockylinux.org )" >/dev/null; then
    pass "DNS resolution works (internet through NAT)"
  else
    fail "cannot resolve the package mirror's name: check the NAT adapter"
  fi
  if ping -c 2 -W 2 "$peer_ip" >/dev/null 2>&1; then
    pass "$peer ($peer_ip) answers ping over the host-only network"
  else
    fail "$peer ($peer_ip) does not answer: is it running, and is its host-only address set?"
  fi

  admin_group=sudo; [[ $role == rocky1 ]] && admin_group=wheel
  if id "$ADMIN" >/dev/null 2>&1; then
    pass "user $ADMIN exists (uid $(id -u "$ADMIN"))"
    if id -nG "$ADMIN" | tr ' ' '\n' | grep -x "$admin_group" >/dev/null; then pass "$ADMIN is in the $admin_group group"; else fail "$ADMIN is not in $admin_group"; fi
  else
    fail "user $ADMIN not found"
  fi
  if passwd -S root 2>/dev/null | awk '{print $2}' | grep '^L' >/dev/null; then pass "root account is locked"; else fail "root has a usable password (lock it: sudo passwd -l root)"; fi

  if [[ $role == ubu1 ]]; then
    if systemctl is-active --quiet ssh.socket || systemctl is-active --quiet ssh.service; then pass "OpenSSH server is active (ssh.socket or ssh.service)"; else fail "OpenSSH server is not running: sudo apt install openssh-server"; fi
  else
    if systemctl is-active --quiet sshd.service; then pass "OpenSSH server is active (sshd.service)"; else fail "sshd is not running: sudo systemctl enable --now sshd"; fi
  fi
fi

# --- 3. baseline packages --------------------------------------------------------------------
if [[ $ID == ubuntu ]]; then
  for p in tree bash-completion vim jq tldr; do
    if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep "install ok installed" >/dev/null; then pass "package $p installed"; else fail "package $p missing: sudo apt install $p"; fi
  done
else
  for p in tree bash-completion vim-enhanced jq man-pages; do
    if rpm -q "$p" >/dev/null 2>&1; then pass "package $p installed"; else fail "package $p missing: sudo dnf install $p"; fi
  done
fi

# --- 4. lab files (Ubuntu, if the work folder exists) ------------------------------------------
if [[ $ID == ubuntu && -d "$LAB" ]]; then
  for f in ubu1-autoinstall.yaml ubu1-user-data.yaml; do
    if [[ ! -f "$LAB/$f" ]]; then fail "$f missing in $LAB"; continue; fi
    if grep -q 'REPLACE_' "$LAB/$f"; then fail "$f still contains REPLACE_ placeholders"; else pass "$f has no placeholders left"; fi
    if command -v cloud-init >/dev/null; then
      if cloud-init schema --config-file "$LAB/$f" >/dev/null 2>&1; then pass "$f passes cloud-init schema"; else fail "$f fails: cloud-init schema --config-file $LAB/$f"; fi
    elif python3 -c 'import sys, yaml; yaml.safe_load(open(sys.argv[1]))' "$LAB/$f" 2>/dev/null; then
      pass "$f is valid YAML"
    else
      fail "$f is not valid YAML (indentation?)"
    fi
  done
  if [[ -f "$LAB/seed.iso" ]] && file -b "$LAB/seed.iso" | grep -i "ISO 9660.*cidata" >/dev/null; then
    pass "seed.iso is an ISO 9660 image labelled cidata"
  elif [[ $mode == --rebuilt ]]; then
    skip "no seed.iso in $LAB (it lives on the host after the rebuild)"
  else
    fail "seed.iso missing or not labelled cidata (cloud-localds seed.iso ubu1-autoinstall.yaml meta-data)"
  fi
fi

# --- 5. rebuilt from code (ubu1, --rebuilt) ---------------------------------------------------
if [[ $mode == --rebuilt ]]; then
  if [[ $role != ubu1 ]]; then
    skip "--rebuilt applies to ubu1 only"
  else
    st=$(cloud-init status 2>/dev/null | awk '/^status:/ {print $2}' || true)
    if [[ $st == "done" ]]; then pass "cloud-init finished (status: done)"; else fail "cloud-init status is '${st:-unknown}' (cloud-init status --long)"; fi
    if [[ -f /etc/c02-lab02-cloud-init ]]; then pass "runcmd marker: $(cat /etc/c02-lab02-cloud-init)"; else fail "/etc/c02-lab02-cloud-init missing: the user-data runcmd did not run"; fi
    if [[ -f /etc/c02-lab02-autoinstalled ]]; then pass "autoinstall marker: $(cat /etc/c02-lab02-autoinstalled)"; else skip "no autoinstall marker (expected if you rebuilt with Multipass)"; fi
  fi
fi

if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
