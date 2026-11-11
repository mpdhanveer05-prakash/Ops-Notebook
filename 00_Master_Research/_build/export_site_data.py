"""Export the research data as JSON for the website (site/src/data/).

Run after verify_urls.py; build_all.py also calls export() at the end.
Python stays the single source of truth: the site only reads these generated files.

Stable identifiers:
- Resources are keyed by `key` (e.g. "k8s_docs"). Display IDs such as "M08-001" come from a
  counter and can shift when a resource is replaced, so the site stores progress by `key`.
- Modules by two-digit number ("08"), paths by slug ("sre"), projects by id ("B1").
"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import core  # noqa: E402
from build_md import ALLMOD, DEP_CATS, sort_learning  # noqa: E402
from content_interview import INTERVIEW_AREAS, PRACTICE_PLAN  # noqa: E402
from content_paths import LEVELS, PATHS, STAGES  # noqa: E402
from content_projects import PROJECTS  # noqa: E402

OUT = os.path.join(core.ROOT, "site", "src", "data")

# Roadmap zones used for sidebar grouping (and the Phase 2 graph).
ZONES = [
    ("foundations", "Foundations", ["01", "02", "03", "04", "05"]),
    ("build-ship", "Build & ship", ["06", "07", "08", "09"]),
    ("cloud-security", "Cloud & security", ["10", "11", "12", "13", "19"]),
    ("reliability-scale", "Reliability & scale", ["14", "15", "16", "17", "18", "20"]),
]

PATH_SLUGS = {
    "DevOps Engineer": "devops", "Site Reliability Engineer": "sre", "Platform Engineer": "platform",
    "Cloud Engineer": "cloud", "DevSecOps Engineer": "devsecops", "Infrastructure Engineer": "infrastructure",
    "Cloud DevOps Engineer": "cloud-devops",
}

LEVEL_ORDER = {"B": 0, "BI": 1, "ALL": 1, "I": 2, "IA": 3, "A": 4}


def slugify(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")


def module_slug(mid):
    return slugify(core.FOLDERS[mid])  # "08_Kubernetes" -> "08-kubernetes"


def stage_range(stg):
    nums = [int(x) for x in re.findall(r"\d", stg)]
    return [nums[0], nums[-1]] if nums else [9, 9]


def resource(r):
    return {
        "key": r["key"],
        "id": r["id"] or None,
        "inCore": bool(r.get("in_core")),
        "name": r["name"],
        "url": r["url"],
        "publisher": r["pub"],
        "typeCode": r["type"],
        "type": core.TYPE.get(r["type"], r["type"]),
        "tech": r["tech"],
        "related": [x.strip() for x in r["rel"].split(";") if x.strip()],
        "careers": core.careers_of(r),
        "levelCode": r["lvl"],
        "level": core.LEVEL.get(r["lvl"], r["lvl"]),
        "levelOrder": LEVEL_ORDER.get(r["lvl"], 2),
        "prerequisites": r["pre"],
        "natureCode": r["nat"],
        "nature": core.NATURE.get(r["nat"], r["nat"]),
        "costCode": r["cost"],
        "cost": core.COST.get(r["cost"], r["cost"]),
        "free": r["cost"] in ("F", "FR", "FC"),
        "registration": core.YN.get(r["reg"], r["reg"]),
        "handsOn": r["lab"] == "Y" or r["type"] in ("LAB", "PROJ"),
        "certification": core.CERT.get(r["cert"], r["cert"]),
        "outcomes": r["out"],
        "why": r["why"],
        "topics": [x.strip() for x in r["top"].split(";") if x.strip()],
        "stage": stage_range(r["stg"]),
        "stageLabel": core.stage_label(r["stg"]),
        "module": r["mod"],
        "also": [m for m in r["also"].split(",") if m],
        "status": r["status"],
        "verifiedDate": r["verified_date"],
        "verification": {
            "method": r["method"],
            "evidence": r["evidence"],
            "httpStatus": r["ver"].get("status"),
            "finalUrl": r["ver"].get("final_url") or None,
        },
        "note": r["note"],
    }


def modules(d, deps):
    zone_of = {m: z for z, _, ms in ZONES for m in ms}
    out = []
    for mid, m in sorted(ALLMOD.items()):
        prim = sort_learning([r for r in d["core"] if r["mod"] == mid])
        sec = sort_learning([r for r in d["core"] if r["mod"] != mid and mid in r["also"].split(",")])
        cats = DEP_CATS.get(mid, [])
        out.append({
            "id": mid,
            "slug": module_slug(mid),
            "title": m["title"],
            "zone": zone_of.get(mid),
            "overview": m["overview"],
            "concepts": m["concepts"],
            "resources": [r["key"] for r in prim],
            "alsoRelevant": [r["key"] for r in sec],
            "exercises": m["exercises"],
            "projects": m["projects"],
            "career": m["career"],
            "coreVsOptional": m["mandatory"],
            "deprecations": [c["id"] for c in deps if c.get("category") in cats],
        })
    return out


def paths():
    out = []
    for name, p in PATHS.items():
        out.append({
            "slug": PATH_SLUGS.get(name, slugify(name)),
            "title": name,
            "summary": p["summary"],
            "core": p["core"],
            "optional": p["optional"],
            "stages": [
                {"number": i + 1, "title": STAGES[i].split(": ", 1)[1], "focus": focus, "resources": keys,
                 "projects": projs, "exitCriteria": exitc}
                for i, (focus, keys, projs, exitc) in enumerate(p["stages"])
            ],
        })
    return {"paths": out, "levels": [{"level": k, "expectation": v} for k, v in LEVELS.items()]}


def job_market(d):
    def region(jm, label):
        if not jm:
            return None
        return {
            "region": label,
            "researchDate": jm.get("research_date"),
            "totalPostings": jm.get("total_postings_analysed"),
            "method": jm.get("method"),
            "limitations": jm.get("limitations"),
            "skills": [{"skill": s["skill"], "category": s.get("category"), "count": s["count"], "pct": s["pct"]}
                       for s in jm.get("skill_frequency", [])],
            "certifications": jm.get("certification_signal", []),
            "levelExpectations": jm.get("level_expectations"),
        }
    return {"india": region(d["jm_india"], "India"), "international": region(d["jm_intl"], "International")}


def write(name, obj):
    p = os.path.join(OUT, name)
    with open(p, "w", encoding="utf-8", newline="\n") as fh:
        json.dump(obj, fh, ensure_ascii=False, indent=1)
        fh.write("\n")
    return p


def export(d=None):
    d = d or core.load()
    os.makedirs(OUT, exist_ok=True)
    deps = d["deps"].get("changes", [])
    eligible = [r for r in d["recs"] if r["eligible"]]
    eligible.sort(key=lambda r: (not r.get("in_core"), r["mod"], r["order"]))
    stats = core.load_json("stats.json", {})
    files = [
        write("resources.json", [resource(r) for r in eligible]),
        write("modules.json", {
            "zones": [{"id": z, "title": t, "modules": ms} for z, t, ms in ZONES],
            "modules": modules(d, deps),
            "names": core.MODULE_NAMES,
        }),
        write("paths.json", paths()),
        write("projects.json", [dict(p) for p in PROJECTS]),
        write("certifications.json", d["certs"]),
        write("deprecations.json", d["deps"]),
        write("jobmarket.json", job_market(d)),
        write("interviews.json", {
            "areas": [{"title": t, "tested": what, "resources": keys} for t, what, keys in INTERVIEW_AREAS],
            "practicePlan": PRACTICE_PLAN,
        }),
        write("stats.json", {**stats, "paths": len(PATHS), "projects": len(PROJECTS),
                             "postings": sum((x or {}).get("total_postings_analysed") or 0 for x in (d["jm_india"], d["jm_intl"])),
                             "lastVerified": max((r["verified_date"] for r in d["core"] if r["verified_date"]), default="")}),
    ]
    return files


if __name__ == "__main__":
    for f in export():
        print("wrote", os.path.relpath(f, core.ROOT), os.path.getsize(f), "bytes")
