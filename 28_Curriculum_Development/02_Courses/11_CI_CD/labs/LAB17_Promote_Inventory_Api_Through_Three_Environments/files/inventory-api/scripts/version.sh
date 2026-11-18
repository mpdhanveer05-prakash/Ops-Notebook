#!/usr/bin/env bash
# Print a version derived from Git tags. On a commit tagged vX.Y.Z: X.Y.Z. Otherwise: X.Y.Z-<commits since tag>.<short sha>.
# (No '+' in the result: it is used as a container image tag, which cannot contain it.) Needs full history: fetchDepth 0 in the pipeline.
set -euo pipefail
tag=$(git describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null || true)
sha=$(git rev-parse --short HEAD)
if [ -z "$tag" ]; then
  echo "0.0.0-$(git rev-list --count HEAD).$sha"
  exit 0
fi
base=${tag#v}
ahead=$(git rev-list --count "$tag..HEAD")
if [ "$ahead" -eq 0 ]; then echo "$base"; else echo "$base-$ahead.$sha"; fi
