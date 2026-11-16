#!/usr/bin/env bash
# C12-LAB03 setup: creates the working folder, the sample OCI layout (Part A) and a trace.txt template.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
mkdir -p "$LAB_DIR"
rm -rf "$LAB_DIR/sample"
"$PY" "$HERE/files/make_oci_layout.py" "$LAB_DIR/sample"
if [ ! -f "$LAB_DIR/trace.txt" ]; then
  cat > "$LAB_DIR/trace.txt" <<'TPL'
# One key=value per line, no quotes. Part B lines may stay empty only if Docker is unavailable.
a_index_sha256=
a_manifest_digest=
a_config_digest=
a_layer_count=
b_container_id=
b_docker_pid=
b_ctr_pid=
b_runc_pid=
b_shim_child_pid=
b_bundle=
b_namespace_count=
b_save_manifest_mediatype=
b_image_store=
TPL
fi
echo "Part A: python3 $HERE/files/oci_inspect.py $LAB_DIR/sample"
if command -v docker >/dev/null 2>&1; then echo "docker found: $(docker --version)"; else echo "docker not found: Part B will be skipped"; fi
