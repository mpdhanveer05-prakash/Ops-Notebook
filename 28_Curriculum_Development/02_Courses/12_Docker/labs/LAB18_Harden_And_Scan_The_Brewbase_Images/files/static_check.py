#!/usr/bin/env python3
"""Offline checks for the LAB18 hardening: parses Dockerfile and compose.yaml, needs no container engine.

Usage: static_check.py LAB_FOLDER
Prints PASS/FAIL lines, exits 1 if any check fails. Needs PyYAML (Ubuntu: sudo apt-get install python3-yaml).
"""
import os
import re
import sys

try:
    import yaml
except ImportError:  # pragma: no cover
    print("FAIL PyYAML is required for the static checks (sudo apt-get install python3-yaml)")
    sys.exit(2)

failures = 0


def check(ok, message):
    global failures
    print(("PASS " if ok else "FAIL ") + message)
    if not ok:
        failures += 1


def dockerfile_checks(path):
    with open(path, encoding="utf-8") as handle:
        lines = [ln.strip() for ln in handle if ln.strip() and not ln.strip().startswith("#")]
    users = [ln.split(None, 1)[1] for ln in lines if ln.upper().startswith("USER ")]
    last = users[-1] if users else ""
    uid = last.split(":")[0]
    check(bool(users) and uid.isdigit() and int(uid) > 0, "Dockerfile ends with a numeric non-root USER (found %r)" % (last or "none"))
    secret_words = re.compile(r"(PASSWORD|PASSWD|SECRET|TOKEN|API_?KEY|PRIVATE_?KEY)", re.I)
    leaks = [ln for ln in lines if re.match(r"(ENV|ARG)\s", ln, re.I) and secret_words.search(ln.split("=")[0])]
    check(not leaks, "Dockerfile has no ENV/ARG that looks like a secret (found %s)" % (leaks or "none"))


def compose_checks(path):
    with open(path, encoding="utf-8") as handle:
        doc = yaml.safe_load(handle)
    check("version" not in doc, "compose.yaml has no obsolete top-level 'version' key")
    svc = (doc.get("services") or {}).get("orders-api") or {}
    check(bool(svc), "service orders-api exists")
    caps = [str(c).upper() for c in (svc.get("cap_drop") or [])]
    check("ALL" in caps, "cap_drop contains ALL")
    check(svc.get("read_only") is True, "read_only: true")
    tmpfs = svc.get("tmpfs") or []
    tmpfs = [tmpfs] if isinstance(tmpfs, str) else tmpfs
    check(any(str(t).split(":")[0] == "/tmp" for t in tmpfs), "tmpfs mounted at /tmp")
    sec = [str(s) for s in (svc.get("security_opt") or [])]
    check(any(s.startswith("no-new-privileges") and not s.endswith("false") for s in sec), "no-new-privileges set")
    check(bool(svc.get("mem_limit")), "memory limit set (mem_limit)")
    check(bool(svc.get("cpus")), "CPU limit set (cpus)")
    check(bool(svc.get("pids_limit")), "PID limit set (pids_limit)")
    volumes = [str(v) for v in (svc.get("volumes") or [])]
    check(not any("docker.sock" in v for v in volumes), "docker.sock is not mounted")
    check(not svc.get("privileged"), "container is not privileged")
    check("db_password" in (svc.get("secrets") or []), "db_password delivered as a runtime secret file")
    env = svc.get("environment") or {}
    env_keys = list(env.keys()) if isinstance(env, dict) else [str(e).split("=")[0] for e in env]
    check(not any(re.search(r"PASSWORD|SECRET|TOKEN", k, re.I) and not k.endswith("_FILE") for k in env_keys),
          "no secret value passed through environment")


def main():
    if len(sys.argv) != 2:
        sys.stderr.write(__doc__)
        return 2
    folder = sys.argv[1]
    dockerfile_checks(os.path.join(folder, "Dockerfile"))
    compose_checks(os.path.join(folder, "compose.yaml"))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
