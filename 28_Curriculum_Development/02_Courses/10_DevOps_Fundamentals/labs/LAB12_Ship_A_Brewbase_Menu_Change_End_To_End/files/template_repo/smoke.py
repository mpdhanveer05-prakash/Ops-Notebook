#!/usr/bin/env python3
"""Smoke check for the published Brewbase menu (stdlib only).

Usage: python3 smoke.py DIR_OR_URL     e.g. dist   or   https://OWNER.github.io/REPO/
Fails (exit 1) when the page is missing, lacks an item from menu.json, or shows an item without a valid price.
"""
import json
import re
import sys
import urllib.request


def fetch(base, name):
    if base.startswith("http"):
        url = base.rstrip("/") + "/" + name
        with urllib.request.urlopen(url, timeout=20) as r:
            return r.read().decode("utf-8")
    with open(base + "/" + name, encoding="utf-8") as f:
        return f.read()


def main(base):
    try:
        page = fetch(base, "index.html")
        menu = json.loads(fetch(base, "menu.json"))
    except Exception as exc:  # any failure to read the published site is a smoke failure
        print("SMOKE FAIL cannot read the published site: %s" % exc)
        return 1
    problems = []
    for item in menu["items"]:
        m = re.search(r"<li[^>]*>" + re.escape(item["name"]) + r" - (\S+)</li>", page)
        if not m:
            problems.append("%s not on the page" % item["name"])
        elif not re.fullmatch(r"\$\d+\.\d{2}", m.group(1)):
            problems.append("%s shows price %r" % (item["name"], m.group(1)))
    if problems:
        print("SMOKE FAIL " + "; ".join(problems))
        return 1
    print("SMOKE OK %d items with valid prices" % len(menu["items"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
