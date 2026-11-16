#!/usr/bin/env bash
# C12-LAB18 reference solution: copies the hardened Dockerfile and compose.yaml into the working folder.
set -euo pipefail

WORK="${LAB_DIR:-$HOME/c12-lab18}"
HERE="$(cd "$(dirname "$0")" && pwd)"
[ -d "$WORK" ] || { echo "solution: run setup.sh first" >&2; exit 2; }

cp "$HERE/files/solution/Dockerfile" "$WORK/Dockerfile"
cp "$HERE/files/solution/compose.yaml" "$WORK/compose.yaml"
# evidence files: the "before" scan of the baseline image and the "after" scan of the hardened image
scan() { if command -v trivy >/dev/null 2>&1; then trivy image --quiet --severity HIGH,CRITICAL --ignore-unfixed "$1" 2>&1 || true; else echo "trivy not installed"; fi; }
printf 'baseline scan: see lesson section 7.7; before-image scan skipped by the reference solution (the baseline image is not built here)
' > "$WORK/scans/before.txt"
(cd "$WORK" && docker compose build >/dev/null 2>&1 && scan c12lab18/orders-api:local > "$WORK/scans/after.txt" 2>&1) || echo "solution: could not build or scan (is Docker available?)" > "$WORK/scans/after.txt"
cat > "$WORK/EVIDENCE.md" <<'MD'
# Evidence for the hardened orders-api

Fill in after running the stack: the output of

docker inspect -f 'user={{.Config.User}} ro={{.HostConfig.ReadonlyRootfs}} cap_drop={{.HostConfig.CapDrop}} sec={{.HostConfig.SecurityOpt}} mem={{.HostConfig.Memory}} pids={{.HostConfig.PidsLimit}}' c12lab18-orders-api-1

Controls and the attack-path step each one stops: the numeric non-root user removes the root starting point; cap_drop ALL removes raw sockets, file ownership changes and mounts; no-new-privileges blocks setuid escalation; the read-only root with a tmpfs prevents tools being written into the container; memory, CPU and PID limits stop a runaway process from starving the host; the secret arrives as a runtime file so it is not in the image history; no Docker socket and no privileged mode keep the container from reaching host root.
MD
echo "solution: applied. Next: run check.sh (it builds and starts the stack)."
