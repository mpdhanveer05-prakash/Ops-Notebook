#!/usr/bin/env bash
# C02-LAB09 check: repository definition and key, installed packages, answer, pin, automatic updates and (Rocky)
# the rolled-back kubectl. Ubuntu 24.04 or Rocky Linux 9.
#   sudo bash check.sh            check your work (re-runs itself with sudo)
#   sudo bash check.sh --cleaned  confirm cleanup.sh removed what the lab added
# Prints PASS/FAIL lines; exits 0 only if everything passes.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/files/lab09-common.sh"
os=$(distro)
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  for f in "$APT_SOURCES" "$APT_KEYRING" "$DNF_REPO" "$STATE" "$here/answers.txt"; do
    [[ -e $f ]] && fail "$f still exists" || pass "$f is gone"
  done
  exit $((fails > 0))
fi

[[ -f $here/answers.txt ]] || { echo "FAIL answers.txt not found: run setup.sh first"; exit 1; }
ans=$(sed -n 's/^sshd_package=//p' "$here/answers.txt" | tr -d ' \r')
[[ $ans == openssh-server ]] && pass "answers.txt: /usr/sbin/sshd belongs to openssh-server" \
                             || fail "answers.txt: sshd_package is '$ans'; ask the package database which package owns /usr/sbin/sshd"

installed nginx && pass "nginx is installed" || fail "nginx is not installed"

if [[ $os == debian ]]; then
  if [[ -f $APT_SOURCES ]]; then
    pass "repository definition $APT_SOURCES exists (deb822 format)"
    grep -q "^URIs: *https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/deb/" "$APT_SOURCES" \
      && pass "it points at pkgs.k8s.io $K8S_MINOR" || fail "URIs is not https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/deb/"
    key=$(sed -n 's/^Signed-By: *//p' "$APT_SOURCES" | head -n 1)
    if [[ $key == /etc/apt/keyrings/* && -s $key ]]; then pass "Signed-By names $key, which exists"
    else fail "Signed-By is '${key:-missing}'; it must name a key file in /etc/apt/keyrings/"; fi
    [[ -n $key && -e $key && $(stat -c %a "$key") == 644 ]] && pass "the key file is readable (644)" || fail "the key file is not mode 644"
  else
    fail "no $APT_SOURCES: add the repository as a deb822 .sources file"
  fi
  if grep -rqs 'apt.kubernetes.io' /etc/apt/sources.list /etc/apt/sources.list.d/; then
    fail "a definition still uses the removed apt.kubernetes.io repository (DEP-45)"
  else
    pass "no definition uses the removed apt.kubernetes.io repository"
  fi
  if ls /etc/apt/trusted.gpg.d/ 2>/dev/null | grep -qi kube; then
    fail "a Kubernetes key is in the global trusted.gpg.d keyring (apt-key style)"
  else
    pass "no Kubernetes key in the global keyring"
  fi
  if installed kubectl && apt-cache policy kubectl | grep -A1 '\*\*\*' | grep -q pkgs.k8s.io; then
    pass "kubectl is installed from pkgs.k8s.io"
  else
    fail "kubectl is not installed from pkgs.k8s.io"
  fi
  apt-mark showhold | grep -qx kubectl && pass "kubectl is on hold" || fail "kubectl is not on hold"
  installed unattended-upgrades && pass "unattended-upgrades is installed" || fail "unattended-upgrades is not installed"
  for k in Update-Package-Lists Unattended-Upgrade; do
    v=$(apt-config dump | sed -n "s/^APT::Periodic::$k \"\(.*\)\";/\1/p" | tail -n 1)
    [[ $v == 1 ]] && pass "APT::Periodic::$k is \"1\"" || fail "APT::Periodic::$k is '${v:-unset}', expected \"1\""
  done
else
  if [[ -f $DNF_REPO ]]; then
    pass "repository definition $DNF_REPO exists"
    grep -q "^baseurl *= *https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/rpm/" "$DNF_REPO" \
      && pass "baseurl points at pkgs.k8s.io $K8S_MINOR" || fail "baseurl is not https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/rpm/"
    grep -q '^gpgcheck *= *1' "$DNF_REPO" && pass "gpgcheck=1" || fail "gpgcheck is not 1"
    grep -q '^gpgkey *= *https://' "$DNF_REPO" && pass "gpgkey is set" || fail "gpgkey is not set"
  else
    fail "no $DNF_REPO"
  fi
  ver=$(rpm -q --qf '%{VERSION}' kubectl 2>/dev/null || true)
  [[ $ver == "$K8S_TESTED" ]] && pass "kubectl is at the tested version $K8S_TESTED" \
                             || fail "kubectl version is '${ver:-not installed}', expected $K8S_TESTED"
  if dnf history list kubectl 2>/dev/null | grep -q 'Downgrade'; then
    pass "dnf history shows the upgrade was undone (a Downgrade transaction)"
  else
    fail "dnf history shows no Downgrade of kubectl: upgrade it, then use dnf history undo"
  fi
  if installed python3-dnf-plugin-versionlock && dnf versionlock list 2>/dev/null | grep -q '^kubectl-'; then
    pass "kubectl is versionlocked"
  else
    fail "kubectl is not versionlocked"
  fi
  installed dnf-automatic && pass "dnf-automatic is installed" || fail "dnf-automatic is not installed"
  conf=/etc/dnf/automatic.conf
  grep -qE '^upgrade_type *= *security' "$conf" 2>/dev/null && pass "upgrade_type = security" || fail "upgrade_type is not security"
  grep -qE '^apply_updates *= *yes' "$conf" 2>/dev/null && pass "apply_updates = yes" || fail "apply_updates is not yes"
  [[ $(systemctl is-enabled dnf-automatic.timer 2>/dev/null || true) == enabled ]] \
    && pass "dnf-automatic.timer is enabled" || fail "dnf-automatic.timer is not enabled"
fi

if ((fails == 0)); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $((fails > 0))
