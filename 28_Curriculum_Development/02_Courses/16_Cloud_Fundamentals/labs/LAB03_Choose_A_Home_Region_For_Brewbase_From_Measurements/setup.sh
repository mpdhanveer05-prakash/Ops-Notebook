#!/usr/bin/env bash
# C16-LAB03 setup: create the working folder with the endpoint list and templates. No network needed.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c16-lab03}"
mkdir -p "$LAB_DIR"
cp "$HERE/files/endpoints.csv" "$LAB_DIR/"

if [ ! -f "$LAB_DIR/region_notes.csv" ]; then
  {
    echo "provider,region,residency_in_india,postgres_available,containers_available,object_storage_available,price_note,checked_date,source_url"
    tail -n +2 "$HERE/files/endpoints.csv" | tr -d '\r' | while IFS=, read -r p r loc india url; do
      echo "$p,$r,$india,TODO,TODO,TODO,TODO,TODO,TODO"
    done
  } > "$LAB_DIR/region_notes.csv"
fi

if [ ! -f "$LAB_DIR/decision.md" ]; then
  cat > "$LAB_DIR/decision.md" <<'EOF'
# Region decision record: Brewbase

Date: TODO
Measured from: TODO (city)

Primary region: TODO
Backup region: TODO

## Evidence
(Summarise measurements.csv and region_notes.csv: median ms, residency, services, price notes with the date and page.)

## Reasoning
(Gates first: residency and services. Then latency and price.)

## Deployment model
(Why public cloud, and why not multi-cloud for now.)

## Risks and revisit triggers
EOF
fi
echo "Lab folder ready: $LAB_DIR"
echo "Next: bash measure.sh (needs internet), then fill region_notes.csv and decision.md, then bash check.sh"
