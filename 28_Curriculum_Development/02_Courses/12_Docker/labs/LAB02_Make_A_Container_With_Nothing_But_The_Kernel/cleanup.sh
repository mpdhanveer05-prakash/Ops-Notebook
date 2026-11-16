#!/usr/bin/env bash
# C12-LAB02 cleanup: removes the cgroup, network namespace, bridge, overlay mount and working folder.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab02}"
if [ "$(id -u)" -ne 0 ]; then SUDO=sudo; else SUDO=""; fi
CG=/sys/fs/cgroup/c12lab02
if [ -d "$CG" ]; then
  $SUDO sh -c "echo 1 > $CG/cgroup.kill" 2>/dev/null || true
  sleep 1
  $SUDO rmdir "$CG" 2>/dev/null || true
fi
$SUDO ip netns del c12lab02 2>/dev/null || true
$SUDO ip link del br-c12l2 2>/dev/null || true
$SUDO ip link del vh-c12l2 2>/dev/null || true
if grep -q "$LAB_DIR/merged" /proc/mounts 2>/dev/null; then
  $SUDO umount "$LAB_DIR/merged" 2>/dev/null || $SUDO umount -l "$LAB_DIR/merged" 2>/dev/null || true
fi
case "$LAB_DIR" in
  *c12-lab02) $SUDO rm -rf "$LAB_DIR" ;;
  *) echo "refusing to delete $LAB_DIR (name must end in c12-lab02)" ;;
esac
echo "cleaned"
