#!/usr/bin/env python3
"""Build the static Brewbase menu page into dist/ (stdlib only).

Usage: python3 build.py [OUTDIR]
The build label comes from $GITHUB_SHA when set (GitHub Actions), otherwise from git describe, otherwise 'local'.
"""
import html
import json
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def build_label():
    sha = os.environ.get("GITHUB_SHA")
    if sha:
        return sha[:7]
    try:
        return subprocess.run(["git", "describe", "--tags", "--always"], cwd=ROOT, capture_output=True, text=True,
                              check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "local"


def render(menu):
    lines = []
    for item in menu["items"]:
        try:
            price = "$%.2f" % float(item["price"])
        except KeyError:
            price = "$NaN"  # a missing price still renders: the page builds, and the mistake is visible to customers
        lines.append('<li data-id="%s">%s - %s</li>' % (html.escape(item["id"]), html.escape(item["name"]), price))
    return "\n".join(lines)


def main(out):
    with open(os.path.join(ROOT, "menu.json"), encoding="utf-8") as f:
        menu = json.load(f)
    with open(os.path.join(ROOT, "src", "index.template.html"), encoding="utf-8") as f:
        page = f.read()
    label = build_label()
    page = page.replace("{{ITEMS}}", render(menu)).replace("{{BUILD}}", label)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    shutil.copyfile(os.path.join(ROOT, "menu.json"), os.path.join(out, "menu.json"))
    print("built %s (%d items, build %s)" % (out, len(menu["items"]), label))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "dist"))
