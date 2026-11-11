"""Build Complete_Resource_Catalogue.xlsx and .csv."""
import csv
import os

from openpyxl import Workbook
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

import core
from content_paths import PATHS, STAGES
from content_projects import PROJECTS

FONT = Font(name="Arial", size=10)
HFONT = Font(name="Arial", size=10, bold=True, color="FFFFFF")
HFILL = PatternFill("solid", fgColor="1F3864")
SFILL = PatternFill("solid", fgColor="D9E1F2")
LINK = Font(name="Arial", size=10, color="0563C1", underline="single")
THIN = Border(bottom=Side(style="thin", color="BFBFBF"))
WRAP = Alignment(wrap_text=True, vertical="top")
WIDTH = {"Resource ID": 10, "Resource Name": 38, "Direct URL": 45, "Publisher / Organization": 26, "Resource Type": 20,
         "Primary Technology": 22, "Related Technologies": 34, "Career Paths": 24, "Difficulty Level": 15, "Prerequisites": 20,
         "Theoretical / Practical / Combined": 14, "Completely Free?": 18, "Cost Model": 20, "Registration Required": 12,
         "Hands-on Labs": 10, "Certification": 22, "Learning Outcomes": 50, "Why Recommended": 50, "Topics Covered": 50,
         "Suggested Learning Stage": 28, "Last Verified Date": 12, "Resource Status": 14, "Module": 26, "Also Relevant To": 30,
         "Verification Method": 22, "Verification Evidence (page title)": 36, "Notes / Caveats": 45}


def write_table(ws, headers, rows, start_row=1, url_cols=("Direct URL", "URL", "Official URL", "Source URL")):
    for c, h in enumerate(headers, 1):
        cell = ws.cell(row=start_row, column=c, value=h)
        cell.font, cell.fill, cell.alignment = HFONT, HFILL, Alignment(wrap_text=True, vertical="center")
        ws.column_dimensions[get_column_letter(c)].width = max(ws.column_dimensions[get_column_letter(c)].width or 0, WIDTH.get(h, 18))
    for i, r in enumerate(rows, start_row + 1):
        for c, h in enumerate(headers, 1):
            v = r.get(h, "")
            if isinstance(v, list):
                v = "; ".join(str(x) for x in v)
            cell = ws.cell(row=i, column=c, value=v)
            cell.font, cell.alignment, cell.border = FONT, WRAP, THIN
            if h in url_cols and isinstance(v, str) and v.startswith("http"):
                cell.hyperlink, cell.font = v, LINK
    return start_row + len(rows)


def resource_sheet(wb, name, recs):
    ws = wb.create_sheet(name)
    rows = [core.row(r) for r in recs]
    headers = list(core.row(recs[0]).keys())
    end = write_table(ws, headers, rows)
    ws.freeze_panes = "C2"
    ws.auto_filter.ref = f"A1:{get_column_letter(len(headers))}{end}"
    return ws


def build(d):
    core_recs = d["core"]
    wb = Workbook()
    ws = wb.active
    ws.title = "Summary"
    ws["A1"] = "DevOps, SRE, Cloud & Platform Engineering - Master Resource Catalogue"
    ws["A1"].font = Font(name="Arial", size=14, bold=True)
    ws["A2"] = "Counts below are live formulas over the 'All Resources' sheet (they recalculate when opened in Excel)."
    ws["A2"].font = Font(name="Arial", size=9, italic=True)
    A = "'All Resources'"
    metrics = [
        ("Total core resources", f"=COUNTA({A}!A:A)-1"),
        ("Completely free (Yes...)", f'=COUNTIF({A}!L:L,"Yes*")'),
        ("Freemium", f'=COUNTIF({A}!L:L,"No - freemium")'),
        ("Paid", f'=COUNTIF({A}!L:L,"No - paid*")'),
        ("Theoretical", f'=COUNTIF({A}!K:K,"Theoretical")'),
        ("Practical", f'=COUNTIF({A}!K:K,"Practical")'),
        ("Combined", f'=COUNTIF({A}!K:K,"Combined")'),
        ("Official documentation", f'=COUNTIF({A}!E:E,"Official Documentation")'),
        ("Standards / frameworks", f'=COUNTIF({A}!E:E,"Standard / Framework")'),
        ("Hands-on labs / platforms", f'=COUNTIF({A}!E:E,"Hands-on Lab / Platform")'),
        ("Resources offering hands-on labs (any type)", f'=COUNTIF({A}!O:O,"Yes")'),
        ("GitHub repositories / projects", f'=COUNTIF({A}!E:E,"GitHub Repository / Project")+COUNTIF({A}!E:E,"Project / Challenge")'),
        ("Books", f'=COUNTIF({A}!E:E,"Book")'),
        ("Research papers / whitepapers", f'=COUNTIF({A}!E:E,"Research Paper / Whitepaper")'),
        ("Courses / structured programmes", f'=COUNTIF({A}!E:E,"Course / Structured Programme")'),
        ("Video courses", f'=COUNTIF({A}!E:E,"Video Course")'),
        ("Engineering blogs / case studies", f'=COUNTIF({A}!E:E,"Engineering Blog / Case Study")'),
        ("Conference talk collections", f'=COUNTIF({A}!E:E,"Conference Talks")'),
        ("Status: Active", f'=COUNTIF({A}!V:V,"Active")'),
        ("Status: Archived (still useful)", f'=COUNTIF({A}!V:V,"Archived")'),
    ]
    for i, (label, f) in enumerate(metrics, 4):
        ws.cell(row=i, column=1, value=label).font = FONT
        ws.cell(row=i, column=2, value=f).font = Font(name="Arial", size=10, bold=True)
    n = 4 + len(metrics) + 1
    ws.cell(row=n, column=1, value="Sheet guide").font = Font(name="Arial", size=11, bold=True)
    guide = [
        ("All Resources", "The 250 verified core resources with all 21 required fields plus verification evidence"),
        ("Beginner / Intermediate / Advanced", "Filtered by difficulty ('All levels' resources appear in each)"),
        ("Theoretical / Practical", "Combined (theory + practice) resources appear in both sheets"),
        ("Free Courses", "Free courses, video courses and curricula (freemium/paid excluded)"),
        ("Official Documentation", "Vendor/project documentation and official standards"),
        ("Hands-on Labs", "Labs, sandboxes, challenges and resources with built-in labs"),
        ("GitHub Projects", "Repositories plus the portfolio project catalogue (B1-A10)"),
        ("* Learning Path", "Seven career paths, Stage 1-7 (two sheet names are abbreviated: Excel's 31-character limit)"),
        ("Certifications", "Verified certification catalogue (status, cost, validity, hiring value)"),
        ("Job Market Skills Analysis", "Skill frequency from real job descriptions (India and international)"),
        ("Unverified & Excluded", "Resources that failed verification or were retired - not counted in the core 250"),
        ("Deprecations & Changes", "Technology/platform changes that make older tutorials outdated"),
        ("Additional Verified", "Verified reserve resources outside the core 250"),
    ]
    for j, (a, b) in enumerate(guide, n + 1):
        ws.cell(row=j, column=1, value=a).font = Font(name="Arial", size=10, bold=True)
        ws.cell(row=j, column=2, value=b).font = FONT
    ws.column_dimensions["A"].width, ws.column_dimensions["B"].width = 44, 110

    lvl = lambda r, ok: r["lvl"] in ok
    resource_sheet(wb, "All Resources", core_recs)
    resource_sheet(wb, "Beginner Resources", [r for r in core_recs if lvl(r, ("B", "BI", "ALL"))])
    resource_sheet(wb, "Intermediate Resources", [r for r in core_recs if lvl(r, ("BI", "I", "IA", "ALL"))])
    resource_sheet(wb, "Advanced Resources", [r for r in core_recs if lvl(r, ("IA", "A", "ALL"))])
    resource_sheet(wb, "Theoretical Resources", [r for r in core_recs if r["nat"] in ("T", "C")])
    resource_sheet(wb, "Practical Resources", [r for r in core_recs if r["nat"] in ("P", "C")])
    resource_sheet(wb, "Free Courses", [r for r in core_recs if r["type"] in ("COURSE", "VIDEO", "ROAD") and r["cost"] in ("F", "FR", "FC")])
    resource_sheet(wb, "Official Documentation", [r for r in core_recs if r["type"] in ("DOC", "STD")])
    resource_sheet(wb, "Books and Research Papers", [r for r in core_recs if r["type"] in ("BOOK", "PAPER")])
    resource_sheet(wb, "Hands-on Labs", [r for r in core_recs if r["type"] in ("LAB", "PROJ") or (r["lab"] == "Y" and r["type"] in ("COURSE", "TUT", "REPO"))])
    ws = resource_sheet(wb, "GitHub Projects", [r for r in core_recs if r["type"] in ("REPO", "PROJ") or "github.com" in r["url"]])
    start = ws.max_row + 3
    ws.cell(row=start - 1, column=1, value="Portfolio project catalogue (details in 22_GitHub_Projects/README.md)").font = Font(name="Arial", size=11, bold=True)
    prow = [{"Project ID": p["id"], "Level": p["level"], "Project": p["title"], "Skills demonstrated": p["skills"], "Prerequisites": p["prereq"],
             "Expected implementation": p["build"], "Estimated time": p["time"], "Cost / limitations": p["cost"], "What it shows recruiters": p["value"],
             "Reference resources": ", ".join(d["byk"][k]["name"] for k in p["refs"] if k in d["byk"]),
             "Example repositories / guides": ", ".join(d["byk"][k]["url"] for k in p["examples"] if k in d["byk"])} for p in PROJECTS]
    write_table(ws, list(prow[0].keys()), prow, start_row=start)

    sheet_names = {"DevOps Engineer": "DevOps Learning Path", "Site Reliability Engineer": "SRE Learning Path",
                   "Platform Engineer": "Platform Eng. Learning Path", "Cloud Engineer": "Cloud Engineering Learning Path",
                   "DevSecOps Engineer": "DevSecOps Learning Path", "Infrastructure Engineer": "Infra Eng. Learning Path",
                   "Cloud DevOps Engineer": "Cloud DevOps Learning Path"}
    for path, sname in sheet_names.items():
        p = PATHS[path]
        ws = wb.create_sheet(sname)
        ws["A1"] = f"{path} learning path"; ws["A1"].font = Font(name="Arial", size=13, bold=True)
        ws["A2"] = p["summary"]; ws["A3"] = "Core (mandatory): " + p["core"]; ws["A4"] = "Optional / specialisation: " + p["optional"]
        for c in ("A2", "A3", "A4"):
            ws[c].font, ws[c].alignment = FONT, Alignment(wrap_text=False)
        rows = []
        for si, (focus, keys, projs, exitc) in enumerate(p["stages"]):
            for k in keys:
                r = d["byk"].get(k)
                if not r:
                    print("WARN path key missing", path, k); continue
                rows.append({"Stage": STAGES[si], "Stage focus": focus, "Resource ID": r["id"] or "(supplementary)", "Resource": r["name"], "URL": r["url"],
                             "Type": core.TYPE[r["type"]], "Level": core.LEVEL[r["lvl"]], "Theory/Practice": core.NATURE[r["nat"]],
                             "Completely free?": core.FREE[r["cost"]], "Projects for this stage": ", ".join(projs), "Exit criteria": exitc})
        write_table(ws, list(rows[0].keys()), rows, start_row=6)
        for col, w in zip("ABCDEFGHIJK", (30, 40, 11, 40, 45, 20, 16, 14, 18, 16, 50)):
            ws.column_dimensions[col].width = w
        ws.freeze_panes = "A7"; ws.auto_filter.ref = f"A6:K{6 + len(rows)}"

    ws = wb.create_sheet("Certifications")
    certs = d["certs"].get("certifications", [])
    crow = [{"Vendor": c.get("vendor"), "Certification": c.get("name"), "Code": c.get("code"), "Level": c.get("level"),
             "Career paths": ", ".join(c.get("career_paths", [])), "Cost (USD)": c.get("cost_usd"), "Cost (INR, official)": c.get("cost_inr"),
             "Validity": c.get("validity"), "Exam format": c.get("exam_format"), "Prerequisites": c.get("prerequisites"),
             "Status": c.get("status"), "Status notes": c.get("status_notes"), "Hiring value": c.get("hiring_value"),
             "Hiring value reason": c.get("hiring_value_reason"), "Recommended stage": c.get("recommended_stage"),
             "Free prep resources": "; ".join(f"{x.get('name')}: {x.get('url')}" for x in c.get("free_prep_resources", [])),
             "Official URL": c.get("official_url"), "Verified date": c.get("verified_date")} for c in certs]
    if crow:
        write_table(ws, list(crow[0].keys()), crow)
        ws.freeze_panes = "C2"; ws.auto_filter.ref = f"A1:R{len(crow) + 1}"

    ws = wb.create_sheet("Job Market Skills Analysis")
    jm_rows, post_rows = [], []
    for region, jm in (("International", d["jm_intl"]), ("India", d["jm_india"])):
        if not jm:
            continue
        for s in jm.get("skill_frequency", []):
            jm_rows.append({"Region": region, "Skill": s.get("skill"), "Category": s.get("category"), "Postings mentioning": s.get("count"),
                            "% of postings": s.get("pct"), "Classification": s.get("classification"), "Notes": s.get("notes"),
                            "Sample size": jm.get("total_postings_analysed"), "Research date": jm.get("research_date")})
        for p in jm.get("postings", []):
            post_rows.append({"Region": region, "Company": p.get("company"), "Company group": p.get("company_group", ""), "Role": p.get("role_title"),
                              "Role family": p.get("role_family"), "Level": p.get("level"), "Location": p.get("location"),
                              "Experience": p.get("years_experience"), "Certifications mentioned": ", ".join(p.get("certifications_mentioned", []) or []),
                              "URL": p.get("url"), "Date accessed": p.get("date_accessed")})
    if jm_rows:
        end = write_table(ws, list(jm_rows[0].keys()), jm_rows)
        ws.auto_filter.ref = f"A1:I{end}"
        if post_rows:
            ws.cell(row=end + 2, column=1, value="Job postings analysed (sources)").font = Font(name="Arial", size=11, bold=True)
            write_table(ws, list(post_rows[0].keys()), post_rows, start_row=end + 3)
        ws.freeze_panes = "B2"
    else:
        ws["A1"] = "Job-market research pending - rerun build_all.py after the job-market JSON files are written."

    ws = wb.create_sheet("Unverified & Excluded")
    ex = [{"Key": r["key"], "Resource Name": r["name"], "Direct URL": r["url"], "Status": r["status"],
           "Reason": r["exclude_reason"] or (r["ver"].get("error") or r["ver"].get("result") or "not verified"),
           "Was core candidate?": "No (reserve)" if r["is_reserve"] else "Yes (replaced from reserve)"} for r in d["excluded"]]
    write_table(ws, list(ex[0].keys()), ex)

    ws = wb.create_sheet("Deprecations & Changes")
    dep = [{"ID": c.get("id"), "Technology": c.get("technology"), "Category": c.get("category"), "Change": c.get("change"),
            "Status": c.get("status"), "Announced": c.get("announced"), "Effective": c.get("effective"),
            "Replacement / action": c.get("replacement_or_action"), "Impact on learners": c.get("impact_on_learners"),
            "Source URL": c.get("source_url"), "Confidence": c.get("confidence")} for c in d["deps"].get("changes", [])]
    if dep:
        end = write_table(ws, list(dep[0].keys()), dep)
        ws.auto_filter.ref = f"A1:K{end}"; ws.freeze_panes = "C2"

    resource_sheet(wb, "Additional Verified", d["extra"]) if d["extra"] else None
    wb.calculation.fullCalcOnLoad = True
    out = os.path.join(core.ROOT, "00_Master_Research", "Complete_Resource_Catalogue.xlsx")
    wb.save(out)

    csv_out = os.path.join(core.ROOT, "00_Master_Research", "Complete_Resource_Catalogue.csv")
    rows = [core.row(r) for r in core_recs]
    with open(csv_out, "w", newline="", encoding="utf-8-sig") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        w.writeheader(); w.writerows(rows)
    return out, csv_out, [s.title for s in wb.worksheets]
