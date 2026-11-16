#!/usr/bin/env bash
# C12-LAB04 setup: copies the lab files to the working folder and creates a results template.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab04}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$LAB_DIR"
cp -f "$HERE/files/server.js" "$HERE/files/Dockerfile.shell" "$HERE/files/Dockerfile.exec" \
      "$HERE/files/lint_dockerfile.py" "$HERE/files/measure_stop.sh" "$LAB_DIR/"
chmod +x "$LAB_DIR/measure_stop.sh"
if [ ! -f "$LAB_DIR/results.txt" ]; then
  cat > "$LAB_DIR/results.txt" <<'TPL'
# Your own measurements, one key=value per line, seconds with one decimal. No quotes.
shell_stop_seconds=
shell_exit_code=
exec_stop_seconds=
exec_exit_code=
init_stop_seconds=
init_exit_code=
restart_count=
crash_exit_code=
TPL
fi
if docker info >/dev/null 2>&1; then echo "docker usable: $(docker --version)"; else echo "docker is not usable by this user (install it: C12-L01, or add yourself to the docker group)"; fi
echo "Working folder: $LAB_DIR"
