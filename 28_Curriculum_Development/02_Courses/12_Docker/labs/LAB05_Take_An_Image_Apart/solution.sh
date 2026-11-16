#!/usr/bin/env bash
# C12-LAB05 reference solution: fills Part A, and Part B when Docker is usable. Needs internet access to Docker Hub for Part B.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab05}"
NODE_IMAGE="${NODE_IMAGE:-node:24-alpine}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
[ -f "$LAB_DIR/refs.txt" ] || { echo "run setup.sh first" >&2; exit 1; }
"$PY" "$HERE/files/imageref.py" --file "$LAB_DIR/refs.txt" --kv > "$LAB_DIR/answers.txt"
cat > "$LAB_DIR/explain.md" <<'EXPL'
# Tags, digests and base images

Two tags can resolve to the same content because a tag is only a name that points at an image; docker tag adds another name for the same image ID and layers, and a registry can also point several tags at one manifest. A digest is the SHA-256 hash of the exact bytes of a manifest or layer, so it cannot refer to different content: if one byte changed the hash would differ. That is why a tag such as node:24-alpine can move to a rebuilt image next week, while node@sha256:... always names the same thing.

In the Brewbase production Dockerfile I would use the tag together with the digest, for example node:24-alpine@sha256:..., refreshed by an automated pull request. The tag documents the intent and the digest fixes the content, which makes builds reproducible and lets us redeploy exactly what ran before.

I would accept a new base image only if it comes from a Docker Official, verified publisher or reputable upstream source, is regularly updated with a linked source repository, and is small without a shell or tools we do not need. For PostgreSQL Brewbase should use the official upstream postgres image, not the Bitnami one whose versioned images moved to the unpatched bitnamilegacy namespace.
EXPL
if ! docker info >/dev/null 2>&1; then
  for k in b_index_digest b_amd64_digest b_arm64_digest b_layers_amd64 b_derived_extra_layers b_shared_layers b_retag_same_id; do echo "$k=" >> "$LAB_DIR/answers.txt"; done
  echo "docker not usable: Part B left empty"; exit 0
fi
REPO="${NODE_IMAGE%%:*}"
docker pull --platform linux/amd64 "$NODE_IMAGE" >/dev/null
INDEX="$(docker buildx imagetools inspect "$NODE_IMAGE" | awk '/^Digest:/ {print $2; exit}')"
RAW="$(docker buildx imagetools inspect --raw "$NODE_IMAGE")"
plat() { printf '%s' "$RAW" | "$PY" -c 'import json,sys
want=sys.argv[1]
for m in json.load(sys.stdin).get("manifests", []):
    p = m.get("platform", {})
    if p.get("os") == "linux" and p.get("architecture") == want:
        print(m["digest"]); break' "$1"; }
AMD="$(plat amd64)"; ARM="$(plat arm64)"
docker pull "${REPO}@${INDEX}" >/dev/null
docker build -q -f "$LAB_DIR/Dockerfile.derived" --build-arg "BASE=$NODE_IMAGE" -t c12-lab05:derived "$LAB_DIR" >/dev/null
CMP="$("$LAB_DIR/compare_layers.sh" "$NODE_IMAGE" c12-lab05:derived)"
cv() { printf '%s\n' "$CMP" | tr ' ' '\n' | grep "^$1=" | cut -d= -f2; }
BASE_L="$(cv base_layers)"; DER_L="$(cv derived_layers)"; SHARED="$(cv shared_prefix)"
docker tag "$NODE_IMAGE" c12-lab05:copy
if [ "$(docker image inspect --format '{{.Id}}' "$NODE_IMAGE")" = "$(docker image inspect --format '{{.Id}}' c12-lab05:copy)" ]; then SAME=yes; else SAME=no; fi
{
  echo "b_index_digest=$INDEX"
  echo "b_amd64_digest=$AMD"
  echo "b_arm64_digest=$ARM"
  echo "b_layers_amd64=$BASE_L"
  echo "b_derived_extra_layers=$((DER_L - BASE_L))"
  echo "b_shared_layers=$SHARED"
  echo "b_retag_same_id=$SAME"
} >> "$LAB_DIR/answers.txt"
echo "Part B recorded in $LAB_DIR/answers.txt"
