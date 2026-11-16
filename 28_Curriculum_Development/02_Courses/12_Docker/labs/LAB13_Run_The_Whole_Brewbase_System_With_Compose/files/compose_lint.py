#!/usr/bin/env python3
"""Offline static checks for a Compose file (C12 labs 13 to 15). Needs PyYAML.

Usage: compose_lint.py compose.yaml [--expect-services web,orders-api,...]
It does not replace `docker compose config`, which also validates against the full specification.
Prints PASS/FAIL lines; exits 1 if any check fails.
"""
import sys

import yaml

VALID_CONDITIONS = {"service_started", "service_healthy", "service_completed_successfully"}


def lint(path, expected):
    with open(path, encoding="utf-8") as handle:
        doc = yaml.safe_load(handle)
    results = []

    def check(ok, message):
        results.append((ok, message))

    check(isinstance(doc, dict) and "services" in doc, "file has a services mapping")
    if not results[-1][0]:
        return results
    services = doc["services"]
    check("version" not in doc, "no obsolete top-level version key")
    if expected:
        check(set(expected) <= set(services), "services present: " + ", ".join(expected))
    volumes = set((doc.get("volumes") or {}).keys())
    networks = set((doc.get("networks") or {}).keys())
    for name, svc in services.items():
        image = svc.get("image", "")
        if image and "build" not in svc:
            check(":" in image and not image.endswith(":latest"), f"{name}: image pinned to a tag ({image})")
        check("container_name" not in svc, f"{name}: no fixed container_name (keeps project scoping)")
        deps = svc.get("depends_on") or {}
        if isinstance(deps, list):
            deps = {d: {"condition": "service_started"} for d in deps}
        for dep, cfg in deps.items():
            cond = (cfg or {}).get("condition", "service_started")
            check(dep in services, f"{name}: depends_on target {dep} exists")
            check(cond in VALID_CONDITIONS, f"{name}: condition {cond} is valid")
            if dep in services and cond == "service_healthy":
                check("healthcheck" in services[dep], f"{name}: {dep} has a healthcheck to wait for")
            if dep in services and cond == "service_completed_successfully":
                check(services[dep].get("restart", "no") in ("no", False),
                      f"{name}: {dep} must not restart (it is a one-shot job)")
        for mount in svc.get("volumes") or []:
            source = mount.split(":")[0] if isinstance(mount, str) else mount.get("source", "")
            if source and not source.startswith((".", "/", "~")) and isinstance(mount, str):
                check(source in volumes, f"{name}: named volume {source} is declared")
        for net in (svc.get("networks") or []):
            check(net in networks, f"{name}: network {net} is declared")
        hc = svc.get("healthcheck")
        if hc and not hc.get("disable"):
            check("test" in hc, f"{name}: healthcheck has a test")
    return results


def main(argv):
    if not argv:
        print("usage: compose_lint.py compose.yaml [--expect-services a,b,c]")
        return 2
    expected = []
    if "--expect-services" in argv:
        expected = argv[argv.index("--expect-services") + 1].split(",")
    results = lint(argv[0], expected)
    for ok, message in results:
        print(("PASS " if ok else "FAIL ") + message)
    return 0 if all(ok for ok, _ in results) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
