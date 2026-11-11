"""Shared loading, verification merge and core-catalogue selection."""
import json
import os
import re

BUILD = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(BUILD))          # ...\DevOps
DATA = os.path.join(BUILD, "data")
TARGET = 250
URL_RE = re.compile(r"https?://[^\s;,|)\]]+")

TYPE = {"DOC": "Official Documentation", "BOOK": "Book", "PAPER": "Research Paper / Whitepaper", "STD": "Standard / Framework",
        "COURSE": "Course / Structured Programme", "LAB": "Hands-on Lab / Platform", "REPO": "GitHub Repository / Project",
        "BLOG": "Engineering Blog / Case Study", "VIDEO": "Video Course", "CONF": "Conference Talks", "TUT": "Tutorial / Guide",
        "REF": "Reference / Tool", "COMM": "Community / Newsletter", "ROAD": "Roadmap / Curriculum", "PROJ": "Project / Challenge"}
CAREERS = {"D": "DevOps", "R": "SRE", "P": "Platform", "C": "Cloud", "S": "DevSecOps", "I": "Infrastructure", "O": "Cloud DevOps"}
LEVEL = {"B": "Beginner", "BI": "Beginner-Intermediate", "I": "Intermediate", "IA": "Intermediate-Advanced", "A": "Advanced", "ALL": "All levels"}
NATURE = {"T": "Theoretical", "P": "Practical", "C": "Combined"}
COST = {"F": "Free", "FR": "Free (registration required)", "FM": "Freemium", "P": "Paid", "FA": "Paid (financial aid / audit options)",
        "FC": "Free content (cloud usage may cost)"}
FREE = {"F": "Yes", "FR": "Yes", "FC": "Yes (content); cloud usage may cost", "FM": "No - freemium", "P": "No - paid", "FA": "No - paid (aid available)"}
YN = {"Y": "Yes", "N": "No", "O": "Optional", "P": "Partial"}
CERT = {"N": "No", "F": "Yes - free certificate/badge", "P": "Yes - paid certificate", "FP": "Yes - free badge; paid verified option",
        "X": "No (prepares for a paid vendor exam)"}
STAGE_NAMES = {1: "Absolute fundamentals", 2: "Core technical foundations", 3: "Intermediate technologies", 4: "Advanced technologies",
               5: "Real-world projects", 6: "Production engineering", 7: "Job readiness"}
MODULE_NAMES = {"01": "Computer & IT Fundamentals", "02": "Linux & Operating Systems", "03": "Networking", "04": "Programming & Scripting",
                "05": "Git & Version Control", "06": "Build & CI/CD", "07": "Containers", "08": "Kubernetes & Orchestration",
                "09": "Infrastructure as Code, Config Mgmt & GitOps", "10": "AWS", "11": "Microsoft Azure", "12": "Google Cloud",
                "13": "DevSecOps & Security", "14": "Monitoring & Observability", "15": "Site Reliability Engineering",
                "16": "Platform Engineering", "17": "Infrastructure & Systems Engineering", "18": "Distributed Systems & Advanced Engineering",
                "19": "FinOps & Cloud Cost", "20": "Production Engineering", "21": "Hands-on Labs", "22": "GitHub Projects",
                "23": "Books & Research Papers", "24": "Industry Case Studies", "25": "Interview Preparation", "26": "Career Learning Paths",
                "27": "Certifications"}
FOLDERS = {"00": "00_Master_Research", "01": "01_Foundations", "02": "02_Linux_And_Operating_Systems", "03": "03_Networking",
           "04": "04_Programming_And_Scripting", "05": "05_Git_And_Version_Control", "06": "06_CI_CD", "07": "07_Containers",
           "08": "08_Kubernetes", "09": "09_Infrastructure_As_Code", "10": "10_AWS", "11": "11_Azure", "12": "12_Google_Cloud",
           "13": "13_DevSecOps", "14": "14_Monitoring_And_Observability", "15": "15_SRE", "16": "16_Platform_Engineering",
           "17": "17_Infrastructure_Engineering", "18": "18_Distributed_Systems", "19": "19_FinOps", "20": "20_Production_Engineering",
           "21": "21_Hands_On_Labs", "22": "22_GitHub_Projects", "23": "23_Books_And_Research_Papers", "24": "24_Industry_Case_Studies",
           "25": "25_Interview_Preparation", "26": "26_Career_Learning_Paths", "27": "27_Certifications"}
FIELDS = ["key", "mod", "also", "name", "url", "pub", "type", "tech", "rel", "car", "lvl", "pre", "nat", "cost", "reg", "lab", "cert",
          "stg", "out", "why", "top", "note"]


def stage_label(s):
    nums = [int(x) for x in re.findall(r"\d", s)]
    if not nums:
        return s
    a, b = nums[0], nums[-1]
    return f"Stage {a}: {STAGE_NAMES[a]}" if a == b else f"Stage {a}-{b}: {STAGE_NAMES[a]} to {STAGE_NAMES[b]}"


def load_json(name, default=None):
    p = os.path.join(BUILD, name)
    if os.path.exists(p):
        with open(p, encoding="utf-8") as fh:
            return json.load(fh)
    return default


def load():
    recs, order = [], 0
    for fn in sorted(os.listdir(DATA)):
        if not (fn.startswith("res_") and fn.endswith(".txt")):
            continue
        with open(os.path.join(DATA, fn), encoding="utf-8") as fh:
            for line in fh:
                line = line.rstrip("\n")
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                parts = line.split("|")
                if len(parts) == 21:
                    parts.append("")
                r = dict(zip(FIELDS, [p.strip() for p in parts]))
                r["order"] = order
                order += 1
                recs.append(r)
    keys = [r["key"] for r in recs]
    dups = {k for k in keys if keys.count(k) > 1}
    assert not dups, f"duplicate keys: {dups}"
    urls = [r["url"] for r in recs]
    dupu = {u for u in urls if urls.count(u) > 1}
    assert not dupu, f"duplicate URLs: {dupu}"

    reserve = [l.strip() for l in open(os.path.join(DATA, "reserve_keys.txt"), encoding="utf-8") if l.strip() and not l.startswith("#")]
    overrides = {}
    for l in open(os.path.join(DATA, "status_overrides.txt"), encoding="utf-8"):
        if l.strip() and not l.startswith("#"):
            k, st, why = l.rstrip("\n").split("|", 2)
            overrides[k] = (st, why)
    ver = load_json("verification_results.json", {})
    manual = json.load(open(os.path.join(DATA, "manual_verification.json"), encoding="utf-8"))
    for u, v in manual.items():
        if ver.get(u, {}).get("result") != "OK":
            ver[u] = dict(v, url=u)

    byk = {r["key"]: r for r in recs}
    for r in recs:
        v = ver.get(r["url"], {})
        r["ver"] = v
        r["is_reserve"] = r["key"] in reserve
        res = v.get("result", "UNCHECKED")
        r["verified_date"] = v.get("checked", "")
        if res == "OK":
            r["status"] = "Active"
        elif res == "ARCHIVED":
            r["status"] = "Archived"
        else:
            r["status"] = "Unverified"
        r["exclude_reason"] = ""
        if r["key"] in overrides:
            st, why = overrides[r["key"]]
            if st in ("Removed", "Inactive", "Shut down", "Deprecated"):
                r["status"] = "Deprecated" if st == "Deprecated" else f"Deprecated ({st})"
                r["exclude_reason"] = why
            else:
                r["status"] = st
                r["note"] = (r["note"] + " | " if r["note"] else "") + why if why not in r["note"] else r["note"]
        r["eligible"] = r["status"] in ("Active", "Archived")
        title = v.get("title") or v.get("og_title") or ""
        r["evidence"] = title
        meth = v.get("method", "")
        if v.get("method") == "GitHub API" and v.get("pushed_at"):
            r["evidence"] = f"{title} (last commit {v['pushed_at'][:10]}, {v.get('stars')} stars)"
        r["method"] = meth
        # note URLs verification
        r["note_urls"] = [(u.rstrip("."), ver.get(u.rstrip("."), {}).get("result", "UNCHECKED")) for u in URL_RE.findall(r["note"])]

    # selection
    main = [r for r in recs if not r["is_reserve"]]
    core = [r for r in main if r["eligible"]]
    failed = [r for r in main if not r["eligible"]]
    used = set()
    res_pool = [byk[k] for k in reserve if k in byk and byk[k]["eligible"]]
    replacements = []
    for f in failed:
        cand = next((x for x in res_pool if x["key"] not in used and x["mod"] == f["mod"]), None)
        if cand and len(core) < TARGET:
            used.add(cand["key"]); core.append(cand); replacements.append((f["key"], cand["key"]))
    for x in res_pool:
        if len(core) >= TARGET:
            break
        if x["key"] not in used:
            used.add(x["key"]); core.append(x); replacements.append(("(fill to target)", x["key"]))
    core.sort(key=lambda r: (r["mod"], r["order"]))
    counters = {}
    for r in core:
        counters[r["mod"]] = counters.get(r["mod"], 0) + 1
        r["id"] = f"M{r['mod']}-{counters[r['mod']]:03d}"
        r["in_core"] = True
    core_keys = {r["key"] for r in core}
    extra = [r for r in recs if r["key"] not in core_keys and r["eligible"]]
    excluded = [r for r in recs if not r["eligible"]]
    for r in extra + excluded:
        r["in_core"] = False
        r["id"] = ""
    return dict(recs=recs, byk=byk, core=core, extra=extra, excluded=excluded, replacements=replacements, ver=ver,
                deps=load_json("deprecations.json", {}), certs=load_json("certifications.json", {}),
                jm_intl=load_json("job_market_international.json"), jm_india=load_json("job_market_india.json"))


def row(r):
    """Resource -> ordered dict of spreadsheet/CSV columns (21 required fields + extras)."""
    return {
        "Resource ID": r["id"], "Resource Name": r["name"], "Direct URL": r["url"], "Publisher / Organization": r["pub"],
        "Resource Type": TYPE.get(r["type"], r["type"]), "Primary Technology": r["tech"], "Related Technologies": r["rel"],
        "Career Paths": "All seven" if r["car"] == "ALL" else ", ".join(CAREERS[c.strip()] for c in r["car"].split(",")),
        "Difficulty Level": LEVEL.get(r["lvl"], r["lvl"]), "Prerequisites": r["pre"],
        "Theoretical / Practical / Combined": NATURE.get(r["nat"], r["nat"]), "Completely Free?": FREE.get(r["cost"], r["cost"]),
        "Cost Model": COST.get(r["cost"], r["cost"]), "Registration Required": YN.get(r["reg"], r["reg"]),
        "Hands-on Labs": YN.get(r["lab"], r["lab"]), "Certification": CERT.get(r["cert"], r["cert"]),
        "Learning Outcomes": r["out"], "Why Recommended": r["why"], "Topics Covered": r["top"],
        "Suggested Learning Stage": stage_label(r["stg"]), "Last Verified Date": r["verified_date"], "Resource Status": r["status"],
        "Module": f"{r['mod']} {MODULE_NAMES.get(r['mod'], '')}",
        "Also Relevant To": ", ".join(f"{m} {MODULE_NAMES.get(m, '')}" for m in r["also"].split(",") if m),
        "Verification Method": r["method"], "Verification Evidence (page title)": r["evidence"], "Notes / Caveats": r["note"],
    }


def careers_of(r):
    return list(CAREERS.values()) if r["car"] == "ALL" else [CAREERS[c.strip()] for c in r["car"].split(",")]


def stage_start(r):
    m = re.findall(r"\d", r["stg"])
    return int(m[0]) if m else 9
