#!/usr/bin/env bash
# C16-LAB14 setup: copies the lab files to $LAB_DIR. If Docker Compose is available it also starts the primary and the replica;
# otherwise it tells you to use the offline simulation path (files/replsim.py). Creates nothing outside $LAB_DIR and Docker.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab14}"
mkdir -p "$LAB_DIR"
rm -rf "$LAB_DIR/files"
cp -r "$HERE/files" "$LAB_DIR/files"
rm -f "$LAB_DIR"/results-*.txt "$LAB_DIR/comparison.md"
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  (cd "$LAB_DIR/files" && docker compose up -d)
  echo "Waiting for the replica to stream from the primary ..."
  for _ in $(seq 1 40); do
    if (cd "$LAB_DIR/files" && docker compose exec -T primary psql -U postgres -d brewbase -Atc "SELECT count(*) FROM pg_stat_replication WHERE state='streaming'" 2>/dev/null | grep -q '^1$'); then
      echo "Replica is streaming. Work in $LAB_DIR/files (docker compose commands run there)."; exit 0
    fi
    sleep 2
  done
  echo "The replica did not reach the streaming state: see 'docker compose logs' in $LAB_DIR/files"; exit 1
else
  echo "Docker Compose not found. Use the simulation path: python3 $LAB_DIR/files/replsim.py --mode async --out $LAB_DIR/results-async.txt"
fi
