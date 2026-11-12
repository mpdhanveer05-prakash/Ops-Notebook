#!/usr/bin/env bash
# C02-LAB07 setup: create the test accounts and group (only those missing) and make sure the ACL tools exist.
# Ubuntu 24.04 or Rocky Linux 9. Needs root: re-runs itself with sudo. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

state=/var/lib/c02-lab07
shared=/srv/brewbase-shared
mkdir -p "$state"
touch "$state/created"
record() { grep -qx "$1" "$state/created" || echo "$1" >> "$state/created"; }

if ! command -v setfacl >/dev/null || ! command -v runuser >/dev/null; then
  if command -v apt-get >/dev/null; then
    DEBIAN_FRONTEND=noninteractive apt-get install -y -q acl util-linux
  else
    dnf install -y -q acl util-linux
  fi
fi

if ! getent group ops >/dev/null; then groupadd ops; record group:ops; fi
for u in asha ravi meera tom; do
  if ! id "$u" >/dev/null 2>&1; then
    useradd -m -s /bin/bash "$u"        # no password: the account cannot log in with one; tests use runuser
    record "user:$u"
  fi
done
usermod -aG ops asha
usermod -aG ops ravi
for u in meera tom; do
  if id -nG "$u" | tr ' ' '\n' | grep -qx ops; then
    echo "setup: $u is in group ops, which the policy forbids; removing that membership" >&2
    gpasswd -d "$u" ops >/dev/null
  fi
done

if [[ -e $shared && ! -e $state/built-by-lab ]]; then
  backup="$shared.bak-$(date +%Y%m%d%H%M%S)"
  echo "setup: $shared already exists; moving it to $backup"
  mv "$shared" "$backup"
fi
rm -f "$state/built-by-lab"

echo "setup: ready. Accounts: asha and ravi (ops), meera (auditor), tom (outsider)."
id asha; id ravi; id meera; id tom
echo "Now build $shared as described in README.md, then run: sudo bash check.sh"
