#!/usr/bin/env python3
"""Normalise Docker image references: registry|repository|tag|digest (offline, standard library only).

Usage:
  imageref.py REF                 print the normalised form of one reference
  imageref.py --file refs.txt --kv   print ref_N=normalised for lines of the form 'N reference'
  imageref.py --selftest          run the built-in tests
Rules (as applied by the Docker CLI): the first path component is a registry host if it contains '.' or ':' or is
'localhost', otherwise the registry is docker.io; a single-component docker.io name gets the library/ namespace;
with no tag and no digest the tag is 'latest'; when a digest is present it decides what is pulled (the tag is kept as text).
"""
import re
import sys

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$")


def normalize(ref):
    ref = ref.strip()
    digest = ""
    if "@" in ref:
        ref, digest = ref.split("@", 1)
        if not DIGEST_RE.match(digest):
            raise ValueError("invalid digest: " + digest)
    name, tag = ref, ""
    colon, slash = ref.rfind(":"), ref.rfind("/")
    if colon > slash:
        name, tag = ref[:colon], ref[colon + 1:]
        if not TAG_RE.match(tag):
            raise ValueError("invalid tag: " + tag)
    parts = name.split("/")
    if len(parts) > 1 and ("." in parts[0] or ":" in parts[0] or parts[0] == "localhost"):
        registry, repo = parts[0], "/".join(parts[1:])
    else:
        registry, repo = "docker.io", name
    if registry == "docker.io" and "/" not in repo:
        repo = "library/" + repo
    for comp in repo.split("/"):
        if not re.match(r"^[a-z0-9]+([._-][a-z0-9]+)*$", comp):
            raise ValueError("invalid repository path component: " + repr(comp))
    if not tag and not digest:
        tag = "latest"
    return registry, repo, tag, digest


def fmt(ref):
    return "|".join(normalize(ref))


def selftest():
    d = "sha256:" + "0" * 64
    cases = {
        "nginx": "docker.io|library/nginx|latest|",
        "nginx:1.27": "docker.io|library/nginx|1.27|",
        "grafana/grafana": "docker.io|grafana/grafana|latest|",
        "ghcr.io/acme/orders:v3": "ghcr.io|acme/orders|v3|",
        "localhost:5000/team/api:dev": "localhost:5000|team/api|dev|",
        "registry.example.com:8443/a/b/c@" + d: "registry.example.com:8443|a/b/c||" + d,
        "postgres:18@" + d: "docker.io|library/postgres|18|" + d,
        "alpine@" + d: "docker.io|library/alpine||" + d,
        "docker.io/library/busybox": "docker.io|library/busybox|latest|",
        "myhost/app": "docker.io|myhost/app|latest|",
    }
    bad = 0
    for ref, want in cases.items():
        got = fmt(ref)
        if got != want:
            bad += 1
            print("FAIL %s -> %s (wanted %s)" % (ref, got, want))
    for ref in ("nginx@sha256:abc", "Nginx", "a:b:c"):
        try:
            fmt(ref)
            bad += 1
            print("FAIL %s should be rejected" % ref)
        except ValueError:
            pass
    print("selftest: %d failure(s)" % bad)
    return 1 if bad else 0


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "--selftest":
        sys.exit(selftest())
    if len(sys.argv) >= 4 and sys.argv[1] == "--file":
        for line in open(sys.argv[2], encoding="utf-8"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            n, ref = line.split(None, 1)
            print("ref_%s=%s" % (n, fmt(ref)))
        return
    if len(sys.argv) == 2:
        print(fmt(sys.argv[1]))
        return
    print(__doc__)
    sys.exit(2)


if __name__ == "__main__":
    main()
