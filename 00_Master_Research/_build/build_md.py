"""Build all Markdown deliverables (catalogue, module READMEs, paths, projects, labs, books, case studies, interviews, certs)."""
import os
from collections import Counter

import core
from content_interview import INTERVIEW_AREAS, PRACTICE_PLAN
from content_modules import MODULES
from content_modules2 import MODULES2
from content_paths import LEVELS, PATHS, STAGES
from content_projects import PROJECTS

ALLMOD = {**MODULES, **MODULES2}
TODAY = "2026-11-11"
DEP_CATS = {"02": ["OS"], "06": ["CI/CD"], "07": ["Containers"], "08": ["Kubernetes"], "09": ["IaC"], "10": ["Cloud"], "11": ["Cloud"],
            "12": ["Cloud"], "13": ["Security"], "14": ["Observability"], "16": ["Kubernetes"], "17": ["OS"], "18": ["Licensing"]}


def esc(s):
    return (s or "").replace("|", "/").replace("\n", " ")


def link(r):
    return f"[{esc(r['name'])}]({r['url']})"


def write(rel, text):
    p = os.path.join(core.ROOT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(text.rstrip() + "\n")
    return p


def table(recs, cols=("ID", "Resource", "Type", "Level", "Nature", "Cost", "Stage")):
    out = ["| " + " | ".join(cols) + " |", "|" + "---|" * len(cols)]
    for r in recs:
        vals = {"ID": r["id"] or "-", "Resource": link(r), "Type": core.TYPE[r["type"]], "Level": core.LEVEL[r["lvl"]],
                "Nature": core.NATURE[r["nat"]], "Cost": core.COST[r["cost"]], "Stage": core.stage_label(r["stg"]).split(":")[0],
                "Why": esc(r["why"]), "Publisher": esc(r["pub"]), "Status": r["status"], "Labs": core.YN[r["lab"]],
                "Careers": ", ".join(core.careers_of(r)) if r["car"] != "ALL" else "All", "Notes": esc(r["note"])}
        out.append("| " + " | ".join(vals[c] for c in cols) + " |")
    return "\n".join(out)


def sort_learning(recs):
    lv = {"B": 0, "BI": 1, "ALL": 1, "I": 2, "IA": 3, "A": 4}
    nt = {"T": 0, "C": 1, "P": 2}
    return sorted(recs, key=lambda r: (core.stage_start(r), lv.get(r["lvl"], 2), nt.get(r["nat"], 1), r["order"]))


def header(title, sub):
    return f"# {title}\n\n> {sub} · Last verified: {TODAY} · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue\n\n"


def module_readmes(d):
    proj = {p["id"]: p for p in PROJECTS}
    deps = d["deps"].get("changes", [])
    for mid, m in sorted(ALLMOD.items()):
        prim = [r for r in d["core"] if r["mod"] == mid]
        sec = [r for r in d["core"] if r["mod"] != mid and mid in r["also"].split(",")]
        t = header(f"{mid} - {m['title']}", "Module guide")
        t += f"## Subject overview\n\n{m['overview']}\n\n## Important concepts\n\n" + "\n".join(f"- {c}" for c in m["concepts"]) + "\n\n"
        t += "## Recommended learning order\n\nWork through these in order (sorted by learning stage, then difficulty, theory before practice):\n\n"
        t += table(sort_learning(prim), ("ID", "Resource", "Type", "Level", "Nature", "Cost", "Stage", "Why")) + "\n\n"
        if sec:
            t += "### Also relevant (primary home in another module)\n\n" + table(sort_learning(sec), ("ID", "Resource", "Type", "Level", "Cost")) + "\n\n"
        cov = Counter(r["nat"] for r in prim + sec)
        t += (f"**Coverage:** {cov.get('T', 0)} theoretical · {cov.get('P', 0)} practical · {cov.get('C', 0)} combined; "
              f"{sum(1 for r in prim + sec if r['type'] in ('DOC', 'STD'))} official docs/standards; "
              f"{sum(1 for r in prim + sec if r['lab'] == 'Y' or r['type'] in ('LAB', 'PROJ'))} with hands-on practice.\n\n")
        t += "## Practical exercises\n\n" + "\n".join(f"{i}. {e}" for i, e in enumerate(m["exercises"], 1)) + "\n\n"
        t += "## Related projects\n\n" + "\n".join(f"- **{p} - {proj[p]['title']}** ({proj[p]['level']}) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#{p.lower()})" for p in m["projects"]) + "\n\n"
        t += f"## Career relevance\n\n{m['career']}\n\n## Core vs optional\n\n{m['mandatory']}\n\n"
        rel = [c for c in deps if c.get("category") in DEP_CATS.get(mid, [])]
        if rel:
            t += "## Outdated-tutorial warnings\n\nIf a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):\n\n"
            t += "\n".join(f"- **{esc(c.get('technology'))}** ({c.get('status')}, {esc(c.get('effective') or c.get('announced'))}): {esc(c.get('replacement_or_action'))}" for c in rel[:12]) + "\n"
        write(f"{m['folder']}/README.md", t)


def catalogue_md(d):
    c = d["core"]
    cnt = Counter(r["type"] for r in c)
    t = header("Complete Resource Catalogue", f"{len(c)} independently verified core resources")
    t += "Columns are abbreviated here; the full 21-field records are in `Complete_Resource_Catalogue.xlsx` / `.csv`.\n\n"
    t += "| Type | Count |\n|---|---|\n" + "\n".join(f"| {core.TYPE[k]} | {v} |" for k, v in cnt.most_common()) + "\n\n"
    for mid in sorted({r["mod"] for r in c}):
        rs = [r for r in c if r["mod"] == mid]
        t += f"## {mid} - {core.MODULE_NAMES[mid]} ({len(rs)})\n\n" + table(rs, ("ID", "Resource", "Type", "Level", "Nature", "Cost", "Stage", "Status")) + "\n\n"
    t += "## Unverified and excluded (not counted)\n\n| Resource | Status | Reason |\n|---|---|---|\n"
    t += "\n".join(f"| {link(r)} | {r['status']} | {esc(r['exclude_reason'] or r['ver'].get('error') or 'could not be independently verified')} |" for r in d["excluded"]) + "\n"
    write("00_Master_Research/Complete_Resource_Catalogue.md", t)


def projects_md(d):
    t = header("GitHub Projects & Portfolio Project Catalogue", "Beginner to advanced projects that demonstrate job-ready skills")
    t += "All projects can be built with free tools; cloud costs are noted - always set a budget alert and destroy resources when done.\n\n"
    t += "| ID | Level | Project | Time | Cost |\n|---|---|---|---|---|\n" + "\n".join(f"| [{p['id']}](#{p['id'].lower()}) | {p['level']} | {p['title']} | {p['time']} | {esc(p['cost'])} |" for p in PROJECTS) + "\n\n"
    for p in PROJECTS:
        refs = ", ".join(link(d["byk"][k]) for k in p["refs"] if k in d["byk"])
        ex = ", ".join(link(d["byk"][k]) for k in p["examples"] if k in d["byk"])
        t += (f"<a id=\"{p['id'].lower()}\"></a>\n### {p['id']} - {p['title']} ({p['level']})\n\n- **Skills:** {p['skills']}\n- **Prerequisites:** {p['prereq']}\n"
              f"- **Reference tutorials/docs:** {refs}\n- **GitHub examples / guides:** {ex}\n- **Expected implementation:** {p['build']}\n"
              f"- **Estimated time:** {p['time']} · **Cost:** {p['cost']}\n- **What it demonstrates to recruiters:** {p['value']}\n\n")
    repos = [r for r in d["core"] if r["type"] in ("REPO", "PROJ") or "github.com" in r["url"]]
    t += "## GitHub repositories in the catalogue\n\n" + table(repos, ("ID", "Resource", "Level", "Nature", "Notes")) + "\n"
    write("22_GitHub_Projects/README.md", t)


def labs_md(d):
    labs = [r for r in d["core"] if r["type"] in ("LAB", "PROJ") or r["lab"] == "Y"]
    t = header("Hands-on Labs", f"{len(labs)} resources with hands-on practice")
    t += ("Reading documentation is not practical experience. Use these environments to practise; prefer local labs (kind, k3s, Docker, "
          "Proxmox/VirtualBox VMs) for zero cost, and cloud labs only with budget alerts.\n\n")
    for title, cond in (("Dedicated lab platforms and challenges", lambda r: r["type"] in ("LAB", "PROJ")),
                        ("Courses, tutorials and repos with built-in exercises", lambda r: r["type"] not in ("LAB", "PROJ"))):
        rs = sort_learning([r for r in labs if cond(r)])
        t += f"## {title}\n\n" + table(rs, ("ID", "Resource", "Level", "Cost", "Careers", "Notes")) + "\n\n"
    t += ("## Free practice environments: quick guide\n\n- **Local Kubernetes:** kind or k3s on a laptop with 8-16 GB RAM.\n"
          "- **Cloud accounts:** AWS Free Tier (credit-based plan for new accounts), Azure for Students (no card for eligible students), Google Cloud Always Free.\n"
          "- **Browser sandboxes:** Killercoda, iximiuz Labs (free tiers), Red Hat Interactive Labs, Google Skills labs, VMware Hands-on Labs.\n"
          "- **Retired:** Katacoda (2022), Play with Docker and Play with Kubernetes (March 2026), free Microsoft Learn sandboxes - see deprecations report.\n")
    write("21_Hands_On_Labs/README.md", t)


def books_md(d):
    bs = [r for r in d["core"] if r["type"] in ("BOOK", "PAPER")]
    t = header("Books & Research Papers", f"{len(bs)} books, papers and whitepapers")
    t += "Only legally free copies or official pages are linked; paid books are clearly flagged and have free alternatives noted.\n\n"
    for title, cond in (("Books", lambda r: r["type"] == "BOOK"), ("Research papers & whitepapers", lambda r: r["type"] == "PAPER")):
        t += f"## {title}\n\n" + table(sort_learning([r for r in bs if cond(r)]), ("ID", "Resource", "Publisher", "Level", "Cost", "Why")) + "\n\n"
    std = [r for r in d["core"] if r["type"] == "STD"]
    t += "## Standards & frameworks (also theoretical reading)\n\n" + table(std, ("ID", "Resource", "Publisher", "Cost")) + "\n"
    write("23_Books_And_Research_Papers/README.md", t)


def cases_md(d):
    cs = [r for r in d["core"] if r["type"] in ("BLOG", "CONF", "COMM") or r["mod"] == "24" or "24" in r["also"].split(",")]
    t = header("Industry Case Studies, Engineering Blogs & Conferences", f"{len(cs)} sources of real-world engineering practice")
    t += ("Use these to learn how production systems fail and how teams operate. Suggested habit: read one postmortem and one engineering "
          "deep-dive per week and write a three-line summary (what happened, why, what you would change).\n\n")
    t += table(sort_learning(cs), ("ID", "Resource", "Type", "Publisher", "Why")) + "\n"
    write("24_Industry_Case_Studies/README.md", t)


def interview_md(d):
    t = header("Interview Preparation", "What DevOps, SRE, Platform and Cloud interviews test, and how to prepare")
    t += "## Topic areas\n\n| Area | What is tested | Resources |\n|---|---|---|\n"
    for area, what, keys in INTERVIEW_AREAS:
        t += f"| {area} | {what} | " + ", ".join(link(d["byk"][k]) for k in keys if k in d["byk"]) + " |\n"
    t += "\n## Six-week practice plan\n\n" + "\n".join(f"- {p}" for p in PRACTICE_PLAN) + "\n\n"
    for region, jm in (("International", d["jm_intl"]), ("India", d["jm_india"])):
        if jm and jm.get("interview_topics"):
            t += f"## Interview patterns observed - {region}\n\n" + "\n".join(
                f"- **{esc(x.get('topic'))}:** {esc(x.get('details'))}" + (f" ([source]({x['source_url']}))" if x.get("source_url") else "")
                + (f" _{x['source_reliability']}_" if x.get("source_reliability") else "") for x in jm["interview_topics"]) + "\n\n"
    t += "## Level expectations\n\n" + "\n".join(f"- **{k}:** {v}" for k, v in LEVELS.items()) + "\n"
    write("25_Interview_Preparation/README.md", t)


def paths_md(d):
    idx = header("Career Learning Paths", "Seven role-specific roadmaps from zero to job-ready")
    idx += ("## What is common to all seven careers\n\nLinux and Bash, networking (TCP/IP, DNS, HTTP/TLS), Python scripting, Git, at least one CI/CD tool, "
            "containers, one cloud provider, infrastructure as code basics, monitoring fundamentals, security hygiene (IAM, secrets) and incident basics. "
            "Stages 1-2 are shared by every path.\n\n## Core competencies vs optional specialisations\n\nYou do **not** need every cloud or every tool before applying. "
            "Master one cloud, one CI system, Docker + Kubernetes, Terraform and Prometheus/Grafana; add specialisations (service mesh, second cloud, "
            "operators, SIEM, FinOps) only when your target role asks for them.\n\n| Career | Core (mandatory) | Optional / specialisation | Roadmap |\n|---|---|---|---|\n")
    for name, p in PATHS.items():
        idx += f"| {name} | {esc(p['core'])} | {esc(p['optional'])} | [{p['file']}]({p['file']}) |\n"
        t = header(f"{name} - Learning Path", "Stage 1 (absolute beginner) to Stage 7 (job-ready)")
        t += f"{p['summary']}\n\n- **Core (mandatory):** {p['core']}\n- **Optional / specialisation:** {p['optional']}\n\n"
        for si, (focus, keys, projs, exitc) in enumerate(p["stages"]):
            rs = [d["byk"][k] for k in keys if k in d["byk"]]
            t += f"## {STAGES[si]}\n\n**Focus:** {focus}\n\n" + table(rs, ("ID", "Resource", "Type", "Level", "Cost")) + "\n\n"
            if projs:
                t += "**Projects:** " + ", ".join(f"[{x}](../22_GitHub_Projects/README.md#{x.lower()})" for x in projs) + "\n\n"
            t += f"**Exit criteria:** {exitc}\n\n"
        t += "## What employers expect by level\n\n" + "\n".join(f"- **{k}:** {v}" for k, v in LEVELS.items()) + "\n\n"
        t += "See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)\n"
        write(f"26_Career_Learning_Paths/{p['file']}", t)
    idx += "\n## Expectations by level\n\n" + "\n".join(f"- **{k}:** {v}" for k, v in LEVELS.items()) + "\n"
    write("26_Career_Learning_Paths/README.md", idx)


def certs_md(d):
    certs = d["certs"].get("certifications", [])
    t = header("Certifications", f"{len(certs)} certifications checked against official pages")
    t += "Full narrative guide (India vs international value, sequences, renewal, discounts): [Certifications_Guide.md](Certifications_Guide.md)\n\n"
    t += "| Vendor | Certification | Code | Level | Cost (USD) | Validity | Status | Hiring value |\n|---|---|---|---|---|---|---|---|\n"
    for c in certs:
        t += (f"| {esc(c.get('vendor'))} | [{esc(c.get('name'))}]({c.get('official_url')}) | {esc(c.get('code'))} | {esc(c.get('level'))} | "
              f"{esc(str(c.get('cost_usd') or ''))} | {esc(c.get('validity'))} | {esc(c.get('status'))} | {esc(c.get('hiring_value'))} |\n")
    seq = d["certs"].get("recommended_sequences", [])
    if seq:
        t += "\n## Recommended sequences by career path\n\n" + "\n".join(f"- **{s.get('career_path')}:** {' -> '.join(s.get('sequence', []))} - {esc(s.get('rationale'))}" for s in seq) + "\n"
    write("27_Certifications/README.md", t)


def build(d):
    module_readmes(d); catalogue_md(d); projects_md(d); labs_md(d); books_md(d); cases_md(d); interview_md(d); paths_md(d); certs_md(d)
