#!/usr/bin/env bash
# Usage: compare_layers.sh <base-image> <derived-image>
# Prints: base_layers=N derived_layers=M shared_prefix=K   (K = how many leading layers (diff IDs) are identical)
set -euo pipefail
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi
a="$(docker image inspect --format '{{json .RootFS.Layers}}' "$1")"
b="$(docker image inspect --format '{{json .RootFS.Layers}}' "$2")"
"$PY" - "$a" "$b" <<'PYEOF'
import json, sys
a, b = json.loads(sys.argv[1]), json.loads(sys.argv[2])
k = 0
while k < min(len(a), len(b)) and a[k] == b[k]:
    k += 1
print("base_layers=%d derived_layers=%d shared_prefix=%d" % (len(a), len(b), k))
PYEOF
