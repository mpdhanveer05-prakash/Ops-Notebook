#!/usr/bin/env bash
# C12-LAB20 setup (run as root on a DISPOSABLE Ubuntu 24.04 VM with Docker Engine installed).
# Creates a 1 GiB loop-mounted filesystem, starts a second, isolated dockerd on it, and fills it with logs,
# dangling images and build cache until it is more than 80 percent used. Your real Docker is never touched.
# Not run on a real VM yet.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/files/common.sh"

[ "$(id -u)" -eq 0 ] || { echo "setup: run as root (sudo bash setup.sh)" >&2; exit 2; }
for tool in dockerd docker mkfs.ext4 mount df; do
  command -v "$tool" >/dev/null || { echo "setup: '$tool' is required" >&2; exit 2; }
done

bash "$HERE/cleanup.sh" >/dev/null 2>&1 || true

mkdir -p "$BASE" "$MNT" "$(dirname "$CFG")" "$RUNDIR"
truncate -s 1G "$IMG"
mkfs.ext4 -q -F -m 0 "$IMG"            # -m 0: no reserved blocks, so df shows the real picture
mount -o loop "$IMG" "$MNT"
mkdir -p "$MNT/docker"

cat > "$CFG" <<'JSON'
{
  "data-root": "/mnt/c12lab20/docker",
  "exec-root": "/run/c12lab20",
  "pidfile": "/run/c12lab20/docker.pid",
  "hosts": ["unix:///run/c12lab20/docker.sock"],
  "bridge": "none",
  "iptables": false
}
JSON

install -m 755 "$HERE/files/dockerd.sh" "$BASE/dockerd.sh"
bash "$BASE/dockerd.sh" start
export DOCKER_HOST="$SOCK"

docker pull -q "$BUSYBOX" >/dev/null

# the data that must survive the recovery
docker volume create pgdata >/dev/null
docker run --rm --network none -v pgdata:/data "$BUSYBOX" sh -c 'echo "order 1042 CONFIRMED" > /data/brewbase.db-marker'

# dangling images and build cache: rebuild the same tag three times with a different build argument
for i in 1 2 3; do
  docker build -q -t c12lab20/api:latest --build-arg BUILD="$i" - >/dev/null <<DOCKERFILE
FROM $BUSYBOX
ARG BUILD
RUN head -c 60000000 /dev/urandom > /blob && echo "\$BUILD" > /build
DOCKERFILE
done

# the chatty worker, with the default json-file driver and no limits
worker_run
for _ in $(seq 1 600); do
  [ "$(used_pct)" -ge 80 ] && break
  sleep 0.5
done
docker exec worker touch /tmp/slow >/dev/null 2>&1 || true   # from now on it logs slowly

echo "setup: done. Lab filesystem $MNT is $(used_pct) percent used."
echo "setup: use the lab daemon with:  export DOCKER_HOST=$SOCK"
echo "setup: symptom to reproduce:  docker run --rm --network none $BUSYBOX true"
