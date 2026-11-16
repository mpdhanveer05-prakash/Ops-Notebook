#!/usr/bin/env bash
# C12-LAB17 reference solution: measure the baseline and three base-image strategies, write the report.
set -euo pipefail

WORK="${LAB_DIR:-$HOME/c12-lab17}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -d "$WORK" ] || { echo "solution: run setup.sh first" >&2; exit 2; }

cp "$HERE"/files/solution/Dockerfile.* "$WORK/dockerfiles/"
# start from an empty results table so that the solution is repeatable
echo "variant,base_image,size_bytes,layers,cve_critical,cve_high,pull_ms,start_ms,health" > "$WORK/results.csv"

bash "$WORK/measure.sh" baseline node:22
bash "$WORK/measure.sh" slim node:22-slim
bash "$WORK/measure.sh" alpine node:22-alpine
bash "$WORK/measure.sh" distroless gcr.io/distroless/nodejs22-debian12:nonroot

cat > "$WORK/REPORT.md" <<'MD'
# Image optimisation report (orders-api stand-in)

Method: every variant was built from the same source and measured by measure.sh on this machine; the numbers
are in results.csv. Size is the uncompressed local size from the image inspect output; pull time is the cold
pull of the base image and varies with the network.

Recommendation: use the slim variant for orders-api by default. It removes the build tooling and the full
Debian userland of the baseline, keeps glibc (so native Node modules behave as in development) and keeps a
shell for debugging. Alpine is smaller but uses musl; choose it only after testing every native dependency.
The distroless variant is the smallest and has the least attack surface, but has no shell, so debugging needs
an ephemeral debug container; adopt it for services that already have good logging and health checks.

Trade-offs not shown by size alone: debuggability, glibc versus musl compatibility, and the team's familiarity.
MD
echo "solution: applied"
