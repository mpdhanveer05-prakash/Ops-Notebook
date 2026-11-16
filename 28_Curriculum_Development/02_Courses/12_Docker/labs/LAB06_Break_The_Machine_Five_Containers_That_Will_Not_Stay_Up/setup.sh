#!/usr/bin/env bash
# C12-LAB06 setup: write a Compose project with five services that each contain one seeded fault,
# and start it when docker is available. Do not read the files until you have diagnosed from symptoms.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab06}"
case "$LAB_DIR" in */c12-lab06|*/c12-lab06/) ;; *) echo "LAB_DIR must end in c12-lab06"; exit 1 ;; esac

have_docker() { command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; }

if have_docker && [ -f "$LAB_DIR/compose.yaml" ]; then
  docker compose -f "$LAB_DIR/compose.yaml" down --remove-orphans >/dev/null 2>&1 || true
fi
rm -rf "$LAB_DIR"
mkdir -p "$LAB_DIR"/svc/{missing-bin,crlf,oom,wrong-arch,conf-mount} "$LAB_DIR/conf"
cd "$LAB_DIR"

cat > compose.yaml <<'YML'
name: c12-lab06
services:
  missing-bin:
    build: ./svc/missing-bin
    healthcheck: &hc
      test: ["CMD", "test", "-f", "/tmp/ready"]
      interval: 2s
      timeout: 2s
      retries: 3
      start_period: 2s
  crlf:
    build: ./svc/crlf
    healthcheck: *hc
  oom:
    build: ./svc/oom
    mem_limit: 32m
    healthcheck: *hc
  wrong-arch:
    build: ./svc/wrong-arch
    healthcheck: *hc
  conf-mount:
    build: ./svc/conf-mount
    volumes:
      - ./conf/app.conf:/etc/app/app.conf:ro
    healthcheck: *hc
YML

# 1. missing-bin: CMD points at a path that does not exist in the image
cat > svc/missing-bin/ping.sh <<'SH'
#!/bin/sh
touch /tmp/ready
while true; do sleep 1; done
SH
cat > svc/missing-bin/Dockerfile <<'DKR'
FROM alpine:3.20
COPY ping.sh /app/ping.sh
RUN chmod +x /app/ping.sh
CMD ["/usr/local/bin/ping.sh"]
DKR

# 2. crlf: the entrypoint script has Windows line endings
printf '#!/bin/sh\r\ntouch /tmp/ready\r\nwhile true; do sleep 1; done\r\n' > svc/crlf/entrypoint.sh
cat > svc/crlf/Dockerfile <<'DKR'
FROM alpine:3.20
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
DKR

# 3. oom: the service needs about 80 MiB, the container is limited to 32 MiB (see compose.yaml)
cat > svc/oom/app.py <<'PY'
import time
data = b"x" * (80 * 1024 * 1024)   # really touches 80 MiB
open("/tmp/ready", "w").close()
while True:
    time.sleep(1)
PY
cat > svc/oom/Dockerfile <<'DKR'
FROM python:3.12-alpine
COPY app.py /app.py
CMD ["python", "/app.py"]
DKR

# 4. wrong-arch: the "binary" is an ELF header for the architecture this host is NOT
if [ "$(uname -m)" = "x86_64" ]; then machine='\267'; else machine='\076'; fi   # aarch64 (183) or x86-64 (62)
# shellcheck disable=SC2059
printf "\\177ELF\\002\\001\\001\\000\\000\\000\\000\\000\\000\\000\\000\\000\\002\\000${machine}\\000\\001\\000\\000\\000" > svc/wrong-arch/server
head -c 40 /dev/zero >> svc/wrong-arch/server
cat > svc/wrong-arch/server.sh <<'SH'
#!/bin/sh
touch /tmp/ready
while true; do sleep 1; done
SH
chmod +x svc/wrong-arch/server svc/wrong-arch/server.sh
cat > svc/wrong-arch/Dockerfile <<'DKR'
FROM alpine:3.20
COPY server /usr/local/bin/server
ENTRYPOINT ["/usr/local/bin/server"]
DKR

# 5. conf-mount: ./conf/app.conf does not exist as a file. Docker creates a missing bind-mount source
#    as a directory; we create it here so the start state is the same on every machine.
mkdir -p conf/app.conf
cat > svc/conf-mount/Dockerfile <<'DKR'
FROM alpine:3.20
CMD ["sh", "-c", "grep -q '^mode=' /etc/app/app.conf || { echo 'config missing or invalid' >&2; exit 1; }; touch /tmp/ready; while true; do sleep 1; done"]
DKR

echo "Lab folder ready: $LAB_DIR"
if have_docker; then
  echo "Starting the five services (some will fail on purpose)..."
  docker compose -f compose.yaml up -d --build || true
  echo "Now diagnose with: docker compose -f $LAB_DIR/compose.yaml ps -a"
else
  echo "docker NOT found: files written, nothing started. check.sh will run the static checks only."
fi
