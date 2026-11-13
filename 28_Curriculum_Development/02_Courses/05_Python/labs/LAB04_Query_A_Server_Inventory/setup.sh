#!/usr/bin/env bash
# C05-LAB04 setup: create ~/c05-lab04 with inventory.py (40 hosts), expected.txt and a starter answers.py.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab04"
mkdir -p "$work"
cp "$here/files/inventory.py" "$here/files/expected.txt" "$work/"
if [[ ! -f $work/answers.py ]]; then
  cat > "$work/answers.py" <<'PYEOF'
#!/usr/bin/env python3
"""Answer eight operational questions about the Brewbase inventory (see the lab README)."""
from collections import Counter, defaultdict

from inventory import HOSTS, MONITORED

EOL_OS = {"ubuntu-20.04", "centos-7"}

print("Q1", "...")
PYEOF
fi
echo "Created $work: inventory.py, expected.txt, answers.py (starter)."
