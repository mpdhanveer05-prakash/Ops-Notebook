#!/usr/bin/env bash
# C12-LAB02 setup: builds the read-only lower layer (a BusyBox root filesystem) and empty upper/work/merged directories.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab02}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; else SUDO=""; fi

if [ "$(stat -fc %T /sys/fs/cgroup)" != "cgroup2fs" ]; then
  echo "This lab needs cgroup v2 (stat -fc %T /sys/fs/cgroup should print cgroup2fs)." >&2
  exit 1
fi
if ! grep -qw overlay /proc/filesystems; then $SUDO modprobe overlay || { echo "overlay filesystem not available" >&2; exit 1; }; fi
need=""
command -v busybox >/dev/null 2>&1 || need="$need busybox-static"
command -v ip >/dev/null 2>&1 || need="$need iproute2"
if [ -n "$need" ]; then
  $SUDO apt-get update
  # shellcheck disable=SC2086
  $SUDO apt-get install -y $need
fi

mkdir -p "$LAB_DIR"/{lower,upper,work,merged}
L="$LAB_DIR/lower"
mkdir -p "$L"/{bin,proc,sys,dev,etc,tmp}
cp -f "$(command -v busybox)" "$L/bin/busybox"
for a in sh ls ps hostname cat echo ping ip dd mount id wc rm; do ln -sf busybox "$L/bin/$a"; done
echo "lower layer" > "$L/etc/motd"
echo "this file will be deleted inside the container" > "$L/etc/deleteme"
[ -e "$L/dev/null" ] || $SUDO mknod -m 666 "$L/dev/null" c 1 3
[ -e "$L/dev/zero" ] || $SUDO mknod -m 666 "$L/dev/zero" c 1 5
cp -f "$HERE/files/inside.sh" "$L/inside.sh"
chmod 755 "$L/inside.sh"
cp -f "$HERE/files/run_container.sh" "$LAB_DIR/run_container.sh"
chmod 755 "$LAB_DIR/run_container.sh"
echo "Lower layer ready in $L. Now build the container (README steps), or run: bash solution.sh"
