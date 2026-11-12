#!/usr/bin/env bash
# C02-LAB24 cleanup: remove the lab24* test accounts and groups the checker created, and ~/lab24.
# Accounts you created from your own users.csv (ravi, meera, jonas) are NOT touched: remove them yourself if
# they were only for practice (sudo userdel -r ravi ...). Verify with: bash check.sh --cleaned
set -euo pipefail
as_root() { if ((EUID == 0)); then "$@"; else sudo "$@"; fi; }
for u in $(getent passwd | cut -d: -f1 | grep '^lab24' || true); do as_root userdel -r "$u" >/dev/null 2>&1 || true; done
for g in lab24ops lab24dev; do
  if getent group "$g" >/dev/null; then as_root groupdel "$g"; fi
done
rm -rf "$HOME/lab24"
echo "C02-LAB24 test accounts and ~/lab24 removed. Check: bash check.sh --cleaned"
