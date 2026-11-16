#!/usr/bin/env bash
# C12-LAB20 cleanup (run as root): stops the lab daemon and removes the loop disk and every lab file.
set -uo pipefail

BASE=/var/lib/c12lab20
IMG="$BASE/disk.img"
MNT=/mnt/c12lab20
RUNDIR=/run/c12lab20
PIDFILE="$RUNDIR/docker.pid"

[ "$(id -u)" -eq 0 ] || { echo "cleanup: run as root" >&2; exit 2; }

# stop the lab daemon (and its containers if live-restore left them running)
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  DOCKER_HOST="unix://$RUNDIR/docker.sock" docker rm -f $(DOCKER_HOST="unix://$RUNDIR/docker.sock" docker ps -aq 2>/dev/null) >/dev/null 2>&1 || true
  kill "$(cat "$PIDFILE")" 2>/dev/null || true
  for _ in $(seq 1 60); do kill -0 "$(cat "$PIDFILE")" 2>/dev/null || break; sleep 1; done
fi
# the managed containerd of the lab daemon exits with it; make sure nothing keeps the mount busy
pkill -f '/run/c12lab20' 2>/dev/null || true
sleep 1

mountpoint -q "$MNT" && umount "$MNT" 2>/dev/null || umount -l "$MNT" 2>/dev/null || true
rm -rf "$MNT" "$RUNDIR" /etc/c12lab20 "$BASE"
echo "cleanup: done"
