#!/usr/bin/env bash
# C11-LAB22 setup: ~/c11-lab22 with blue and green both on v1, blue active. The learner implements switch and rollback.
set -euo pipefail
LAB_SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c11-lab22}"
mkdir -p "$LAB_DIR"
cp -r "$LAB_SRC/files/." "$LAB_DIR/"
# the starter script is the reference one with the learner's section replaced by stubs
python3 - "$LAB_DIR" <<'PY'
import re, sys
d = sys.argv[1]
src = open(f"{d}/solution/bluegreen.sh").read()
stub = ('# --- learner section: implement verify_outside, cmd_switch and cmd_rollback ---\n'
        'verify_outside() { echo "TODO verify_outside"; return 1; }\n'
        'cmd_switch() { echo "TODO cmd_switch"; exit 1; }\n'
        'cmd_rollback() { echo "TODO cmd_rollback"; exit 1; }\n')
out = re.sub(r"# --- BEGIN LEARNER.*?# --- END LEARNER ---\n", lambda m: stub, src, flags=re.S)
open(f"{d}/bluegreen.sh", "w").write(out)
PY
rm -rf "$LAB_DIR/solution"
chmod +x "$LAB_DIR"/*.sh
cd "$LAB_DIR"
./build-image.sh v1
./build-image.sh v2
./build-image.sh v3-bad BAD_CONFIG_KEY=true      # starts, is ready, but every /orders call fails
mkdir -p state
echo blue > state/active; echo v1 > state/blue; echo v1 > state/green
printf 'BLUE_TAG=v1\nGREEN_TAG=v1\n' > .env
docker compose up -d
for _ in $(seq 1 30); do curl -fs -o /dev/null http://127.0.0.1:8080/version && break; sleep 1; done
echo "lab ready in $LAB_DIR: blue is active on http://127.0.0.1:8080"
