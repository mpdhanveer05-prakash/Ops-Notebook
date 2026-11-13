#!/usr/bin/env bash
# C05-LAB03 setup: create ~/c05-lab03 with a starter check_host.py that only prints the real values.
set -euo pipefail
work="$HOME/c05-lab03"
mkdir -p "$work"
if [[ ! -f $work/check_host.py ]]; then
  cat > "$work/check_host.py" <<'PYEOF'
#!/usr/bin/env python3
"""Starter: prints real disk and load values. Turn it into a threshold checker (see the lab README)."""
import os
import shutil

usage = shutil.disk_usage("/")
print(f"/ used {usage.used / usage.total * 100:.1f}%")
print(f"load1 {os.getloadavg()[0]:.2f}")
PYEOF
fi
echo "Created $work/check_host.py (starter). Run it: python3 $work/check_host.py"
