#!/usr/bin/env bash
# publish.sh TAG: push the local image orders-api:TAG to the registry.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TAG="${1:?usage: publish.sh TAG}"
docker tag "orders-api:$TAG" "$REG/orders-api:$TAG"
docker tag "orders-api:$TAG" "$REG/orders-api:stable"       # the floating tag that rollback uses
docker push -q "$REG/orders-api:$TAG" >/dev/null
docker push -q "$REG/orders-api:stable" >/dev/null
echo "published $TAG (and moved the stable tag)"
