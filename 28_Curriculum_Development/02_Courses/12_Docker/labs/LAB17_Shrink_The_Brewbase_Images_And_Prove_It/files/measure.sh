#!/usr/bin/env bash
# Usage: measure.sh VARIANT BASE_IMAGE
# Builds dockerfiles/Dockerfile.VARIANT, then appends one measured row to results.csv:
# size, layer count, Trivy CVE counts (n/a if trivy is not installed), cold pull time of the base image,
# time from `run` until /healthz answers, and whether the health check passed.
set -euo pipefail

ENGINE="${ENGINE:-docker}"
WORK="$(cd "$(dirname "$0")" && pwd)"
name="${1:?variant name}"
base="${2:?base image}"
tag="c12lab17/orders-api:$name"
port="${PORT:-18081}"
cname="c12lab17-$name"

build() { "$ENGINE" build -q -f "$WORK/dockerfiles/Dockerfile.$name" -t "$tag" "$WORK/app" >/dev/null; }
now_ms() { echo $(( $(date +%s%N) / 1000000 )); }

build
size="$("$ENGINE" image inspect -f '{{.Size}}' "$tag")"
layers="$("$ENGINE" image inspect -f '{{len .RootFS.Layers}}' "$tag")"

# start time and health: from `run` until /healthz answers 200
"$ENGINE" rm -f "$cname" >/dev/null 2>&1 || true
t0="$(now_ms)"
"$ENGINE" run -d --name "$cname" -p "127.0.0.1:$port:3000" "$tag" >/dev/null
health=fail
start_ms=-1
for _ in $(seq 1 300); do
  if curl -fsS "http://127.0.0.1:$port/healthz" >/dev/null 2>&1; then
    start_ms=$(( $(now_ms) - t0 )); health=ok; break
  fi
  sleep 0.1
done
"$ENGINE" rm -f "$cname" >/dev/null

# vulnerability counts (Trivy is optional)
crit=n/a; high=n/a
if command -v trivy >/dev/null 2>&1; then
  counts="$(trivy image --quiet --format json "$tag" | python3 -c "
import json, sys
doc = json.load(sys.stdin)
c = h = 0
for r in doc.get('Results') or []:
    for v in r.get('Vulnerabilities') or []:
        c += v['Severity'] == 'CRITICAL'
        h += v['Severity'] == 'HIGH'
print(c, h)")"
  crit="${counts% *}"; high="${counts#* }"
fi

# cold pull of the base image: remove the built image and the base so that no layer is cached
"$ENGINE" image rm -f "$tag" "$base" >/dev/null 2>&1 || true
t0="$(now_ms)"
"$ENGINE" pull -q "$base" >/dev/null
pull_ms=$(( $(now_ms) - t0 ))
build   # restore the image for later checks (the base was just pulled, so this is quick)

echo "$name,$base,$size,$layers,$crit,$high,$pull_ms,$start_ms,$health" >> "$WORK/results.csv"
echo "measured $name: size=$size bytes layers=$layers cve(critical/high)=$crit/$high pull=${pull_ms}ms start=${start_ms}ms health=$health"
