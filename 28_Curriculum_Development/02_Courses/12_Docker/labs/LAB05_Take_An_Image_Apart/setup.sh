#!/usr/bin/env bash
# C12-LAB05 setup: creates the working folder, refs.txt (Part A) and an answers.txt template.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab05}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
mkdir -p "$LAB_DIR"
# An illustrative digest: the SHA-256 of a fixed phrase. It is not the digest of any real image.
D="sha256:$("$PY" -c 'import hashlib; print(hashlib.sha256(b"c12-lab05-illustrative-digest").hexdigest())')"
cat > "$LAB_DIR/refs.txt" <<EOF
# N reference   (normalise each to registry|repository|tag|digest; the digest below is illustrative, not a real image)
1 nginx
2 nginx:1.27
3 grafana/grafana
4 ghcr.io/acme/orders:v3
5 localhost:5000/team/api:dev
6 registry.example.com:8443/a/b/c@$D
7 postgres:18@$D
EOF
if [ ! -f "$LAB_DIR/answers.txt" ]; then
  cat > "$LAB_DIR/answers.txt" <<'TPL'
# One key=value per line, no quotes. Part A: registry|repository|tag|digest (leave a part empty, keep the bars).
ref_1=
ref_2=
ref_3=
ref_4=
ref_5=
ref_6=
ref_7=
# Part B (Docker). Digests are sha256:<64 hex>. b_retag_same_id is yes or no.
b_index_digest=
b_amd64_digest=
b_arm64_digest=
b_layers_amd64=
b_derived_extra_layers=
b_shared_layers=
b_retag_same_id=
TPL
fi
cp -f "$HERE/files/imageref.py" "$HERE/files/Dockerfile.derived" "$HERE/files/compare_layers.sh" "$LAB_DIR/"
chmod +x "$LAB_DIR/compare_layers.sh"
echo "Part A: normalise the references in $LAB_DIR/refs.txt, check with: $PY $LAB_DIR/imageref.py REF"
if docker info >/dev/null 2>&1; then echo "docker usable: $(docker --version)"; else echo "docker is not usable by this user: Part B will be skipped"; fi
