#!/usr/bin/env bash
# C02-LAB07 reference solution: build /srv/brewbase-shared to the policy. Run setup.sh first. Safe to run again.
set -euo pipefail
[[ $EUID -eq 0 ]] || exec sudo bash "$0" "$@"

shared=/srv/brewbase-shared
install -d -o root -g ops -m 3770 "$shared"        # setgid + sticky + rwxrwx---
setfacl -m u:meera:rx "$shared"                    # auditor: list and enter
setfacl -d -m u::rwx,g::rwx,u:meera:rx,o::--- "$shared"   # new entries: ops rw, meera r, others nothing
touch /var/lib/c02-lab07/built-by-lab

ls -ld "$shared"
getfacl -p "$shared"
