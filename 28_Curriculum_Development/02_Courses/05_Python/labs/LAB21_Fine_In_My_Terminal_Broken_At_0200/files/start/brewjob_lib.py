"""brewjob_lib: the small library behind the nightly report job (standard library only).

setup.sh installs this module into the job's virtual environment ONLY, never into the system Python.
"""
import os
import re
import tempfile
from pathlib import Path

LINE = re.compile(r'^\S+ \S+ \S+ \[[^\]]+\] "(?P<method>[A-Z]+) (?P<path>\S+) [^"]*" (?P<status>\d{3}) ')


def summarise(lines):
    """Count requests, 5xx responses and malformed lines in an NGINX access log."""
    requests = errors = malformed = 0
    for raw in lines:
        raw = raw.strip()
        if not raw:
            continue
        m = LINE.match(raw)
        if not m:
            malformed += 1
            continue
        requests += 1
        if m.group("status").startswith("5"):
            errors += 1
    rate = round(100.0 * errors / requests, 2) if requests else 0.0
    return {"requests": requests, "errors_5xx": errors, "error_rate_pct": rate, "malformed": malformed}


def atomic_write(path, text):
    """Write text to path so a reader sees the old file or the new file, never half of one."""
    path = Path(path)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise
