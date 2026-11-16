#!/usr/bin/env bash
# C12-LAB20 reference solution (run as root): safe recovery, rotation, live-restore, recreated worker, prevention note.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/files/common.sh"
[ "$(id -u)" -eq 0 ] || { echo "solution: run as root" >&2; exit 2; }
[ -x "$BASE/dockerd.sh" ] || { echo "solution: run setup.sh first" >&2; exit 2; }
export DOCKER_HOST="$SOCK"

# 1. free the safe things, never the volume
docker image prune -f >/dev/null
docker builder prune -af >/dev/null
LOG="$(docker inspect --format '{{.LogPath}}' worker 2>/dev/null || true)"
[ -n "$LOG" ] && [ -f "$LOG" ] && truncate -s 0 "$LOG"

# 2. rotation and live-restore for every new container
cat > "$CFG" <<'JSON'
{
  "data-root": "/mnt/c12lab20/docker",
  "exec-root": "/run/c12lab20",
  "pidfile": "/run/c12lab20/docker.pid",
  "hosts": ["unix:///run/c12lab20/docker.sock"],
  "bridge": "none",
  "iptables": false,
  "log-driver": "json-file",
  "log-opts": { "max-size": "10m", "max-file": "3" },
  "live-restore": true,
  "builder": { "gc": { "enabled": true, "defaultKeepStorage": "200MB" } }
}
JSON
dockerd --validate --config-file="$CFG"
bash "$BASE/dockerd.sh" restart

# 3. the daemon default applies to new containers only: recreate the worker
docker rm -f worker >/dev/null 2>&1 || true
worker_run

# 4. prevention note
cat > "$BASE/PREVENTION.md" <<'MD'
# Prevention: container host out of disk

What filled the disk: (1) the log of the chatty worker, found with du on the containers directory and docker inspect LogPath, freed with truncate and now bounded by max-size and max-file; (2) dangling images left by repeated builds of one tag, found with docker system df -v, freed with docker image prune; (3) build cache, found in the Build Cache row of docker system df, freed with docker builder prune and now bounded by builder gc. The pgdata volume was never touched; I listed volumes before pruning and did not use the volumes option.

Measures: log rotation as the daemon default (10 MB, 3 files) and recreate containers after changing it; live-restore on so daemon restarts do not stop workloads; build cache limit; a weekly prune of images older than 30 days with filters; an alert at 80 percent disk use of the data root, and a rule that volumes are only pruned after a human has listed them and a backup exists; the application log level for production is not debug.

Is this host a candidate for an orchestrator? Not yet: one host with tested backups and a spare meets the availability and rollout needs we have, and the workload fits with headroom. We would revisit if an availability objective required surviving a host loss, or if capacity outgrew one host.
MD

echo "solution: applied. Lab filesystem is now $(used_pct) percent used."
