#!/usr/bin/env bash
# C12-LAB09 reference solution. Always writes docker-bake.hcl and the fixed lint Dockerfile.
# With docker it also starts a local registry, enables QEMU for arm64, builds both services for two
# architectures, times the emulated and cross-compiled .NET builds and writes results.csv.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab09}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -d "$LAB_DIR/orders-api" ] || { echo "run setup.sh first"; exit 1; }
cp "$HERE/files/docker-bake.hcl.solution" "$LAB_DIR/docker-bake.hcl"
cp "$HERE/files/lint-fixed.Dockerfile" "$LAB_DIR/lint/Dockerfile"
echo "Wrote docker-bake.hcl and lint/Dockerfile"
if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  cd "$LAB_DIR"
  docker rm -f c12-lab09-registry >/dev/null 2>&1 || true
  docker run -d --name c12-lab09-registry -p 127.0.0.1:5001:5000 registry:2 >/dev/null
  # QEMU emulators for the architectures the host does not run natively (needs --privileged)
  docker run --privileged --rm tonistiigi/binfmt --install arm64,amd64 >/dev/null 2>&1 || true
  docker buildx rm c12-lab09-builder >/dev/null 2>&1 || true
  # host network so the builder can push to localhost:5001
  docker buildx create --name c12-lab09-builder --driver docker-container --driver-opt network=host --use >/dev/null
  docker buildx inspect --bootstrap >/dev/null
  now() { date +%s.%N; }
  t0=$(now)
  docker buildx build --builder c12-lab09-builder --platform linux/arm64 --no-cache -f inventory-api/Dockerfile.emulated inventory-api >/dev/null
  t1=$(now)
  docker buildx build --builder c12-lab09-builder --platform linux/arm64 --no-cache -f inventory-api/Dockerfile inventory-api >/dev/null
  t2=$(now)
  em=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.1f", b-a}')
  cr=$(awk -v a="$t1" -v b="$t2" 'BEGIN{printf "%.1f", b-a}')
  printf 'key,value\nemulated_arm64_seconds,%s\ncross_arm64_seconds,%s\n' "$em" "$cr" > results.csv
  docker buildx bake --builder c12-lab09-builder --push
  echo "Measured on this machine; results.csv written"
else
  printf '# ILLUSTRATIVE VALUES, NOT MEASURED (no docker was available when solution.sh ran)\nkey,value\nemulated_arm64_seconds,100\ncross_arm64_seconds,50\n' > "$LAB_DIR/results.csv"
  echo "docker not available: wrote illustrative placeholder numbers to results.csv (not measurements)"
fi
