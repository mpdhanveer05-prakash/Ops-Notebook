"""Run the full build: Excel/CSV, Markdown deliverables, verification log and stats."""
import json
from collections import Counter

import build_md
import build_xlsx
import core
import export_site_data


def verification_log(d):
    recs = d["recs"]
    res = Counter(r["ver"].get("result", "UNCHECKED") for r in recs)
    meth = Counter(r["method"] for r in d["core"])
    t = build_md.header("Source Verification Log", "Every URL opened and checked; evidence recorded per resource")
    t += ("## Method\n\n1. **Automated HTTP check** (`verify_urls.py`, Python standard library): GET each URL with redirects followed; record HTTP status, final URL, "
          "`<title>`/`og:title`, meta description and soft-404 patterns.\n2. **GitHub repositories:** GitHub REST API - existence, `archived` flag, last push date, stars.\n"
          "3. **YouTube videos/playlists:** oEmbed endpoint, which only returns a title for public, available videos.\n"
          "4. **Relevance review:** every captured title was reviewed against the claimed resource; redirects to generic pages were treated as failures "
          "(e.g., the removed Google Cloud deployment-strategies article).\n5. **Fallback for sites that block bots or fail TLS-chain validation on the research machine:** "
          "PowerShell (Windows TLS stack) re-check, then search-index corroboration of the exact URL and current content. Certificate validation was never disabled.\n"
          "6. **Platform status and deprecations** were checked against official announcements (see Deprecated_And_Changed_Technologies.md).\n\n")
    t += f"## Results\n\n- Candidate resources evaluated: **{len(recs)}** (core candidates + ranked reserves)\n"
    t += f"- Unique URLs checked (resource + note links): **{len(d['ver'])}**\n"
    t += "- Results by outcome (resource URLs): " + ", ".join(f"{k}: {v}" for k, v in res.items()) + "\n"
    t += f"- Core catalogue: **{len(d['core'])}** verified resources; additional verified reserves: **{len(d['extra'])}**; unverified/excluded: **{len(d['excluded'])}**\n"
    t += "- Verification methods used for the core: " + ", ".join(f"{k or 'n/a'}: {v}" for k, v in meth.items()) + "\n\n"
    t += "## Replacements made\n\n" + "\n".join(f"- `{a}` -> `{b}` ({d['byk'][b]['name']})" for a, b in d["replacements"]) + "\n\n"
    t += "## Unverified / excluded\n\n| Key | Resource | Status | Reason |\n|---|---|---|---|\n"
    t += "\n".join(f"| {r['key']} | {build_md.link(r)} | {r['status']} | {build_md.esc(r['exclude_reason'] or r['ver'].get('error') or 'blocked (403) and not needed for the core')} |" for r in d["excluded"]) + "\n\n"
    t += "## Per-resource evidence (core catalogue)\n\n| ID | Resource | Result | HTTP | Method | Evidence (page title / repo data) | Final URL (if redirected) | Checked |\n|---|---|---|---|---|---|---|---|\n"
    for r in d["core"]:
        v = r["ver"]
        fu = v.get("final_url", "")
        fu = fu if fu and fu.rstrip("/") != r["url"].rstrip("/") else ""
        t += (f"| {r['id']} | {build_md.link(r)} | {v.get('result')} | {v.get('status', '')} | {build_md.esc(r['method'])} | "
              f"{build_md.esc(r['evidence'])[:110]} | {build_md.esc(fu)[:80]} | {r['verified_date']} |\n")
    t += "\n## Supporting links inside notes\n\n" + "\n".join(f"- {u} - {s}" for r in d["core"] for u, s in r["note_urls"]) + "\n"
    build_md.write("00_Master_Research/Source_Verification_Log.md", t)


def stats(d):
    c = d["core"]
    s = {
        "candidates": len(d["recs"]), "core_verified": len(c), "extra_verified": len(d["extra"]), "excluded": len(d["excluded"]),
        "free_fully": sum(1 for r in c if r["cost"] in ("F", "FR")), "free_content_cloud_cost": sum(1 for r in c if r["cost"] == "FC"),
        "freemium": sum(1 for r in c if r["cost"] == "FM"), "paid": sum(1 for r in c if r["cost"] in ("P", "FA")),
        "theoretical": sum(1 for r in c if r["nat"] == "T"), "practical": sum(1 for r in c if r["nat"] == "P"), "combined": sum(1 for r in c if r["nat"] == "C"),
        "official_docs": sum(1 for r in c if r["type"] == "DOC"), "standards": sum(1 for r in c if r["type"] == "STD"),
        "labs_platforms": sum(1 for r in c if r["type"] == "LAB"), "with_hands_on": sum(1 for r in c if r["lab"] == "Y" or r["type"] in ("LAB", "PROJ")),
        "repos_projects": sum(1 for r in c if r["type"] in ("REPO", "PROJ")), "books": sum(1 for r in c if r["type"] == "BOOK"),
        "papers": sum(1 for r in c if r["type"] == "PAPER"), "courses": sum(1 for r in c if r["type"] in ("COURSE",)), "videos": sum(1 for r in c if r["type"] == "VIDEO"),
        "blogs_conf": sum(1 for r in c if r["type"] in ("BLOG", "CONF", "COMM")), "archived": sum(1 for r in c if r["status"] == "Archived"),
        "by_type": Counter(core.TYPE[r["type"]] for r in c), "by_level": Counter(core.LEVEL[r["lvl"]] for r in c),
        "by_career": Counter(x for r in c for x in core.careers_of(r)), "by_module": Counter(r["mod"] for r in c),
        "unique_urls": len(d["ver"]),
    }
    json.dump(s, open(core.BUILD + "/stats.json", "w"), indent=1, default=dict)
    return s


if __name__ == "__main__":
    d = core.load()
    x, c, sheets = build_xlsx.build(d)
    build_md.build(d)
    verification_log(d)
    s = stats(d)
    export_site_data.export(d)  # JSON for the website (site/src/data)
    print("xlsx:", x); print("sheets:", len(sheets), sheets)
    print(json.dumps({k: v for k, v in s.items()}, indent=0, default=dict))
