#!/usr/bin/env bash
# C05-LAB21 setup: install a nightly job that works by hand but fails under systemd (several faults).
# Needs root and systemd (Ubuntu 24.04 VM). Idempotent: running it again resets the broken start.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
if [[ $EUID -ne 0 ]]; then echo "run with sudo: sudo bash setup.sh" >&2; exit 1; fi
command -v systemctl >/dev/null || { echo "systemd is required" >&2; exit 1; }
PYTHON=${PYTHON:-python3}

id brewops >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin brewops
install -d -m 0755 /opt/brewops /opt/brewops/bin /opt/brewops/data /etc/brewops
[[ -x /opt/brewops/venv/bin/python ]] || "$PYTHON" -m venv /opt/brewops/venv
purelib=$(/opt/brewops/venv/bin/python -c 'import sysconfig; print(sysconfig.get_paths()["purelib"])')
install -m 0644 "$here/files/start/brewjob_lib.py" "$purelib/brewjob_lib.py"
install -m 0755 "$here/files/start/nightly_report.py" /opt/brewops/bin/nightly_report.py
install -m 0644 "$here/files/data/access.log" /opt/brewops/data/access.log

# Fault 4: the secret is readable by root only, but the job runs as the brewops user.
printf '%s\n' 'lab-only-fake-token-not-a-real-secret' > /etc/brewops/token
chown root:root /etc/brewops/token
chmod 0600 /etc/brewops/token
# Fault 3 lives in the unit: report.env exists, but the service never loads it.
printf '%s\n' 'BREWOPS_API_URL=http://127.0.0.1:3000' > /etc/brewops/report.env
chmod 0644 /etc/brewops/report.env

systemctl disable --now brewops-report.timer >/dev/null 2>&1 || true
install -m 0644 "$here/files/start/brewops-report.service" /etc/systemd/system/brewops-report.service
install -m 0644 "$here/files/start/brewops-report.timer" /etc/systemd/system/brewops-report.timer
rm -rf /var/lib/brewops
systemctl daemon-reload
echo "Installed. Try: sudo systemctl start brewops-report.service ; systemctl status brewops-report.service"
