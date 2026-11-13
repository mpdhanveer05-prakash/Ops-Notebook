#!/usr/bin/env bash
# C05-LAB02 reference solution: writes ~/c05-lab02/parse_line.py (string methods only, no re).
set -euo pipefail
work="$HOME/c05-lab02"
mkdir -p "$work"
cat > "$work/parse_line.py" <<'PYEOF'
#!/usr/bin/env python3
"""Print the main fields of each NGINX access-log line in a file, using string methods only."""
import sys

path = sys.argv[1] if len(sys.argv) > 1 else "lines.txt"

with open(path, encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        ip = line.partition(" ")[0]
        parts = line.split('"')            # [prefix, request, status+bytes, referer, " ", agent, time]
        method, req_path, _proto = parts[1].split(" ")
        status_text, bytes_text = parts[2].split()
        agent = parts[5]
        status = int(status_text)
        size = 0 if bytes_text == "-" else int(bytes_text)
        print(f"{ip:<15} {method:<6} {req_path:<26} {status:>3} {size:>7,}  {agent[:20]}")
PYEOF
chmod +x "$work/parse_line.py"
echo "Wrote $work/parse_line.py"
