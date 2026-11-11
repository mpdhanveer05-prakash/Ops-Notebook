"""Write the `browser:` field from browser_map.py into each lesson of the syllabus.yaml files.

Idempotent: an existing `browser:` block in a lesson is replaced; lessons not in the map lose it.
Usage: python 28_Curriculum_Development/_tools/apply_browser_map.py
"""
import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from browser_map import BROWSER  # noqa: E402

CUR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LESSON = re.compile(r"^(\s*)- id: (C\d\d-L\d\d)\s*$")

applied = set()
for path in sorted(glob.glob(os.path.join(CUR, "02_Courses", "*", "syllabus.yaml"))):
    lines = open(path, encoding="utf-8").read().split("\n")
    out, i = [], 0
    current, field_indent = None, None
    while i < len(lines):
        line = lines[i]
        m = LESSON.match(line)
        if m:
            current, field_indent = m.group(2), m.group(1) + "  "
        # drop an existing browser block belonging to the current lesson
        if current and field_indent is not None and line == f"{field_indent}browser:":
            i += 1
            while i < len(lines) and lines[i].startswith(field_indent + "  "):
                i += 1
            continue
        out.append(line)
        if current and field_indent is not None and re.match(rf"^{re.escape(field_indent)}minutes:\s*\d+", line):
            if current in BROWSER:
                runtime, mode, engine, summary = BROWSER[current]
                out.append(f"{field_indent}browser:")
                out.append(f"{field_indent}  runtime: {runtime}")
                out.append(f"{field_indent}  mode: {mode}")
                if engine:
                    out.append(f"{field_indent}  engine: {engine}")
                out.append(f"{field_indent}  summary: {json.dumps(summary, ensure_ascii=False)}")
                applied.add(current)
        i += 1
    open(path, "w", encoding="utf-8", newline="\n").write("\n".join(out))

missing = sorted(set(BROWSER) - applied)
print(f"browser practice applied to {len(applied)} lessons")
if missing:
    print("NOT FOUND:", missing)
    sys.exit(1)
