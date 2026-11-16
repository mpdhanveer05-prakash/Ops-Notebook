#!/usr/bin/env bash
# C12-LAB16 reference solution: fixes the four faults and pulls by digest through the cache.
set -euo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab16}"
SKOPEO_IMAGE="${SKOPEO_IMAGE:-quay.io/skopeo/stable:latest}"
[ -f "$WORK/deploy.env" ] || { echo "solution: run setup.sh first" >&2; exit 2; }

IFS=: read -r LAB_USER LAB_PASS < "$WORK/lab-credentials"
DIGEST="$(tr -d '[:space:]' < "$WORK/expected.digest")"

# fault 3: the deploy host does not trust the private CA -> install the CA certificate (public part only)
cp "$WORK/pki/ca.crt" "$WORK/trust/ca.crt"

# fault 1: no login -> create an auth file with skopeo login (password read from stdin)
printf '%s' "$LAB_PASS" | "$ENGINE" run --rm -i --user "$(id -u):$(id -g)" -e HOME=/tmp --network c12lab16 \
  -v "$WORK:/work" "$SKOPEO_IMAGE" login --authfile /work/auth.json --cert-dir /work/trust \
  -u "$LAB_USER" --password-stdin registry:5000

# faults 2 and 4: typo in the repository, and a tag whose index has no entry for this CPU -> correct
# repository name and a digest reference; the route goes through the cache (cache:5000)
cat > "$WORK/deploy.env" <<ENV
DEPLOY_REGISTRY=cache:5000
DEPLOY_REPO=brewbase/orders-api
DEPLOY_REF=@${DIGEST}
DEPLOY_CERT_DIR=trust
DEPLOY_AUTHFILE=auth.json
ENV

cat > "$WORK/runbook.md" <<'MD'
# Deploy host cannot pull: runbook

1. Error: `unauthorized: authentication required`. Step: credentials (the registry answers 401 to a client without a credential). Fix: create an auth file with `skopeo login --authfile` and point DEPLOY_AUTHFILE at it.
2. Error: `x509: certificate signed by unknown authority`. Step: the TLS handshake, before any credential is sent. Fix: copy the private CA certificate (ca.crt only, never ca.key) into the trust folder and set DEPLOY_CERT_DIR. No insecure setting is used.
3. Error: `manifest unknown` for repository `brewbase/order-api`. Step: finding the manifest. Fix: compare the reference with the repository list and correct the typo to `brewbase/orders-api`.
4. Error: `no image found in image index for architecture` for tag 1.4.1. Step: platform selection; the index behind that tag only lists the other CPU architecture. Fix: stop using the tag and deploy the digest recorded when the image was pushed (expected.digest).
5. Route: the deploy host pulls from cache:5000, so the origin is asked once and later pulls are served from the cache disk.

## Tagging policy

- Every merge pushes `sha-<short commit>`; a Git tag `vX.Y.Z` pushes `X.Y.Z`, `X.Y` and `X`.
- `X.Y.Z` and `sha-*` never move; `X.Y` and `X` move to the newest patch; `latest` is for people only.
- Production deploys `X.Y.Z@sha256:<digest>` and the digest is stored in the deployment file.
- The registry enforces tag immutability for `X.Y.Z` and `sha-*`.
- Retention keeps all releases and the last 30 days of `sha-*` tags plus anything deployed.
MD

bash "$WORK/deploy.sh"
echo "solution: applied"
