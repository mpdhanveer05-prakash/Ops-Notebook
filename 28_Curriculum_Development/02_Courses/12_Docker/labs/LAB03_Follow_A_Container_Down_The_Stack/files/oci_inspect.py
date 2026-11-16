#!/usr/bin/env python3
"""Walk an OCI image layout (index -> manifest -> config and layers) and verify every blob's SHA-256 and size.

Usage: oci_inspect.py <layout-dir> [--kv]
  default: human-readable tree.   --kv: key=value lines (used by check.sh).
Exit status 1 if any present blob fails verification or the layout has no usable entry point.
Handles OCI manifests and indexes and the older Docker manifest list and manifest v2 media types.
Blobs that are absent (for example other platforms in a docker save export) are reported as missing, not as failures.
Standard library only.
"""
import hashlib
import json
import os
import sys

INDEX_TYPES = {"application/vnd.oci.image.index.v1+json",
               "application/vnd.docker.distribution.manifest.list.v2+json"}
MANIFEST_TYPES = {"application/vnd.oci.image.manifest.v1+json",
                  "application/vnd.docker.distribution.manifest.v2+json"}


class Walker:
    def __init__(self, root):
        self.root = root
        self.ok = self.bad = self.missing = 0
        self.lines = []
        self.manifests = []

    def blob(self, desc, indent, label):
        digest = desc["digest"]
        algo, hexd = digest.split(":", 1)
        path = os.path.join(self.root, "blobs", algo, hexd)
        pad = "  " * indent
        if not os.path.exists(path):
            self.missing += 1
            self.lines.append("%s%s %s (%s bytes) blob not present" % (pad, label, digest, desc.get("size")))
            return None
        data = open(path, "rb").read()
        good = hashlib.new(algo, data).hexdigest() == hexd and len(data) == desc.get("size", len(data))
        if good:
            self.ok += 1
        else:
            self.bad += 1
        self.lines.append("%s%s %s (%d bytes) %s" % (pad, label, digest, len(data), "verified" if good else "DIGEST OR SIZE MISMATCH"))
        return data if good else None

    def walk(self, desc, indent):
        data = self.blob(desc, indent, desc.get("mediaType", "?").rsplit("/", 1)[-1])
        if data is None:
            return
        doc = json.loads(data)
        mt = desc.get("mediaType") or doc.get("mediaType")
        if mt in INDEX_TYPES:
            for m in doc.get("manifests", []):
                plat = m.get("platform", {})
                self.lines.append("  " * (indent + 1) + "platform %s/%s" % (plat.get("os", "?"), plat.get("architecture", "?")))
                self.walk(m, indent + 1)
        elif mt in MANIFEST_TYPES:
            self.manifests.append({"digest": desc["digest"], "mediaType": mt, "config": doc["config"]["digest"],
                                   "layers": [l["digest"] for l in doc.get("layers", [])]})
            self.blob(doc["config"], indent + 1, "config")
            for i, layer in enumerate(doc.get("layers", []), 1):
                self.blob(layer, indent + 1, "layer %d" % i)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    root = sys.argv[1]
    kv = "--kv" in sys.argv[2:]
    idx_path = os.path.join(root, "index.json")
    if not os.path.exists(idx_path):
        print("index.json not found in %s (an older docker save has only manifest.json)" % root, file=sys.stderr)
        sys.exit(1)
    raw = open(idx_path, "rb").read()
    index = json.loads(raw)
    w = Walker(root)
    for m in index.get("manifests", []):
        w.walk(m, 1)
    first = w.manifests[0] if w.manifests else None
    top_type = (index.get("manifests") or [{}])[0].get("mediaType", "none")
    if kv:
        print("index_sha256=sha256:" + hashlib.sha256(raw).hexdigest())
        print("index_first_mediatype=" + top_type)
        print("manifest_count=%d" % len(w.manifests))
        if first:
            print("manifest_digest=" + first["digest"])
            print("manifest_mediatype=" + first["mediaType"])
            print("config_digest=" + first["config"])
            print("layer_count=%d" % len(first["layers"]))
        print("blobs_verified=%d" % w.ok)
        print("blobs_failed=%d" % w.bad)
        print("blobs_missing=%d" % w.missing)
    else:
        print("index.json sha256:" + hashlib.sha256(raw).hexdigest())
        print("\n".join(w.lines))
        print("verified=%d failed=%d missing=%d" % (w.ok, w.bad, w.missing))
    sys.exit(1 if (w.bad or not first) else 0)


if __name__ == "__main__":
    main()
