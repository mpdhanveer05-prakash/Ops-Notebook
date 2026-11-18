#!/usr/bin/env bash
# Runs ON the target VM (by the environment's agent): deploy.sh <release-tarball> <version> <port>
# Unpacks the release next to the previous ones, switches the 'current' symlink, restarts the service, checks /version.
# Re-running it with an older release's tarball is the rollback: same script, same steps.
set -euo pipefail
TARBALL="$1"; VERSION="$2"; PORT="${3:-8082}"
ROOT=/opt/inventory-api
REL="$ROOT/releases/$VERSION"
mkdir -p "$REL"
tar -xzf "$TARBALL" -C "$REL"
chmod +x "$REL/InventoryApi"
echo "APP_VERSION=$VERSION" > "$REL/version.env"
PREVIOUS=$(readlink -f "$ROOT/current" 2>/dev/null || true)
ln -sfn "$REL" "$ROOT/current"
sudo /usr/bin/systemctl restart inventory-api
for _ in $(seq 1 20); do
  body=$(curl -fsS "http://127.0.0.1:$PORT/version" 2>/dev/null || true)
  if echo "$body" | grep -q "\"version\":\"$VERSION\""; then echo "deployed $VERSION (previous: ${PREVIOUS:-none})"; exit 0; fi
  sleep 1
done
echo "deployment of $VERSION failed: /version did not report it; reverting to ${PREVIOUS:-nothing}" >&2
if [ -n "$PREVIOUS" ]; then ln -sfn "$PREVIOUS" "$ROOT/current"; sudo /usr/bin/systemctl restart inventory-api; fi
exit 1
