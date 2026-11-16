#!/usr/bin/env python3
"""Flag shell-form CMD and ENTRYPOINT in Dockerfiles (offline, standard library only).

Usage: lint_dockerfile.py Dockerfile [Dockerfile ...]
Prints one line per finding. Exit status 1 if any shell-form CMD or ENTRYPOINT is found, otherwise 0.
Handles comments, line continuations (backslash) and parser directives; HEALTHCHECK CMD is not checked.
"""
import json
import re
import sys


def logical_lines(path):
    """Yield (line_number, text) for each logical instruction line."""
    buf, start = "", 0
    with open(path, encoding="utf-8") as fh:
        for n, raw in enumerate(fh, 1):
            line = raw.rstrip("\r\n")
            if not buf and (not line.strip() or line.lstrip().startswith("#")):
                continue
            if line.lstrip().startswith("#") and buf:
                continue
            if not buf:
                start = n
            if line.rstrip().endswith("\\"):
                buf += line.rstrip()[:-1] + " "
                continue
            buf += line
            yield start, buf.strip()
            buf = ""
    if buf:
        yield start, buf.strip()


def is_exec_form(value):
    value = value.strip()
    if not value.startswith("["):
        return False
    try:
        parsed = json.loads(value)
    except ValueError:
        return False
    return isinstance(parsed, list) and all(isinstance(x, str) for x in parsed)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    findings = 0
    for path in sys.argv[1:]:
        for n, text in logical_lines(path):
            m = re.match(r"^(CMD|ENTRYPOINT)\s+(.*)$", text, re.I)
            if not m:
                continue
            kind, value = m.group(1).upper(), m.group(2)
            if not is_exec_form(value):
                findings += 1
                print("%s:%d: shell-form %s (PID 1 will be /bin/sh -c ...): %s" % (path, n, kind, value))
    sys.exit(1 if findings else 0)


if __name__ == "__main__":
    main()
