"""Validate written lesson and lab files against the syllabuses and the lesson template.

Usage:
    python 28_Curriculum_Development/_tools/check_lessons.py              # all written lessons
    python 28_Curriculum_Development/_tools/check_lessons.py --course C01 # one course
    python 28_Curriculum_Development/_tools/check_lessons.py --summary    # counts per course only

Checks per lesson file (02_Courses/<folder>/lessons/Lxx_*.md):
  - YAML front matter with id/course/module/title/level/type/status matching syllabus.yaml
  - the 14 template sections, in order
  - a mermaid block for every diagram listed in the syllabus, and a diagrams/<id>_*.mmd source file
  - exercises/Lxx_answers.md, Lxx_hints.md, Lxx_solution.md exist
  - the lab folder labs/LABxx_*/ exists with README.md and a valid lab.yaml (scripts present when automation: full)
  - status is never 'validated'/'ready' without validated_on
"""
import argparse
import glob
import os
import re
import sys

import yaml

CUR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SECTIONS = [
    "Lesson introduction", "Prerequisites", "Learning objectives", "Conceptual explanation",
    "Architecture and working principles", "Real-world engineering examples", "Technical demonstration",
    "Hands-on lab", "Common mistakes and troubleshooting", "Best practices", "Knowledge check",
    "Practical assignment", "Lesson summary", "Further learning",
]
AUTOMATION = {"full", "partial", "manual"}


def load_syllabi(only=None):
    skel = yaml.safe_load(open(os.path.join(CUR, "01_Master_Curriculum", "_data", "courses.yaml"), encoding="utf-8"))
    out = {}
    for c in skel["courses"]:
        if only and c["id"] != only:
            continue
        p = os.path.join(CUR, "02_Courses", c["folder"], "syllabus.yaml")
        if os.path.exists(p):
            out[c["id"]] = (c["folder"], yaml.safe_load(open(p, encoding="utf-8"))["course"])
    return out


def front_matter(text):
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    return (yaml.safe_load(m.group(1)) or {}) if m else None


def check_lesson(folder, lesson, errors, warnings):
    lid = lesson["id"]
    num = lid.split("-L")[1]
    base = os.path.join(CUR, "02_Courses", folder)
    files = glob.glob(os.path.join(base, "lessons", f"L{num}_*.md"))
    if not files:
        return False
    path = files[0]
    w = f"{lid}"
    text = open(path, encoding="utf-8").read().replace("\r\n", "\n")
    fm = front_matter(text)
    if fm is None:
        errors.append(f"[{w}] missing YAML front matter")
        fm = {}
    for k, exp in (("id", lid), ("course", lid[:3]), ("title", lesson["title"]), ("level", lesson["level"]), ("type", lesson["type"])):
        if fm.get(k) != exp:
            errors.append(f"[{w}] front matter {k}={fm.get(k)!r}, syllabus says {exp!r}")
    if fm.get("status") in ("validated", "ready") and not fm.get("validated_on"):
        errors.append(f"[{w}] status {fm.get('status')} without validated_on")
    heads = re.findall(r"^## (\d+)\. (.+)$", text, re.M)
    got = [h[1].strip() for h in heads]
    if got != SECTIONS:
        missing = [s for s in SECTIONS if s not in got]
        errors.append(f"[{w}] sections differ from template" + (f"; missing: {missing}" if missing else f"; found order: {got}"))
    words = len(re.findall(r"\w+", text))
    if words < 2500:
        warnings.append(f"[{w}] only {words} words; lessons are usually 3,000-7,000")
    for d in lesson.get("diagrams") or []:
        if f"%% {d['id']}" not in text:
            errors.append(f"[{w}] no mermaid block for diagram {d['id']}")
        if not glob.glob(os.path.join(base, "diagrams", f"{d['id']}_*.mmd")):
            errors.append(f"[{w}] no source file diagrams/{d['id']}_*.mmd")
    for kind in ("answers", "hints", "solution"):
        if not os.path.exists(os.path.join(base, "exercises", f"L{num}_{kind}.md")):
            errors.append(f"[{w}] missing exercises/L{num}_{kind}.md")
    lab = lesson.get("lab")
    if lab:
        labnum = lab["id"].split("-LAB")[1]
        dirs = glob.glob(os.path.join(base, "labs", f"LAB{labnum}_*"))
        if not dirs:
            errors.append(f"[{w}] missing lab folder labs/LAB{labnum}_*")
        else:
            d = dirs[0]
            if not os.path.exists(os.path.join(d, "README.md")):
                errors.append(f"[{w}] {os.path.basename(d)} has no README.md")
            ly = os.path.join(d, "lab.yaml")
            if not os.path.exists(ly):
                errors.append(f"[{w}] {os.path.basename(d)} has no lab.yaml")
            else:
                meta = yaml.safe_load(open(ly, encoding="utf-8")) or {}
                if meta.get("id") != lab["id"]:
                    errors.append(f"[{w}] lab.yaml id {meta.get('id')!r} != {lab['id']}")
                if meta.get("automation") not in AUTOMATION:
                    errors.append(f"[{w}] lab.yaml automation {meta.get('automation')!r} not in {sorted(AUTOMATION)}")
                if meta.get("automation") != "full" and not meta.get("reason"):
                    errors.append(f"[{w}] lab.yaml needs a reason when automation is not full")
                if meta.get("automation") == "full":
                    for s in ("setup.sh", "solution.sh", "check.sh", "cleanup.sh"):
                        if not os.path.exists(os.path.join(d, s)):
                            errors.append(f"[{w}] automation: full but {s} is missing")
                if bool(meta.get("broken_start")) != bool(lesson.get("troubleshooting_scenario")):
                    warnings.append(f"[{w}] lab.yaml broken_start={meta.get('broken_start')} but syllabus troubleshooting_scenario={lesson.get('troubleshooting_scenario')}")
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--course")
    ap.add_argument("--summary", action="store_true")
    a = ap.parse_args()
    errors, warnings, rows = [], [], []
    for cid, (folder, c) in load_syllabi(a.course).items():
        written = total = 0
        for m in c["modules"]:
            for l in m["lessons"]:
                total += 1
                if check_lesson(folder, l, errors, warnings):
                    written += 1
        rows.append((cid, written, total))
    if a.summary:
        for cid, wr, tot in rows:
            if wr:
                print(f"{cid}: {wr}/{tot} lessons written")
        print(f"total: {sum(r[1] for r in rows)}/{sum(r[2] for r in rows)} lessons written")
        return
    for x in warnings:
        print("WARN ", x)
    for x in errors:
        print("ERROR", x)
    print(f"{sum(r[1] for r in rows)} lesson file(s) checked: {len(errors)} error(s), {len(warnings)} warning(s)")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
