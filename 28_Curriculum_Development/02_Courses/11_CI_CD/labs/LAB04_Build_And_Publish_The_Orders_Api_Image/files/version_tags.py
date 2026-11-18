#!/usr/bin/env python3
"""Derive image tags from a Git ref, as the C11-L04 pipeline policy describes.

Docker tags may contain letters, digits, underscore, period and hyphen, must not start
with a period or hyphen, and are at most 128 characters. A semantic version may contain "+"
(build metadata), which is NOT allowed in a tag, so this policy turns "+" into "-".
Standard library only. Run: python3 version_tags.py
"""
import re

SEMVER = re.compile(
    r"^v?(?P<major>0|[1-9]\d*)\.(?P<minor>0|[1-9]\d*)\.(?P<patch>0|[1-9]\d*)"
    r"(?:-(?P<pre>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?"
    r"(?:\+(?P<build>[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$"
)
TAG_OK = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$")


def image_tags(ref, sha):
    """Return the list of image tags for a push of `ref` (e.g. refs/tags/v1.4.0 or refs/heads/main)."""
    short = f"sha-{sha[:7]}"
    if ref.startswith("refs/tags/"):
        m = SEMVER.match(ref.removeprefix("refs/tags/"))
        if not m:
            raise ValueError(f"tag {ref!r} is not a semantic version")
        version = f"{m['major']}.{m['minor']}.{m['patch']}"
        if m["pre"]:
            # a pre-release gets only its exact version, never the moving 1.4 or 1 tags
            return [f"{version}-{m['pre']}", short]
        return [version, f"{m['major']}.{m['minor']}", m["major"], short]
    if ref == "refs/heads/main":
        return [short, "main"]
    return [short]


if __name__ == "__main__":
    sha = "3f9c2ab41d0e5f6a7b8c9d0e1f2a3b4c5d6e7f80"
    for ref in ("refs/heads/main", "refs/tags/v1.4.0", "refs/tags/v2.0.0-rc.1", "refs/heads/feature/x"):
        tags = image_tags(ref, sha)
        assert all(TAG_OK.match(t) for t in tags), tags
        print(f"{ref:24} -> {', '.join(tags)}")
    print("'+' in a version:", SEMVER.match("1.4.0+3f9c2ab").group("build"), "(valid semver, invalid as a Docker tag)")
    print("is 'latest' ever produced?", any("latest" in image_tags(r, sha) for r in ("refs/heads/main", "refs/tags/v1.4.0")))
