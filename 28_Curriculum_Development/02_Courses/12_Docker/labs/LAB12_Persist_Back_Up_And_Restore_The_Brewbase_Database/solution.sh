#!/usr/bin/env bash
# C12-LAB12 reference solution: persist, replace, back up, delete, restore, verify; then fix the bind-mount permissions.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab12}"
OLD_TAG="${OLD_TAG:-17.2}"
NEW_TAG="${NEW_TAG:-17}"
[ -f "$LAB_DIR/seed.sql" ] || { echo "run setup.sh first"; exit 1; }

start_db() {  # $1 = image tag
  docker run -d --name c12l12-db -e POSTGRES_USER=brewbase -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=brewbase \
    -v c12l12-pgdata:/var/lib/postgresql/data \
    -v "$LAB_DIR/seed.sql:/docker-entrypoint-initdb.d/10-seed.sql:ro" \
    "postgres:$1" >/dev/null
}
count_rows() {
  for _ in $(seq 1 60); do
    if out="$(docker exec c12l12-db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders' 2>/dev/null)" && [ -n "$out" ]; then
      printf '%s' "$out"; return 0
    fi
    sleep 1
  done
  return 1
}

docker volume create c12l12-pgdata >/dev/null
start_db "$OLD_TAG"
BEFORE="$(count_rows)"; echo "rows with postgres:$OLD_TAG = $BEFORE"

docker rm -f c12l12-db >/dev/null                      # delete the container, keep the volume
start_db "$NEW_TAG"
AFTER="$(count_rows)"; echo "rows with postgres:$NEW_TAG after replacement = $AFTER"
[ "$BEFORE" = "$AFTER" ]

docker stop c12l12-db >/dev/null                        # a file-level backup needs a stopped database
docker run --rm -v c12l12-pgdata:/data:ro -v "$LAB_DIR/backup:/backup" alpine tar czf /backup/pgdata.tgz -C /data .
docker rm -f c12l12-db >/dev/null
docker volume rm c12l12-pgdata >/dev/null              # the disaster
docker volume create c12l12-pgdata >/dev/null
docker run --rm -v c12l12-pgdata:/data -v "$LAB_DIR/backup:/backup:ro" alpine tar xzf /backup/pgdata.tgz -C /data
start_db "$NEW_TAG"
RESTORED="$(count_rows)"; echo "rows after restore = $RESTORED"
[ "$BEFORE" = "$RESTORED" ]

# Part B: make the config readable for uid 10001 (the read-only mount stays read-only)
chmod 755 "$LAB_DIR/config"
chmod 644 "$LAB_DIR/config/app.conf"
docker run --rm --user 10001:10001 -v "$LAB_DIR/config:/config:ro" alpine cat /config/app.conf
