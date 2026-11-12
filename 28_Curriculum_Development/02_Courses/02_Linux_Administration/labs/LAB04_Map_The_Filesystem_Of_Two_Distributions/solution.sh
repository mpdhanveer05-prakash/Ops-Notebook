#!/usr/bin/env bash
# C02-LAB04 reference solution: locate each item with the lesson's tools and write map-<hostname>.txt.
# Works on ubu1 and rocky1 (and on any Ubuntu 24.04 / Rocky 9 machine for CI).
set -euo pipefail
LAB="${C02_LAB04_DIR:-$HOME/c02-lab04}"
host=$(hostname -s)
map="$LAB/map-$host.txt"
[[ -e "$LAB/.c02-lab04" ]] || { echo "FAIL run setup.sh first" >&2; exit 1; }

entry() { # print PATH|TYPE|OWNER for a path, as ls -ld and stat would show it (links not followed)
  local t
  case "$(stat -c %F -- "$1")" in
    "regular file"|"regular empty file") t=regular ;;
    directory) t=directory ;; "symbolic link") t="link" ;;
    "block special file") t=block ;; "character special file") t=character ;;
    socket) t=socket ;; fifo) t=pipe ;; *) t=unknown ;;
  esac
  printf '%s|%s|%s' "$1" "$t" "$(stat -c %U -- "$1")"
}

# 2: the text system log differs by family (lesson section 4.8)
syslog=/var/log/syslog; [[ -e $syslog ]] || syslog=/var/log/messages
# 5: findmnt tells which device holds /
rootdev=$(findmnt -no SOURCE / 2>/dev/null || echo /dev/root)
# 12: any socket under /run
sock=$( (find /run -maxdepth 3 -type s 2>/dev/null || true) | head -n 1)

{
  echo "# C02-LAB04 map for $host (reference solution)"
  echo "sshd_config=$( [[ -e /etc/ssh/sshd_config ]] && entry /etc/ssh/sshd_config || echo /etc/ssh/sshd_config)"
  echo "system_log=$( [[ -e $syslog ]] && entry "$syslog" || echo "$syslog")"
  echo "kernel=$( [[ -e /boot/vmlinuz-$(uname -r) ]] && entry "/boot/vmlinuz-$(uname -r)" || echo "/boot/vmlinuz-$(uname -r)")"
  echo "self_status=/proc/self/status|regular|$(id -un)"
  echo "root_device=$( [[ $rootdev == /dev/* && -e $rootdev ]] && entry "$rootdev" || echo "$rootdev")"
  echo "docs_dir=$(entry /usr/share/doc)"
  echo "temp_dir=$(entry /tmp)"
  echo "os_release=$(entry /etc/os-release)"
  echo "bash_program=$(entry /usr/bin/bash)"
  echo "bin_dir=$(entry /bin)"
  echo "null_device=$(entry /dev/null)"
  echo "run_socket=$( [[ -n $sock ]] && entry "$sock" || echo /run/none)"
} > "$map"
cat "$map"
