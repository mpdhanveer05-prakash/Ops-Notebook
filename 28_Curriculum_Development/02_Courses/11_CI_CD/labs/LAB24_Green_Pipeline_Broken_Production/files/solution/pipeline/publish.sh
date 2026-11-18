#!/usr/bin/env bash
# publish.sh TAG: push orders-api:TAG to the registry. Tags are immutable: an existing tag is never overwritten,
# and no floating tag is moved.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: publish.sh TAG}"
if [ -n "$(registry_digest "$TAG")" ]; then
  echo "REFUSING: tag $TAG already exists in the registry ($(registry_digest "$TAG")); publish a new version instead"
  exit 1
fi
docker tag "orders-api:$TAG" "$REG/orders-api:$TAG"
docker push -q "$REG/orders-api:$TAG" >/dev/null
echo "published $TAG as $(registry_digest "$TAG")"
