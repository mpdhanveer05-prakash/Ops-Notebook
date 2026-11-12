#!/usr/bin/env bash
# C02-LAB09 setup: record what is already installed (so cleanup removes only what the lab adds), install the
# small prerequisites, and create answers.txt. Ubuntu 24.04 or Rocky Linux 9. Needs root and internet access.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/files/lab09-common.sh"
os=$(distro)
mkdir -p "$STATE"

# Record the starting state once (a second setup run must not overwrite it).
if [[ ! -f $STATE/before ]]; then
  : > "$STATE/before"
  for p in nginx nginx-common kubectl unattended-upgrades dnf-automatic python3-dnf-plugin-versionlock \
           openssh-server curl gnupg dnf-plugins-core; do
    installed "$p" && echo "$p" >> "$STATE/before"
  done
  [[ -f /etc/apt/apt.conf.d/20auto-upgrades ]] && cp -p /etc/apt/apt.conf.d/20auto-upgrades "$STATE/20auto-upgrades.orig"
  [[ -f /etc/dnf/automatic.conf ]] && cp -p /etc/dnf/automatic.conf "$STATE/automatic.conf.orig"
  if [[ $os == rhel ]] && command -v systemctl >/dev/null; then
    systemctl is-enabled dnf-automatic.timer >/dev/null 2>&1 && echo timer-enabled >> "$STATE/before"
  fi
fi

echo "== prerequisites (curl, gpg, openssh-server)"
if [[ $os == debian ]]; then
  apt-get update -q
  apt-get install -y -q curl gnupg openssh-server
else
  dnf install -y -q curl openssh-server dnf-plugins-core
fi

if [[ ! -f $here/answers.txt ]]; then
  printf '# C02-LAB09 answers. Replace the empty value after the = sign.\nsshd_package=\n' > "$here/answers.txt"
  [[ -n ${SUDO_USER:-} ]] && chown "$SUDO_USER" "$here/answers.txt"
fi

cat <<EOF

C02-LAB09 is ready on $( . /etc/os-release; echo "$PRETTY_NAME" ).
Tasks (README.md has the details):
  1. Install nginx from the distribution repository.
  2. Add the Kubernetes $K8S_MINOR repository from pkgs.k8s.io with its signing key in the current format;
     install kubectl (on rocky1: version $K8S_TESTED, the version the team tested).
  3. Write the package that owns /usr/sbin/sshd into answers.txt (sshd_package=...).
  4. Pin kubectl (Ubuntu: hold; Rocky: versionlock after step 6).
  5. Enable automatic security updates.
  6. rocky1 only: upgrade kubectl, then undo it with dnf history.
Then run: sudo bash check.sh
EOF
