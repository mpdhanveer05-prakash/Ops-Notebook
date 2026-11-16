#!/usr/bin/env bash
# C12-LAB16 setup: TLS+auth registry, pull-through cache, stand-in images, and a broken "deploy host".
# Needs: docker (or podman via ENGINE=podman), openssl, curl, python3. Linux only. Not run against a real engine yet.
set -euo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab16}"
NET=c12lab16
SKOPEO_IMAGE="${SKOPEO_IMAGE:-quay.io/skopeo/stable:latest}"
HERE="$(cd "$(dirname "$0")" && pwd)"

skopeo() { "$ENGINE" run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp --network "$NET" -v "$WORK:/work" "$SKOPEO_IMAGE" "$@"; }

for tool in "$ENGINE" openssl curl python3; do
  command -v "$tool" >/dev/null || { echo "setup: '$tool' is required" >&2; exit 2; }
done

# start from a clean state so that setup is repeatable
"$ENGINE" rm -f c12lab16-registry c12lab16-cache >/dev/null 2>&1 || true
"$ENGINE" network rm "$NET" >/dev/null 2>&1 || true
rm -rf "$WORK"
mkdir -p "$WORK"/{pki,auth,trust,pulled}

# 1. private CA and a server certificate valid for the three names clients use
openssl req -x509 -newkey rsa:2048 -nodes -days 14 -subj "/CN=Brewbase Lab CA" \
  -keyout "$WORK/pki/ca.key" -out "$WORK/pki/ca.crt" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=registry" \
  -keyout "$WORK/pki/server.key" -out "$WORK/pki/server.csr" 2>/dev/null
printf 'subjectAltName=DNS:registry,DNS:cache,DNS:localhost\n' > "$WORK/pki/san.ext"
openssl x509 -req -in "$WORK/pki/server.csr" -CA "$WORK/pki/ca.crt" -CAkey "$WORK/pki/ca.key" \
  -CAcreateserial -days 14 -extfile "$WORK/pki/san.ext" -out "$WORK/pki/server.crt" 2>/dev/null
chmod 644 "$WORK"/pki/*.crt "$WORK/pki/server.key"   # the registry container runs as another uid

# 2. a throw-away lab credential (random, local only, never reused)
LAB_USER=labuser
LAB_PASS="lab-$(openssl rand -hex 8)"
printf '%s:%s\n' "$LAB_USER" "$LAB_PASS" > "$WORK/lab-credentials"
chmod 600 "$WORK/lab-credentials"
"$ENGINE" run --rm --entrypoint htpasswd httpd:2.4 -Bbn "$LAB_USER" "$LAB_PASS" > "$WORK/auth/htpasswd"
chmod 644 "$WORK/auth/htpasswd"

# 3. network and the two registries
"$ENGINE" network create "$NET" >/dev/null
"$ENGINE" run -d --name c12lab16-registry --network "$NET" --network-alias registry \
  -p 127.0.0.1:5443:5000 \
  -v "$WORK/pki:/certs:ro" -v "$WORK/auth:/auth:ro" \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/server.crt -e REGISTRY_HTTP_TLS_KEY=/certs/server.key \
  -e REGISTRY_AUTH=htpasswd -e REGISTRY_AUTH_HTPASSWD_REALM=lab \
  -e REGISTRY_AUTH_HTPASSWD_PATH=/auth/htpasswd registry:2 >/dev/null
"$ENGINE" run -d --name c12lab16-cache --network "$NET" --network-alias cache \
  -p 127.0.0.1:5444:5000 \
  -v "$WORK/pki:/certs:ro" -v "$WORK/pki/ca.crt:/etc/ssl/certs/lab-ca.crt:ro" \
  -e SSL_CERT_FILE=/etc/ssl/certs/lab-ca.crt \
  -e REGISTRY_HTTP_TLS_CERTIFICATE=/certs/server.crt -e REGISTRY_HTTP_TLS_KEY=/certs/server.key \
  -e REGISTRY_PROXY_REMOTEURL=https://registry:5000 \
  -e REGISTRY_PROXY_USERNAME="$LAB_USER" -e REGISTRY_PROXY_PASSWORD="$LAB_PASS" registry:2 >/dev/null

for i in $(seq 1 30); do
  code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$WORK/pki/ca.crt" -u "$LAB_USER:$LAB_PASS" https://localhost:5443/v2/ || true)
  [ "$code" = "200" ] && break
  sleep 1
done
[ "$code" = "200" ] || { echo "setup: registry did not become ready (last HTTP code $code)" >&2; exit 1; }

# 4. publish the stand-in orders-api image under a semver tag and a SHA tag (host architecture)
SRC=docker://docker.io/library/busybox:1.36
DEST=docker://registry:5000/brewbase/orders-api
skopeo copy --digestfile /work/expected.digest --dest-cert-dir /work/pki --dest-creds "$LAB_USER:$LAB_PASS" "$SRC" "$DEST:1.4.0"
skopeo copy --dest-cert-dir /work/pki --dest-creds "$LAB_USER:$LAB_PASS" "$SRC" "$DEST:sha-3f9c2ab"

# 5. a tag whose index only contains the other CPU architecture
case "$(uname -m)" in x86_64|amd64) FOREIGN=arm64 ;; *) FOREIGN=amd64 ;; esac
skopeo copy --override-arch "$FOREIGN" --dest-cert-dir /work/pki --dest-creds "$LAB_USER:$LAB_PASS" "$SRC" "$DEST:foreign-only"
ACCEPT='application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json'
curl -s --cacert "$WORK/pki/ca.crt" -u "$LAB_USER:$LAB_PASS" -H "Accept: $ACCEPT" \
  https://localhost:5443/v2/brewbase/orders-api/manifests/foreign-only -o "$WORK/foreign.manifest"
python3 "$HERE/files/make_index.py" "$WORK/foreign.manifest" "$FOREIGN" > "$WORK/foreign.index.json"
code=$(curl -s -o /dev/null -w '%{http_code}' -X PUT --cacert "$WORK/pki/ca.crt" -u "$LAB_USER:$LAB_PASS" \
  -H 'Content-Type: application/vnd.oci.image.index.v1+json' --data-binary "@$WORK/foreign.index.json" \
  https://localhost:5443/v2/brewbase/orders-api/manifests/1.4.1)
[ "$code" = "201" ] || { echo "setup: could not push the foreign-only index (HTTP $code)" >&2; exit 1; }
rm -f "$WORK/foreign.manifest" "$WORK/foreign.index.json"

# 6. the broken deploy host
cp "$HERE/files/deploy.sh" "$WORK/deploy.sh"
cp "$HERE/files/deploy.env.broken" "$WORK/deploy.env"
chmod +x "$WORK/deploy.sh"

echo "setup: done. Working folder: $WORK"
echo "setup: the deploy host is broken. Run:  bash $WORK/deploy.sh"
