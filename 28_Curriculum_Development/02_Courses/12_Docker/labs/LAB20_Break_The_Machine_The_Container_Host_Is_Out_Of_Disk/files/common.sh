# Shared settings for the C12-LAB20 scripts (sourced, not executed).
BASE=/var/lib/c12lab20
IMG="$BASE/disk.img"
MNT=/mnt/c12lab20
CFG=/etc/c12lab20/daemon.json
RUNDIR=/run/c12lab20
SOCK="unix://$RUNDIR/docker.sock"
BUSYBOX=docker.io/library/busybox:1.36

# the chatty worker: one 200-character line per event, as fast as it can, until /tmp/slow exists
worker_run() {
  docker run -d --name worker --network none "$BUSYBOX" sh -c \
    'pad=$(head -c 200 /dev/zero | tr "\000" x); while true; do echo "$(date +%T) order-event $pad"; if [ -f /tmp/slow ]; then sleep 1; fi; done' >/dev/null
}

used_pct() { df --output=pcent "$MNT" | tail -n 1 | tr -dc '0-9'; }
