#!/usr/bin/env python3
"""C06-LAB16: check a bumped repository. Usage: python3 verify.py REPO_DIR ORIGINAL_REPO_DIR TAG
Prints PASS/FAIL lines; exit status = number of failures."""
import glob
import os
import sys

import yaml

repo, orig, tag = sys.argv[1], sys.argv[2], sys.argv[3]
fails = 0


def check(ok, msg):
    global fails
    print(("PASS " if ok else "FAIL ") + msg)
    fails += not ok


def load(rel):
    with open(os.path.join(repo, rel), encoding="utf-8") as f:
        return list(yaml.safe_load_all(f))


def text(rel, base=None):
    with open(os.path.join(base or repo, rel), encoding="utf-8") as f:
        return f.read()


new = f"brewbase/orders-api:{tag}"
c = load("compose.yaml")[0]
check(c["services"]["orders"]["image"] == new, f"compose.yaml: orders image is {new}")
check(c["services"]["orders"]["environment"]["RELEASE_NOTE"].startswith("brewbase/orders-api:1.4.2 "),
      "compose.yaml: RELEASE_NOTE (not an image key) is unchanged")
check(c["services"]["db"]["image"] == "postgres:16" and c["services"]["menu"]["image"] == "brewbase/menu-api:2.0.1",
      "compose.yaml: other services' images are unchanged")
p = load("compose.prod.yaml")[0]
check("version" not in c and "version" not in p, "compose files: obsolete top-level 'version' key removed")
check(p["services"]["orders"]["image"] == new and p["services"]["orders"]["deploy"]["replicas"] == 3,
      "compose.prod.yaml: image bumped, deploy settings kept")

docs = load("k8s/orders.yaml")
check(len(docs) == 2 and docs[1]["kind"] == "Service", "k8s/orders.yaml: still two documents, Service intact")
spec = docs[0]["spec"]["template"]["spec"]
check(spec["initContainers"][0]["image"] == new and spec["containers"][0]["image"] == new,
      "k8s/orders.yaml: init container and main container bumped")
check(spec["containers"][1]["image"] == "brewbase/shipper:2.0", "k8s/orders.yaml: sidecar image unchanged")
check(text("k8s/menu.yaml") == text("k8s/menu.yaml", orig), "k8s/menu.yaml: byte-identical (nothing to change)")

uses = {}
for wf in ("ci.yml", "release.yml"):
    job = next(iter(load(f".github/workflows/{wf}")[0]["jobs"].values()))   # each workflow has one job
    for step in job["steps"]:
        if "uses" in step:
            uses.setdefault(wf, []).append(step["uses"])
check(uses.get("ci.yml") == ["actions/checkout@v5", "actions/setup-node@v5", "actions/upload-artifact@v5"],
      f"ci.yml: actions moved to current majors ({uses.get('ci.yml')})")
check(uses.get("release.yml") == ["actions/checkout@v5", "actions/setup-python@v6", "docker/build-push-action@v6"],
      f"release.yml: mapped actions moved, third-party action untouched ({uses.get('release.yml')})")

for rel, comment in [("compose.yaml", "# database: keep at 16 until the migration"),
                     ("compose.yaml", "# informational only"),
                     ("compose.prod.yaml", "# pinned by the release script"),
                     ("k8s/orders.yaml", "# sidecar has its own release cycle"),
                     (".github/workflows/ci.yml", "# run the unit tests"),
                     (".github/workflows/release.yml", "# third-party action")]:
    check(comment in text(rel), f"{rel}: comment '{comment}' survived")

leftover = [f for f in glob.glob(os.path.join(repo, "**", "*"), recursive=True) if f.endswith((".bak", ".tmp"))]
check(not leftover, "no backup or temporary files left in the repository")
sys.exit(fails)
