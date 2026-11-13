#!/usr/bin/env bash
# C05-LAB01 reference solution: writes ~/c05-lab01/hostinfo.py and makes it executable.
set -euo pipefail
work="$HOME/c05-lab01"
mkdir -p "$work"
cat > "$work/hostinfo.py" <<'PYEOF'
#!/usr/bin/env python3
"""Print a short report about this host: name, OS, kernel, Python and user."""
import getpass
import platform
import socket

# The OS name comes from /etc/os-release on Linux (Python 3.10+).
try:
    os_name = platform.freedesktop_os_release()["PRETTY_NAME"]
except OSError:
    os_name = platform.system()  # not a Linux system with /etc/os-release

print("hostname:", socket.gethostname())
print("os:", os_name)
print("kernel:", platform.release())
print("python:", platform.python_version())
print("user:", getpass.getuser())
PYEOF
chmod +x "$work/hostinfo.py"
echo "Wrote $work/hostinfo.py"
