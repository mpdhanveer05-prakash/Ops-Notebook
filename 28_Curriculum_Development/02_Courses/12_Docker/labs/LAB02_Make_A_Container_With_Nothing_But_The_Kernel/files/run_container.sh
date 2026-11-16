#!/bin/sh
# Runs as root inside new pid, mount, uts and ipc namespaces (and inside the c12lab02 network namespace).
# Usage: run_container.sh <merged-dir>. Mounts /proc, sets the hostname and chroots into the overlay.
set -e
M="$1"
mount -t proc proc "$M/proc"
hostname brewbox
exec chroot "$M" /bin/sh /inside.sh
