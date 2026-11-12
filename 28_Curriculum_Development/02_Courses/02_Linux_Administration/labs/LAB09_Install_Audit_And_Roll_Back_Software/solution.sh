#!/usr/bin/env bash
# C02-LAB09 reference solution for Ubuntu 24.04 and Rocky Linux 9. Run setup.sh first. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/files/lab09-common.sh"
os=$(distro)
answer() { sed -i "s|^$1=.*|$1=$2|" "$here/answers.txt"; }

if [[ $os == debian ]]; then
  echo "== 1 nginx from the Ubuntu archive"
  apt-get update -q
  apt-get install -y -q nginx
  apt-cache policy nginx | head -n 3

  echo "== 2 pkgs.k8s.io $K8S_MINOR: key in /etc/apt/keyrings, deb822 .sources with Signed-By"
  install -d -m 0755 /etc/apt/keyrings
  curl -fsSL "https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/deb/Release.key" | gpg --dearmor --yes -o "$APT_KEYRING"
  chmod 0644 "$APT_KEYRING"
  cat > "$APT_SOURCES" <<EOF
Types: deb
URIs: https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/deb/
Suites: /
Signed-By: $APT_KEYRING
EOF
  apt-get update -q
  apt-mark unhold kubectl >/dev/null 2>&1 || true
  apt-get install -y -q kubectl

  echo "== 3 owner of /usr/sbin/sshd"
  dpkg -S /usr/sbin/sshd
  answer sshd_package "$(dpkg -S /usr/sbin/sshd | cut -d: -f1)"

  echo "== 4 hold kubectl"
  apt-mark hold kubectl

  echo "== 5 automatic security updates"
  apt-get install -y -q unattended-upgrades
  printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' \
    > /etc/apt/apt.conf.d/20auto-upgrades
  apt-config dump | grep -E 'APT::Periodic::(Update-Package-Lists|Unattended-Upgrade) '
else
  echo "== 1 nginx from AppStream"
  dnf install -y -q nginx
  rpm -q nginx

  echo "== 2 pkgs.k8s.io $K8S_MINOR repository with gpgcheck"
  cat > "$DNF_REPO" <<EOF
[kubernetes]
name=Kubernetes $K8S_MINOR
baseurl=https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/$K8S_MINOR/rpm/repodata/repomd.xml.key
EOF
  if installed python3-dnf-plugin-versionlock; then dnf versionlock delete kubectl >/dev/null 2>&1 || true; fi
  installed kubectl && dnf remove -y -q kubectl
  dnf install -y -q "kubectl-$K8S_TESTED"
  rpm -q kubectl

  echo "== 3 owner of /usr/sbin/sshd"
  rpm -qf /usr/sbin/sshd
  answer sshd_package "$(rpm -qf --qf '%{NAME}\n' /usr/sbin/sshd)"

  echo "== 6 upgrade kubectl, then undo it"
  dnf upgrade -y -q kubectl
  rpm -q kubectl
  dnf history list kubectl | head -n 4
  dnf history undo last -y -q
  rpm -q kubectl

  echo "== 4 versionlock kubectl at the restored version"
  dnf install -y -q python3-dnf-plugin-versionlock
  dnf versionlock add kubectl
  dnf versionlock list

  echo "== 5 automatic security updates"
  dnf install -y -q dnf-automatic
  sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
         -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf
  grep -E '^(upgrade_type|apply_updates)' /etc/dnf/automatic.conf
  if booted_with_systemd; then
    systemctl enable --now dnf-automatic.timer
  else
    systemctl enable dnf-automatic.timer   # container: creates the symlink only
  fi
fi
cat "$here/answers.txt"
