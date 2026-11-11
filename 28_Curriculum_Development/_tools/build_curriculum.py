"""Validate course syllabuses and generate derived curriculum files.

Usage (from the repository root or anywhere):
    python 28_Curriculum_Development/_tools/build_curriculum.py --check              # validate everything present
    python 28_Curriculum_Development/_tools/build_curriculum.py --check --course C15 # validate one course
    python 28_Curriculum_Development/_tools/build_curriculum.py                      # validate + generate

Sources of truth:
    01_Master_Curriculum/_data/courses.yaml        course skeleton, paths, projects
    02_Courses/<folder>/syllabus.yaml              per-course design
    ../site/src/data/resources.json                research resources (further reading keys)
    ../00_Master_Research/_build/deprecations.json DEP ids

Generated (do not edit by hand):
    02_Courses/<folder>/Course_Syllabus.md, Learning_Objectives.md, Further_Reading.md
    01_Master_Curriculum/Complete_Course_Catalogue.md, Course_Dependencies.md, Curriculum_Mapping.xlsx
    03_Practical_Labs/Lab_Index.md, 05_Original_Diagrams/Diagram_Index.md, 06_Assessments/Skill_Validation_Index.md
    01_Master_Curriculum/_data/curriculum.json      (everything combined, for the website later)
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from collections import Counter, defaultdict

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
CUR = os.path.dirname(HERE)                       # 28_Curriculum_Development
ROOT = os.path.dirname(CUR)                       # DevOps
COURSES_YAML = os.path.join(CUR, "01_Master_Curriculum", "_data", "courses.yaml")
RESOURCES = os.path.join(ROOT, "site", "src", "data", "resources.json")
DEPRECATIONS = os.path.join(ROOT, "00_Master_Research", "_build", "deprecations.json")

LEVELS = ["foundation", "beginner", "intermediate", "advanced", "specialist"]
COMPETENCY = ["beginner", "junior", "intermediate", "senior", "specialist"]
TYPES = ["concept", "hands-on", "mixed"]
TIERS = ["browser", "local", "local-vm", "local-containers", "local-k8s", "saas-free", "cloud-free", "cloud-paid"]
BROWSER_RUNTIMES = ["linux", "linux-net", "python", "sql", "simulation", "checker", "drill"]
DIAGRAM_KINDS = ["flow", "architecture", "sequence", "state", "topology", "concept"]
WEAK_VERBS = re.compile(r"^\s*(understand|learn|know|be aware|appreciate|get familiar|become familiar)\b", re.I)
TODAY = "2026-11-11"


def load_yaml(path):
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


class Report:
    def __init__(self):
        self.errors: list[str] = []
        self.warnings: list[str] = []

    def err(self, where, msg):
        self.errors.append(f"[{where}] {msg}")

    def warn(self, where, msg):
        self.warnings.append(f"[{where}] {msg}")


def load_context():
    skel = load_yaml(COURSES_YAML)
    courses = {c["id"]: c for c in skel["courses"]}
    resources = {r["key"]: r for r in json.load(open(RESOURCES, encoding="utf-8"))}
    deps = {d["id"]: d for d in json.load(open(DEPRECATIONS, encoding="utf-8"))["changes"]}
    projects = {p["id"]: p for p in skel["projects"]}
    return skel, courses, resources, deps, projects


def course_dir(c):
    return os.path.join(CUR, "02_Courses", c["folder"])


def load_syllabi(courses, only=None):
    out = {}
    for cid, c in courses.items():
        if only and cid != only:
            continue
        p = os.path.join(course_dir(c), "syllabus.yaml")
        if os.path.exists(p):
            try:
                out[cid] = load_yaml(p)
            except yaml.YAMLError as e:
                out[cid] = {"__yaml_error__": str(e)}
    return out


def iter_lessons(s):
    for m in s.get("course", {}).get("modules", []) or []:
        for l in m.get("lessons", []) or []:
            yield m, l


def validate(skel, courses, resources, deps, projects, syllabi, rep: Report, full: bool):
    all_lesson_ids = {}
    for cid, s in syllabi.items():
        if "__yaml_error__" in s:
            rep.err(cid, f"YAML parse error: {s['__yaml_error__']}")
            continue
        for _, l in iter_lessons(s):
            if l.get("id"):
                all_lesson_ids[l["id"]] = cid

    for cid, s in syllabi.items():
        if "__yaml_error__" in s:
            continue
        c = s.get("course")
        if not isinstance(c, dict):
            rep.err(cid, "missing top-level 'course' mapping")
            continue
        w = cid
        if c.get("id") != cid:
            rep.err(w, f"course.id is {c.get('id')!r}, expected {cid}")
        for k in ["title", "status", "entry_level", "exit_level", "estimated_hours", "summary", "audience", "outcomes",
                  "prerequisites", "environment", "modules", "assessments", "further_reading"]:
            if k not in c or c[k] in (None, "", []):
                rep.err(w, f"missing or empty course.{k}")
        if c.get("status") not in ("draft", "reviewed", "validated", "ready", "planned"):
            rep.err(w, f"invalid status {c.get('status')!r}")
        for k in ("entry_level", "exit_level"):
            if c.get(k) and c[k] not in LEVELS:
                rep.err(w, f"{k} {c[k]!r} not in {LEVELS}")
        outs = c.get("outcomes") or []
        if outs and not (5 <= len(outs) <= 14):
            rep.warn(w, f"{len(outs)} course outcomes (expected 6-12)")
        for o in outs:
            if not isinstance(o, dict) or not o.get("text"):
                rep.err(w, f"outcome without text: {o}")
                continue
            if o.get("level") not in COMPETENCY:
                rep.err(w, f"outcome {o.get('id')} level {o.get('level')!r} not in {COMPETENCY}")
            if WEAK_VERBS.search(o["text"]):
                rep.warn(w, f"outcome {o.get('id')} uses a non-measurable verb: {o['text'][:60]}")

        mod_ids, seen_lessons, lab_ids, diag_ids = set(), [], set(), set()
        tiers_used = set()
        for mi, m in enumerate(c.get("modules") or [], 1):
            mid = m.get("id")
            if mid != f"{cid}-M{mi}":
                rep.err(w, f"module #{mi} id {mid!r}, expected {cid}-M{mi}")
            mod_ids.add(mid)
            if not m.get("title"):
                rep.err(w, f"{mid} missing title")
            if not m.get("lessons"):
                rep.err(w, f"{mid} has no lessons")
        expected_n = 1
        for m, l in iter_lessons(s):
            lid = l.get("id", "?")
            lw = f"{w} {lid}"
            exp = f"{cid}-L{expected_n:02d}"
            if lid != exp:
                rep.err(lw, f"lesson id should be {exp} (sequential through the course)")
            expected_n += 1
            for k in ["title", "level", "type", "minutes", "objectives", "topics"]:
                if not l.get(k):
                    rep.err(lw, f"missing {k}")
            if l.get("level") and l["level"] not in LEVELS:
                rep.err(lw, f"level {l['level']!r} not in {LEVELS}")
            if l.get("type") and l["type"] not in TYPES:
                rep.err(lw, f"type {l['type']!r} not in {TYPES}")
            mins = l.get("minutes") or 0
            if mins and not (30 <= mins <= 300):
                rep.warn(lw, f"{mins} minutes is outside the usual 60-180 range")
            for field in ("objectives", "topics"):
                for item in l.get(field) or []:
                    if not isinstance(item, str):
                        rep.err(lw, f"{field} item is not plain text (quote it if it contains ': '): {item!r}"[:160])
            objs = l.get("objectives") or []
            if objs and not (2 <= len(objs) <= 7):
                rep.warn(lw, f"{len(objs)} objectives (expected 3-6)")
            for o in objs:
                if WEAK_VERBS.search(str(o)):
                    rep.warn(lw, f"non-measurable objective: {str(o)[:60]}")
            if l.get("topics") and len(l["topics"]) < 4:
                rep.warn(lw, f"only {len(l['topics'])} topics; is the lesson specific enough?")
            for p in l.get("prerequisites") or []:
                p = str(p)
                if re.fullmatch(r"C\d{2}", p):
                    if p not in courses:
                        rep.err(lw, f"prerequisite course {p} unknown")
                elif re.fullmatch(r"C\d{2}-L\d{2}", p):
                    pc = p[:3]
                    if pc == cid:
                        if p >= lid:
                            rep.err(lw, f"prerequisite {p} is not earlier in the course")
                        elif p not in all_lesson_ids:
                            rep.err(lw, f"prerequisite {p} does not exist")
                    elif full and pc in syllabi and p not in all_lesson_ids:
                        rep.err(lw, f"prerequisite {p} does not exist in {pc}'s syllabus")
                    elif pc not in courses:
                        rep.err(lw, f"prerequisite {p} refers to unknown course")
                else:
                    rep.err(lw, f"prerequisite {p!r} is not a course or lesson ID")
            for p in l.get("owner_links") or []:
                if not re.fullmatch(r"C\d{2}(-L\d{2})?", str(p)):
                    rep.err(lw, f"owner_link {p!r} is not a course or lesson ID")
                elif full and str(p)[:3] in syllabi and "-L" in str(p) and p not in all_lesson_ids:
                    rep.err(lw, f"owner_link {p} does not exist")
            lab = l.get("lab")
            if lab:
                if not isinstance(lab, dict):
                    rep.err(lw, "lab must be a mapping or null")
                else:
                    if not re.fullmatch(rf"{cid}-LAB\d{{2}}[a-z]?", str(lab.get("id", ""))):
                        rep.err(lw, f"lab id {lab.get('id')!r} should look like {cid}-LABnn")
                    if lab.get("id") in lab_ids:
                        rep.err(lw, f"duplicate lab id {lab.get('id')}")
                    lab_ids.add(lab.get("id"))
                    if lab.get("tier") not in TIERS:
                        rep.err(lw, f"lab tier {lab.get('tier')!r} not in {TIERS}")
                    tiers_used.add(lab.get("tier"))
                    for k in ("title", "cost", "summary"):
                        if not lab.get(k):
                            rep.err(lw, f"lab missing {k}")
                    if lab.get("tier") in ("cloud-free", "cloud-paid") and str(lab.get("cost", "")).strip().lower() == "free":
                        rep.warn(lw, "cloud lab says cost 'Free'; state free-tier limits and what happens if not cleaned up")
            for d in l.get("diagrams") or []:
                if not isinstance(d, dict) or not re.fullmatch(rf"{cid}-D\d{{2}}", str(d.get("id", ""))):
                    rep.err(lw, f"diagram {d} should be {{id: {cid}-Dnn, title, kind}}")
                    continue
                if d.get("kind") and d["kind"] not in DIAGRAM_KINDS:
                    rep.err(lw, f"diagram kind {d['kind']!r} not in {DIAGRAM_KINDS}")
                diag_ids.add(d["id"])
            for dep in l.get("deprecations") or []:
                if dep not in deps:
                    rep.err(lw, f"unknown deprecation id {dep}")
            b = l.get("browser")
            if b is not None:
                if not isinstance(b, dict):
                    rep.err(lw, "browser must be a mapping")
                else:
                    if b.get("runtime") not in BROWSER_RUNTIMES:
                        rep.err(lw, f"browser runtime {b.get('runtime')!r} not in {BROWSER_RUNTIMES}")
                    if b.get("mode") not in ("full", "practice"):
                        rep.err(lw, f"browser mode {b.get('mode')!r} not in ['full', 'practice']")
                    if b.get("engine") and not re.fullmatch(r"(SIM|DRILL|CHK)-[A-Z0-9]+", str(b["engine"])):
                        rep.err(lw, f"browser engine {b['engine']!r} should look like SIM-NET, DRILL-SUBNET or CHK-YAML")
                    if b.get("runtime") in ("simulation", "drill", "checker") and not b.get("engine"):
                        rep.err(lw, "simulation/drill/checker browser practice needs an engine id")
                    if not isinstance(b.get("summary"), str) or not b.get("summary"):
                        rep.err(lw, "browser summary missing")
            seen_lessons.append(lid)

        a = c.get("assessments") or {}
        svs = a.get("skill_validations") or []
        if not svs:
            rep.err(w, "no skill_validations")
        for sv in svs:
            if not re.fullmatch(rf"{cid}-SV\d+", str(sv.get("id", ""))):
                rep.err(w, f"skill validation id {sv.get('id')!r} should be {cid}-SVn")
            if sv.get("level") not in COMPETENCY:
                rep.err(w, f"{sv.get('id')} level {sv.get('level')!r} not in {COMPETENCY}")
            for k in ("title", "format", "task", "pass_criteria"):
                if not sv.get(k):
                    rep.err(w, f"{sv.get('id')} missing {k}")
        for p in c.get("projects") or []:
            if p not in projects:
                rep.err(w, f"unknown project {p}")
        fr = c.get("further_reading") or []
        for k in fr:
            if k not in resources:
                rep.err(w, f"further_reading key {k!r} not in resources.json")
        if fr and len(fr) < 3:
            rep.warn(w, f"only {len(fr)} further-reading keys")
        for dep in c.get("deprecations") or []:
            if dep not in deps:
                rep.err(w, f"unknown deprecation id {dep}")
        env = c.get("environment") or {}
        for t in env.get("tiers") or []:
            if t not in TIERS:
                rep.err(w, f"environment tier {t!r} not in {TIERS}")
        # authored companion files
        d = course_dir(courses[cid])
        for f in ("README.md", "Course_Overview.md", "Prerequisites.md"):
            if not os.path.exists(os.path.join(d, f)):
                rep.err(w, f"missing {f}")
        for sub in ("lessons", "labs", "exercises", "assessments", "diagrams"):
            if not os.path.isdir(os.path.join(d, sub)):
                rep.warn(w, f"missing folder {sub}/")

    if full:
        missing = [cid for cid in courses if cid not in syllabi]
        for cid in missing:
            rep.warn(cid, "no syllabus.yaml yet")
    return all_lesson_ids


# ---------------------------------------------------------------- generation

def md_escape(s):
    return str(s).replace("|", "\\|").replace("\n", " ").strip()


def gen_note():
    return f"<!-- Generated by _tools/build_curriculum.py from syllabus.yaml. Do not edit by hand. -->\n"


def lesson_count(s):
    return sum(1 for _ in iter_lessons(s))


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def gen_course_files(cid, cmeta, s, resources, deps, projects):
    c = s["course"]
    d = course_dir(cmeta)
    title = c["title"]
    # Course_Syllabus.md
    t = gen_note() + f"# {cid} {title}: Syllabus\n\n"
    t += f"> Status: **{c['status']}** · Version {c.get('version', '0.1')} · Updated {c.get('last_updated', TODAY)} · "
    t += f"Level: {c['entry_level']} → {c['exit_level']} · Estimated {c['estimated_hours']} hours · {lesson_count(s)} lessons\n\n"
    t += f"{c['summary'].strip()}\n\n"
    pre = c.get("prerequisites") or {}
    t += "**Required before starting:** " + (", ".join(pre.get("required") or []) or "none") + "  \n"
    t += "**Recommended:** " + (", ".join(pre.get("recommended") or []) or "none") + "  \n"
    env = c.get("environment") or {}
    t += f"**Environment:** {env.get('baseline', '')}  \n**Cost:** {env.get('total_cost', '')}\n\n"
    t += "## Modules at a glance\n\n| Module | Title | Lessons | Hours |\n|---|---|---|---|\n"
    for m in c["modules"]:
        mins = sum(l.get("minutes") or 0 for l in m["lessons"])
        t += f"| {m['id']} | {md_escape(m['title'])} | {len(m['lessons'])} | {mins / 60:.1f} |\n"
    for m in c["modules"]:
        t += f"\n## {m['id']} {m['title']}\n\n{(m.get('summary') or '').strip()}\n\n"
        for l in m["lessons"]:
            t += f"### {l['id']} {l['title']}\n\n"
            t += f"*{l['level'].capitalize()} · {l['type']} · ~{l['minutes']} min*"
            if l.get("prerequisites"):
                t += f" · *Prerequisites: {', '.join(map(str, l['prerequisites']))}*"
            t += "\n\n**Objectives**\n\n" + "\n".join(f"- {o}" for o in l["objectives"]) + "\n\n"
            t += "**Topics:** " + "; ".join(map(str, l["topics"])) + "\n\n"
            lab = l.get("lab")
            if lab:
                tag = " · 🔧 starts from a broken environment" if l.get("troubleshooting_scenario") else ""
                t += f"**Lab {lab['id']}: {lab['title']}** ({lab['tier']}, {lab['cost']}{tag})  \n{str(lab['summary']).strip()}\n\n"
            b = l.get("browser")
            if b:
                kind = "complete the lab in the browser" if b["mode"] == "full" else "practice in the browser; the full lab runs locally"
                eng = f", {b['engine']}" if b.get("engine") else ""
                t += f"**In the browser** ({b['runtime']}{eng}: {kind}): {b['summary']}\n\n"
            if l.get("diagrams"):
                t += "**Diagrams:** " + "; ".join(f"{x['id']} {x.get('title', '')}" for x in l["diagrams"]) + "\n\n"
            if l.get("owner_links"):
                t += "**Refreshes (taught elsewhere):** " + ", ".join(map(str, l["owner_links"])) + "\n\n"
            if l.get("deprecations"):
                t += "**What changed:** " + "; ".join(f"{x} {deps[x]['technology']} ({deps[x]['status']})" for x in l["deprecations"] if x in deps) + "\n\n"
    a = c.get("assessments") or {}
    t += "## Assessment\n\n" + str(a.get("knowledge", "")).strip() + "\n\n"
    t += "| ID | Skill validation | Level | Format |\n|---|---|---|---|\n"
    for sv in a.get("skill_validations") or []:
        t += f"| {sv['id']} | {md_escape(sv['title'])} | {sv['level']} | {md_escape(sv['format'])} |\n"
    for sv in a.get("skill_validations") or []:
        t += f"\n### {sv['id']} {sv['title']}\n\n{str(sv['task']).strip()}\n\n**Pass criteria**\n\n" + "\n".join(f"- {p}" for p in sv["pass_criteria"]) + "\n"
    if a.get("final"):
        t += f"\n**Final assessment:** {str(a['final']).strip()}\n"
    if c.get("projects"):
        t += "\n## Projects\n\n" + "\n".join(f"- **{p}** {projects[p]['title']} ({projects[p]['level']})" for p in c["projects"] if p in projects) + "\n"
    if c.get("open_questions"):
        t += "\n## Open questions\n\n" + "\n".join(f"- {q}" for q in c["open_questions"]) + "\n"
    write(os.path.join(d, "Course_Syllabus.md"), t)

    # Learning_Objectives.md
    t = gen_note() + f"# {cid} {title}: Learning Objectives\n\n"
    t += "## Course outcomes\n\n| ID | Outcome | Competency level |\n|---|---|---|\n"
    for o in c["outcomes"]:
        t += f"| {o.get('id', '')} | {md_escape(o['text'])} | {o['level']} |\n"
    t += "\n## Objectives by module and lesson\n"
    for m in c["modules"]:
        t += f"\n### {m['id']} {m['title']}\n"
        for l in m["lessons"]:
            t += f"\n**{l['id']} {l['title']}** ({l['level']})\n\n" + "\n".join(f"- {o}" for o in l["objectives"]) + "\n"
    t += "\n## How objectives are assessed\n\n"
    t += "- Lesson objectives: the lesson's knowledge check (§11) and practical assignment (§12).\n"
    t += "- Course outcomes: the skill validations below, checked in a working environment.\n\n"
    for sv in (c.get("assessments") or {}).get("skill_validations") or []:
        t += f"- **{sv['id']}** {sv['title']} ({sv['level']})\n"
    write(os.path.join(d, "Learning_Objectives.md"), t)

    # Further_Reading.md
    t = gen_note() + f"# {cid} {title}: Further Reading\n\n"
    t += ("> Optional. These verified external resources go deeper than our lessons. You do **not** need them to follow the course, "
          "and our lessons are written independently of them. Links were checked on the date shown; re-check before relying on prices or free tiers.\n\n")
    t += "| Resource | Publisher | Type | Level | Cost | Why read it | Verified |\n|---|---|---|---|---|---|---|\n"
    for k in c.get("further_reading") or []:
        r = resources.get(k)
        if not r:
            continue
        t += (f"| [{md_escape(r['name'])}]({r['url']}) | {md_escape(r['publisher'])} | {md_escape(r['type'])} | {md_escape(r['level'])} | "
              f"{md_escape(r['cost'])} | {md_escape(r['why'])} | {r['verifiedDate']} |\n")
    if c.get("deprecations"):
        t += "\n## Reading older tutorials? What changed\n\n"
        for x in c["deprecations"]:
            dd = deps.get(x)
            if dd:
                t += f"- **{md_escape(dd['technology'])}** ({dd['status']}): {md_escape(dd.get('replacement_or_action') or dd.get('change'))}\n"
    write(os.path.join(d, "Further_Reading.md"), t)


def topo_order(courses):
    order, seen = [], set()

    def visit(cid, stack=()):
        if cid in seen:
            return
        if cid in stack:
            raise ValueError(f"cycle in course prerequisites: {' -> '.join(stack + (cid,))}")
        for p in courses[cid].get("requires", []) + courses[cid].get("requires_one_of", [])[:1]:
            visit(p, stack + (cid,))
        seen.add(cid)
        order.append(cid)

    for cid in sorted(courses):
        visit(cid)
    return order


def gen_master(skel, courses, syllabi, projects, deps):
    paths = skel["paths"]
    mc = os.path.join(CUR, "01_Master_Curriculum")
    parts = skel["parts"]

    # Complete_Course_Catalogue.md
    tot_l = sum(lesson_count(s) for s in syllabi.values() if "course" in s)
    tot_h = sum((s["course"].get("estimated_hours") or 0) for s in syllabi.values() if "course" in s)
    t = gen_note().replace("syllabus.yaml", "courses.yaml and syllabus.yaml files")
    t += "# Complete Course Catalogue\n\n"
    t += f"> {len(courses)} courses · {len(syllabi)} syllabuses written · {tot_l} lessons designed · ~{tot_h} study hours (excluding projects) · status: draft\n\n"
    t += "Path roles: **C** core · **1** one of the first-cloud choice (AWS default) · **R** recommended · **·** optional\n\n"
    abbrev = {"core": "C", "choice": "1", "recommended": "R", "optional": "·"}
    t += "| Course | Title | Part | Level | Lessons | Hours | Requires | " + " | ".join(paths.values()) + " |\n"
    t += "|---|---|---|---|---|---|---|" + "---|" * len(paths) + "\n"
    for cid, c in courses.items():
        s = syllabi.get(cid, {}).get("course", {})
        lv = f"{s.get('entry_level', c['entry_level'])} → {s.get('exit_level', '?')}" if s else c["entry_level"]
        req = ", ".join(c.get("requires", []))
        if c.get("requires_one_of"):
            req += (", " if req else "") + "one of " + "/".join(c["requires_one_of"])
        t += (f"| {cid} | [{c['title']}](../02_Courses/{c['folder']}/README.md) | {c['part']} | {lv} | {lesson_count(syllabi[cid]) if s else '–'} | "
              f"{s.get('estimated_hours', '–') if s else '–'} | {req or '–'} | " + " | ".join(abbrev[c['paths'][p]] for p in paths) + " |\n")
    for part, pname in parts.items():
        t += f"\n## Part {part}: {pname}\n"
        for cid, c in courses.items():
            if c["part"] != part:
                continue
            s = syllabi.get(cid, {}).get("course")
            t += f"\n### {cid} {c['title']}\n\n"
            t += (s["summary"].strip() if s else " ".join(c["scope"].split())) + "\n\n"
            if s:
                t += "| Module | Lessons |\n|---|---|\n"
                for m in s["modules"]:
                    t += f"| {m['id']} {md_escape(m['title'])} | " + "; ".join(f"{l['id'][-3:]} {md_escape(l['title'])}" for l in m["lessons"]) + " |\n"
            else:
                t += "*Syllabus not written yet.*\n"
    write(os.path.join(mc, "Complete_Course_Catalogue.md"), t)

    # Course_Dependencies.md
    order = topo_order(courses)
    t = gen_note().replace("syllabus.yaml", "courses.yaml") + "# Course Dependencies\n\n"
    t += "Solid arrows: required. Dashed: recommended. Choice: C20 and C27 need one of C17/C18/C19.\n\n```mermaid\nflowchart TD\n"
    for cid, c in courses.items():
        t += f'  {cid}["{cid} {c["title"].replace(chr(34), "")}"]\n'
    for cid, c in courses.items():
        for p in c.get("requires", []):
            t += f"  {p} --> {cid}\n"
        for p in c.get("requires_one_of", []):
            t += f"  {p} -. one of .-> {cid}\n"
        for p in c.get("recommends", []):
            t += f"  {p} -.-> {cid}\n"
    t += "```\n\n## A valid study order (prerequisites first)\n\n" + " → ".join(order) + "\n\n"
    t += "## Prerequisite table\n\n| Course | Requires | Recommended | Unlocks |\n|---|---|---|---|\n"
    unlocks = defaultdict(list)
    for cid, c in courses.items():
        for p in c.get("requires", []) + c.get("requires_one_of", []):
            unlocks[p].append(cid)
    for cid, c in courses.items():
        req = ", ".join(c.get("requires", [])) + ((" + one of " + "/".join(c["requires_one_of"])) if c.get("requires_one_of") else "")
        t += f"| {cid} {c['title']} | {req or '–'} | {', '.join(c.get('recommends', [])) or '–'} | {', '.join(unlocks[cid]) or '–'} |\n"
    # cross-course lesson-level links
    cross = defaultdict(set)
    for cid, s in syllabi.items():
        if "course" not in s:
            continue
        for _, l in iter_lessons(s):
            for p in (l.get("prerequisites") or []) + (l.get("owner_links") or []):
                p = str(p)
                if p[:3] != cid and p[:3] in courses:
                    cross[(cid, p[:3])].add(p)
    if cross:
        t += "\n## Lesson-level links between courses\n\n| From course | Depends on course | Lessons referenced |\n|---|---|---|\n"
        for (a, b), ids in sorted(cross.items()):
            t += f"| {a} | {b} | {', '.join(sorted(ids))} |\n"
    write(os.path.join(mc, "Course_Dependencies.md"), t)

    # Indexes
    labs, diagrams, svs = [], [], []
    for cid, s in syllabi.items():
        if "course" not in s:
            continue
        for m, l in iter_lessons(s):
            if l.get("lab"):
                labs.append((cid, l, l["lab"]))
            for dgm in l.get("diagrams") or []:
                diagrams.append((cid, l, dgm))
        for sv in (s["course"].get("assessments") or {}).get("skill_validations") or []:
            svs.append((cid, sv))
    t = gen_note() + "# Practical Lab Index\n\n"
    tiers = Counter(lab["tier"] for _, _, lab in labs)
    t += f"> {len(labs)} labs designed · " + " · ".join(f"{k}: {v}" for k, v in sorted(tiers.items())) + \
         f" · {sum(1 for _, l, _ in labs if l.get('troubleshooting_scenario'))} start from a broken environment · all `planned`\n\n"
    t += "Lab files live in each course's `labs/` folder. Shared environment setup guides will live here.\n\n"
    t += "| Lab | Title | Lesson | Tier | Cost | Broken start |\n|---|---|---|---|---|---|\n"
    for cid, l, lab in labs:
        t += f"| {lab['id']} | {md_escape(lab['title'])} | {l['id']} | {lab['tier']} | {md_escape(lab['cost'])} | {'yes' if l.get('troubleshooting_scenario') else ''} |\n"
    write(os.path.join(CUR, "03_Practical_Labs", "Lab_Index.md"), t)

    t = gen_note() + "# Original Diagram Index\n\n"
    t += f"> {len(diagrams)} diagrams planned. Sources (Mermaid `.mmd`) will live in each course's `diagrams/` folder; this index lists them all.\n\n"
    t += "| Diagram | Title | Kind | Used in |\n|---|---|---|---|\n"
    for cid, l, dgm in diagrams:
        t += f"| {dgm['id']} | {md_escape(dgm.get('title', ''))} | {dgm.get('kind', '')} | {l['id']} |\n"
    write(os.path.join(CUR, "05_Original_Diagrams", "Diagram_Index.md"), t)

    t = gen_note() + "# Skill Validation Index\n\n"
    t += "> Environment-based assessments per course. Knowledge checks live inside each lesson; projects in `04_Projects`; job-readiness gates in `07_Career_Roadmaps`.\n\n"
    by_level = Counter(sv["level"] for _, sv in svs)
    t += " · ".join(f"{lv}: {by_level.get(lv, 0)}" for lv in COMPETENCY) + "\n\n"
    t += "| ID | Title | Level | Format |\n|---|---|---|---|\n"
    for cid, sv in svs:
        t += f"| {sv['id']} | {md_escape(sv['title'])} | {sv['level']} | {md_escape(sv['format'])} |\n"
    write(os.path.join(CUR, "06_Assessments", "Skill_Validation_Index.md"), t)

    # Browser practice catalogue
    bp = [(cid, l) for cid, s in syllabi.items() if "course" in s for _, l in iter_lessons(s) if l.get("browser")]
    by_rt = Counter(l["browser"]["runtime"] for _, l in bp)
    by_eng = defaultdict(list)
    for cid, l in bp:
        by_eng[l["browser"].get("engine") or l["browser"]["runtime"]].append(l["id"])
    t = gen_note() + "# Browser Practice Catalogue\n\n"
    t += (f"> {len(bp)} lessons have an in-browser version: {sum(1 for _, l in bp if l['browser']['mode'] == 'full')} complete the lab in the browser, "
          f"{sum(1 for _, l in bp if l['browser']['mode'] == 'practice')} are practice companions to a local lab. "
          "Everything runs on the learner's device from static files: no servers, accounts or costs. "
          "Design: `../01_Master_Curriculum/Browser_Practice_Strategy.md`. Source of the tags: `_tools/browser_map.py`.\n\n")
    t += "By runtime: " + " · ".join(f"{k}: {v}" for k, v in sorted(by_rt.items())) + "\n\n"
    t += "## By engine\n\n| Engine / runtime | Lessons |\n|---|---|\n"
    for k in sorted(by_eng):
        t += f"| {k} | {', '.join(by_eng[k])} |\n"
    t += "\n## By lesson\n\n| Lesson | Title | Runtime | Mode | Engine | What the learner does |\n|---|---|---|---|---|---|\n"
    for cid, l in bp:
        b = l["browser"]
        t += f"| {l['id']} | {md_escape(l['title'])} | {b['runtime']} | {b['mode']} | {b.get('engine') or ''} | {md_escape(b['summary'])} |\n"
    write(os.path.join(CUR, "03_Practical_Labs", "Browser_Practice_Catalogue.md"), t)

    # Open questions register
    body = ""
    n = 0
    for cid, s in syllabi.items():
        qs = (s.get("course") or {}).get("open_questions") or []
        if not qs:
            continue
        body += f"\n## {cid} {courses[cid]['title']}\n\n" + "\n".join(f"{i}. {q}" for i, q in enumerate(qs, 1)) + "\n"
        n += len(qs)
    t = gen_note() + f"# Open Questions Register\n\n**{n} open questions.**\n\n"
    t += ("> Every `open_questions` entry from the 28 syllabuses, grouped by course. Coordinator decisions on cross-course items are in "
          "`../01_Master_Curriculum/Coordinator_Decisions.md`; resolve the rest during lesson writing and delete them from the syllabus when done.\n")
    t += body
    write(os.path.join(CUR, "10_Content_Quality_Reviews", "Open_Questions_Register.md"), t)

    # curriculum.json
    combined = {"generated": TODAY, "paths": paths, "choice_groups": skel.get("choice_groups"), "projects": skel["projects"],
                "courses": [{**{k: v for k, v in courses[cid].items()}, "syllabus": syllabi.get(cid, {}).get("course")} for cid in courses]}
    write(os.path.join(mc, "_data", "curriculum.json"), json.dumps(combined, indent=1, ensure_ascii=False, default=str) + "\n")

    # Curriculum_Mapping.xlsx
    try:
        from openpyxl import Workbook
        from openpyxl.styles import Alignment, Font, PatternFill
        from openpyxl.utils import get_column_letter
    except ImportError:
        print("openpyxl not installed: skipped Curriculum_Mapping.xlsx")
        return
    wb = Workbook()
    hdr_fill = PatternFill("solid", fgColor="1F3B57")
    hdr_font = Font(color="FFFFFF", bold=True)

    def sheet(title, headers, rows, widths=None):
        ws = wb.create_sheet(title)
        ws.append(headers)
        for cell in ws[1]:
            cell.fill, cell.font = hdr_fill, hdr_font
            cell.alignment = Alignment(wrap_text=True, vertical="top")
        for r in rows:
            ws.append(r)
        ws.freeze_panes = "A2"
        ws.auto_filter.ref = ws.dimensions
        for i, w in enumerate(widths or [], 1):
            ws.column_dimensions[get_column_letter(i)].width = w
        return ws

    wb.remove(wb.active)
    sheet("Courses", ["Course", "Title", "Part", "Entry level", "Exit level", "Lessons", "Hours", "Requires", "Recommends", "Status"] + list(paths.values()),
          [[cid, c["title"], c["part"], syllabi.get(cid, {}).get("course", {}).get("entry_level", c["entry_level"]),
            syllabi.get(cid, {}).get("course", {}).get("exit_level", ""), lesson_count(syllabi[cid]) if cid in syllabi and "course" in syllabi[cid] else 0,
            syllabi.get(cid, {}).get("course", {}).get("estimated_hours", ""), ", ".join(c.get("requires", []) + [("one of " + "/".join(c["requires_one_of"]))] if c.get("requires_one_of") else c.get("requires", [])),
            ", ".join(c.get("recommends", [])), syllabi.get(cid, {}).get("course", {}).get("status", "planned")] + [c["paths"][p] for p in paths]
           for cid, c in courses.items()], [8, 44, 6, 12, 12, 8, 7, 22, 18, 10] + [14] * len(paths))
    rows = []
    for cid, s in syllabi.items():
        if "course" not in s:
            continue
        for m, l in iter_lessons(s):
            lab = l.get("lab") or {}
            rows.append([l["id"], cid, m["id"], m["title"], l["title"], l["level"], l["type"], l["minutes"], ", ".join(map(str, l.get("prerequisites") or [])),
                         " | ".join(map(str, l["objectives"])), lab.get("id", ""), lab.get("tier", ""), "yes" if l.get("troubleshooting_scenario") else "",
                         ", ".join(x["id"] for x in l.get("diagrams") or []), ", ".join(l.get("job_market") or []), ", ".join(l.get("deprecations") or []),
                         (l.get("browser") or {}).get("runtime", ""), (l.get("browser") or {}).get("mode", ""), (l.get("browser") or {}).get("engine", ""),
                         "planned"])
    sheet("Lessons", ["Lesson", "Course", "Module", "Module title", "Lesson title", "Level", "Type", "Minutes", "Prerequisites", "Objectives", "Lab", "Lab tier",
                      "Broken start", "Diagrams", "Job-market tags", "Deprecations", "Browser runtime", "Browser mode", "Browser engine", "Content status"], rows,
          [10, 7, 9, 30, 40, 12, 10, 8, 22, 80, 12, 14, 8, 14, 20, 14, 12, 10, 14, 10])
    sheet("Skill validations", ["ID", "Course", "Title", "Level", "Format", "Task", "Pass criteria"],
          [[sv["id"], cid, sv["title"], sv["level"], sv["format"], str(sv["task"]).strip(), " | ".join(sv["pass_criteria"])] for cid, sv in svs],
          [9, 7, 36, 12, 30, 70, 70])
    sheet("Projects", ["Project", "Level", "Title", "Seed brief", "Owner course", "Courses preparing for it"],
          [[p["id"], p["level"], p["title"], p.get("seed") or "new", p["owner"],
            ", ".join(cid for cid, s in syllabi.items() if "course" in s and p["id"] in (s["course"].get("projects") or []))] for p in skel["projects"]],
          [9, 12, 44, 10, 12, 30])
    path_rows = []
    for cid, c in courses.items():
        for p, role in c["paths"].items():
            path_rows.append([paths[p], cid, c["title"], role])
    sheet("Path mapping", ["Career path", "Course", "Title", "Role"], path_rows, [26, 8, 44, 14])
    wb.save(os.path.join(mc, "Curriculum_Mapping.xlsx"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="validate only; do not generate")
    ap.add_argument("--course", help="validate/generate one course, e.g. C15")
    args = ap.parse_args()
    skel, courses, resources, deps, projects = load_context()
    syllabi = load_syllabi(courses, args.course)
    rep = Report()
    validate(skel, courses, resources, deps, projects, syllabi, rep, full=not args.course)
    topo_order(courses)  # raises on cycles
    for w in rep.warnings:
        print("WARN ", w)
    for e in rep.errors:
        print("ERROR", e)
    print(f"{len(syllabi)} syllabus file(s) checked: {len(rep.errors)} error(s), {len(rep.warnings)} warning(s)")
    if rep.errors:
        sys.exit(1)
    if args.check:
        return
    for cid, s in syllabi.items():
        gen_course_files(cid, courses[cid], s, resources, deps, projects)
    if not args.course:
        gen_master(skel, courses, syllabi, projects, deps)
    print("generated files")


if __name__ == "__main__":
    main()
