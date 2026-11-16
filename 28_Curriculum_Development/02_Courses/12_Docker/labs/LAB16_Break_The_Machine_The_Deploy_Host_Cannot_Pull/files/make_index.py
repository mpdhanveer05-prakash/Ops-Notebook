#!/usr/bin/env python3
"""Build an OCI image index that lists exactly one manifest for one CPU architecture.

Usage: make_index.py MANIFEST_FILE ARCH > index.json

MANIFEST_FILE holds the raw bytes of an image manifest exactly as the registry served them; its
sha256 and size become the index entry, so the registry accepts the index (the manifest must
already exist in the same repository). Standard library only.
"""
import hashlib
import json
import sys


def build_index(raw: bytes, arch: str) -> dict:
    doc = json.loads(raw)
    media_type = doc.get("mediaType") or "application/vnd.oci.image.manifest.v1+json"
    return {
        "schemaVersion": 2,
        "mediaType": "application/vnd.oci.image.index.v1+json",
        "manifests": [
            {
                "mediaType": media_type,
                "digest": "sha256:" + hashlib.sha256(raw).hexdigest(),
                "size": len(raw),
                "platform": {"architecture": arch, "os": "linux"},
            }
        ],
    }


def main(argv):
    if len(argv) != 3:
        sys.stderr.write(__doc__)
        return 2
    with open(argv[1], "rb") as handle:
        raw = handle.read()
    json.dump(build_index(raw, argv[2]), sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
