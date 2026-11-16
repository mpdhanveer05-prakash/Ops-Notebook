#!/usr/bin/env bash
# C12-LAB06 reference solution: applies the five fixes and (with docker) restarts the project.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab06}"
[ -f "$LAB_DIR/compose.yaml" ] || { echo "run setup.sh first"; exit 1; }
cd "$LAB_DIR"
# 1 missing-bin: CMD must name the path the file was copied to
sed -i 's#^CMD \["/usr/local/bin/ping.sh"\]#CMD ["/app/ping.sh"]#' svc/missing-bin/Dockerfile
# 2 crlf: strip carriage returns (dos2unix or sed)
sed -i 's/\r$//' svc/crlf/entrypoint.sh
# 3 oom: the service needs about 80 MiB; give it headroom
sed -i 's/mem_limit: 32m/mem_limit: 256m/' compose.yaml
# 4 wrong-arch: build the service from its script instead of the foreign binary
sed -i 's#^COPY server /usr/local/bin/server#COPY server.sh /usr/local/bin/server#' svc/wrong-arch/Dockerfile
rm -f svc/wrong-arch/server
# 5 conf-mount: the bind source must be a file, not a directory
[ -d conf/app.conf ] && rmdir conf/app.conf
printf 'mode=production\n' > conf/app.conf
echo "Fixes applied in $LAB_DIR"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  docker compose -f compose.yaml up -d --build
  for _ in $(seq 1 30); do
    n=$(docker compose -f compose.yaml ps --format '{{.Health}}' 2>/dev/null | grep -c '^healthy$' || true)
    [ "$n" = "5" ] && break
    sleep 2
  done
fi
