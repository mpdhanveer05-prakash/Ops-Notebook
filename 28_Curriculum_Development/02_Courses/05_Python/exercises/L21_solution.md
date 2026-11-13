# C05-L21 Running automation unattended and safely: reference solution

Python parts verified on 2026-11-13 with CPython 3.13.17 on Windows using a local stand-in for `fcntl` (built on `msvcrt.locking`); dry-run, atomic write, the 75 exit code for an overlapping run and the JSON output were observed. The systemd units were **not executed** (no systemd on the authoring machine): they follow the documented behaviour of systemd 255 and the lab's working units. Run the lab's `check.sh` on an Ubuntu 24.04 VM to validate them.

## `/opt/brewctl-nightly/bin/brewctl_nightly.py`

The wrapper calls `brewctl`'s own `main()` so there is one implementation of the report, captures its JSON, and publishes it atomically.

```python
#!/usr/bin/env python3
"""Nightly brewctl log report. Exit codes: 0 ok, 1 error rate at or above critical, 2 configuration, 75 another run is active."""
import argparse
import contextlib
import fcntl
import io
import json
import os
import sys
import tempfile
import time
from pathlib import Path

from brewctl.cli import main as brewctl_main

LOG = Path(os.environ.get("BREWCTL_LOG", "/var/log/nginx/access.log"))
OUT = Path(os.environ.get("BREWCTL_REPORT_DIR", "/var/lib/brewctl-nightly")) / "report.json"
LOCK = Path(os.environ.get("BREWCTL_LOCK", "/run/brewctl-nightly/lock"))
TOKEN_FILE = Path(os.environ.get("BREWCTL_TOKEN_FILE", "/etc/brewctl/token"))


def fail(msg, code=2):
    print(f"brewctl-nightly: {msg}", file=sys.stderr)
    return code


def read_token():
    mode = TOKEN_FILE.stat().st_mode & 0o777
    if mode & 0o077:
        raise PermissionError(f"{TOKEN_FILE} is mode {mode:o}; it must be 600")
    return TOKEN_FILE.read_text(encoding="utf-8").strip()


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--hold", type=float, default=0.0, help="sleep N seconds while holding the lock (tests)")
    args = ap.parse_args(argv)
    if not os.environ.get("BREWCTL_API"):
        return fail("BREWCTL_API is not set (EnvironmentFile=)")
    try:
        read_token()
    except OSError as exc:
        return fail(f"token file: {exc}")
    LOCK.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(LOCK, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return fail("another run is active", 75)
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = brewctl_main(["--output", "json", "logs", "report", str(LOG)])
    if rc == 2:
        return fail(f"brewctl could not read {LOG}")
    time.sleep(args.hold)
    text = buf.getvalue()
    json.loads(text)  # refuse to publish anything that is not JSON
    if args.dry_run:
        print("dry run: would write", OUT)
        print(text, end="")
        return rc
    OUT.parent.mkdir(parents=True, exist_ok=True)
    tmp = tempfile.NamedTemporaryFile("w", dir=OUT.parent, delete=False, encoding="utf-8")
    with tmp:
        tmp.write(text)
        tmp.flush()
        os.fsync(tmp.fileno())
    os.replace(tmp.name, OUT)
    print(f"report written to {OUT} (brewctl exit {rc})")
    return rc


if __name__ == "__main__":
    sys.exit(main())
```

Why it is shaped this way: the token file is checked (`mode & 0o077`) before anything else runs; the lock is acquired before any work and held in `fd` until the process exits; `--dry-run` takes the same path as a real run and only skips the write; `json.loads(text)` refuses to publish a non-JSON report; the exit code is brewctl's (0 or 1) so a critical error rate is visible to the scheduler; `75` means skipped.

## `/etc/systemd/system/brewctl-nightly.service`

```ini
[Unit]
Description=Nightly brewctl log report

[Service]
Type=oneshot
User=brewctl
WorkingDirectory=/opt/brewctl-nightly
EnvironmentFile=/etc/brewctl/nightly.env
ExecStart=/opt/brewctl-nightly/venv/bin/python /opt/brewctl-nightly/bin/brewctl_nightly.py
StateDirectory=brewctl-nightly
RuntimeDirectory=brewctl-nightly
SuccessExitStatus=75
TimeoutStartSec=120
MemoryMax=256M
Nice=10
Environment=PYTHONUNBUFFERED=1
```

Reasons for the limits (marking note: any defensible one-line reason is fine): `TimeoutStartSec=120` because the report on a daily log takes under ten seconds on the lab data, so two minutes is a generous multiple that still frees the lock the same night if the job hangs; `MemoryMax=256M` because the script streams the log line by line and needs a few megabytes, so 256 MB stops a runaway without risking a normal run. `SuccessExitStatus=75` is optional but good: a skipped overlap is not an alert. The unit points `LOG` and the lock/report paths at the defaults compiled into the script (`/var/log/nginx/access.log`, `/run/brewctl-nightly/lock`, `/var/lib/brewctl-nightly/report.json`); they match `StateDirectory=` and `RuntimeDirectory=`, which create the last two directories owned by the service user.

## `/etc/systemd/system/brewctl-nightly.timer`

```ini
[Unit]
Description=Run the nightly brewctl report at 03:30

[Timer]
OnCalendar=*-*-* 03:30:00
Persistent=true
RandomizedDelaySec=2min

[Install]
WantedBy=timers.target
```

## Setup commands

```bash
sudo useradd --system --no-create-home --shell /usr/sbin/nologin brewctl
sudo install -d /opt/brewctl-nightly/bin /etc/brewctl
sudo python3 -m venv /opt/brewctl-nightly/venv
sudo /opt/brewctl-nightly/venv/bin/pip install /path/to/brewctl-0.4.0-py3-none-any.whl   # or the lab's source tree
sudo install -m 0755 brewctl_nightly.py /opt/brewctl-nightly/bin/
printf 'BREWCTL_API=http://127.0.0.1:3000\n' | sudo tee /etc/brewctl/nightly.env >/dev/null
printf 'fake-token-for-this-exercise\n' | sudo tee /etc/brewctl/token >/dev/null
sudo chown brewctl:brewctl /etc/brewctl/token && sudo chmod 600 /etc/brewctl/token
sudo systemctl daemon-reload
sudo systemctl enable --now brewctl-nightly.timer
sudo systemctl start brewctl-nightly.service && echo "service exit 0"
systemctl list-timers brewctl-nightly.timer --no-pager
```

The token path is `/etc/brewctl/token` (default `TOKEN_FILE`); `EnvironmentFile=` carries only the non-secret `BREWCTL_API`.

## Verifying the acceptance criteria

| Criterion | How to see it |
|---|---|
| Unprivileged user, venv interpreter, absolute paths, `WorkingDirectory`, `EnvironmentFile`, `StateDirectory` | `systemctl cat brewctl-nightly.service` |
| `systemctl start` exits 0 and a next run is listed | the `&& echo` above; `systemctl list-timers` |
| `--dry-run` writes nothing | `sudo -u brewctl env ... python brewctl_nightly.py --dry-run`, then check that `report.json` is unchanged (`stat -c %y`) |
| Overlap: second run exits 75 | run once with `--hold 5 &`, then again within 5 s: `exit 75` and one `report written` line |
| Token mode | `stat -c '%a %U' /etc/brewctl/token` shows `600 brewctl`; `chmod 644` it and the script exits 2 with `token file: ... must be 600` |
| Limits | `systemctl show brewctl-nightly.service -p TimeoutStartUSec -p MemoryMax` |

## `RUNBOOK.md` (14 lines)

```markdown
## brewctl-nightly

Writes the 5xx report for yesterday's NGINX log to /var/lib/brewctl-nightly/report.json at 03:30. The capacity dashboard reads that file.

- Last run: `journalctl -u brewctl-nightly.service -n 50 --no-pager`; next run: `systemctl list-timers brewctl-nightly.timer`.
- Run it as the scheduler does: `sudo systemd-run --wait --pipe --collect -p User=brewctl -p WorkingDirectory=/opt/brewctl-nightly -p EnvironmentFile=/etc/brewctl/nightly.env /opt/brewctl-nightly/venv/bin/python /opt/brewctl-nightly/bin/brewctl_nightly.py --dry-run`
- Exit 0: report written, error rate fine. Exit 1: report written, 5xx rate at or above critical (a Brewbase problem, not a job problem). Exit 2: configuration (missing BREWCTL_API, unreadable log, token file not mode 600). Exit 75: another run was active (not an alert).
- Safe to try first: `--dry-run`, `systemctl start brewctl-nightly.service`. Not safe: deleting the lock file (it is released automatically) or loosening the token file's mode.
- Tell: platform on-call; attach the journal lines and `systemctl cat` output.
```

## Marking notes

Full marks need every acceptance criterion, but the common partial answers are worth recognising:

- Uses `/usr/bin/python3` instead of the venv: the lab's fault 1; mark the criterion failed.
- Reads the token with a bare `open()` and never checks its mode: criterion failed (the refusal is the point).
- Lock implemented with a marker or PID file: functional, but loses the "released on `kill -9`" property; accept with a comment.
- `--dry-run` implemented as a separate code path that does not read the log: weak; the criterion asks for the same path.
- Runbook longer than 15 lines or missing the `systemd-run` line: partial.
