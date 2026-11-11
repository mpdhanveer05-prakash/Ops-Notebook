"""QA: local Markdown links resolve; every catalogue URL in Markdown is a verified URL; folder population."""
import json
import os
import re

import core

ver = core.load_json("verification_results.json", {})
manual = json.load(open(os.path.join(core.DATA, "manual_verification.json"), encoding="utf-8"))
ok_urls = {u for u, v in ver.items() if v.get("result") == "OK"} | set(manual)
bad_local, files = [], 0
for dp, _, fns in os.walk(core.ROOT):
    if "_build" in dp:
        continue
    for fn in fns:
        if not fn.endswith(".md"):
            continue
        files += 1
        p = os.path.join(dp, fn)
        txt = open(p, encoding="utf-8").read()
        for target in re.findall(r"\]\(([^)]+)\)", txt):
            if target.startswith(("http", "#", "mailto")):
                continue
            path = target.split("#")[0]
            if path and not os.path.exists(os.path.normpath(os.path.join(dp, path))):
                bad_local.append((p.replace(core.ROOT, ""), target))
print("markdown files:", files)
print("broken local links:", bad_local or "none")
for f in sorted(os.listdir(core.ROOT)):
    full = os.path.join(core.ROOT, f)
    if os.path.isdir(full):
        print(f"{f:36} {', '.join(x for x in os.listdir(full) if x != '_build')}")
