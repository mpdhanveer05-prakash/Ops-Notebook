"""Render Job_Market_Analysis_International.md from the agent's JSON (the agent saved data but stopped before writing the report)."""
import json
from collections import Counter

d = json.load(open("job_market_international.json", encoding="utf-8"))
e = lambda s: str(s or "").replace("|", "/").replace("\n", " ")
P = d["postings"]
t = f"# International Job Market Analysis (DevOps / SRE / Platform / Cloud / DevSecOps / Infrastructure)\n\n> Research date: {d['research_date']} · {d['total_postings_analysed']} postings analysed from {len({p['company'] for p in P})} companies · Rendered from `_build/job_market_international.json`\n\n"
t += f"## Method\n\n{e(d['method'])}\n\n## Sample\n\n"
t += "| Role family | Postings |\n|---|---|\n" + "\n".join(f"| {k} | {v} |" for k, v in Counter(p["role_family"] for p in P).most_common()) + "\n\n"
t += "| Level | Postings |\n|---|---|\n" + "\n".join(f"| {k} | {v} |" for k, v in Counter(p["level"] for p in P).most_common()) + "\n\n"
t += "Top countries: " + ", ".join(f"{k} ({v})" for k, v in Counter(p["country"] for p in P).most_common(10)) + "\n\n"
t += "## Skill frequency (all postings)\n\n| Skill | Category | Postings | % | Classification | Notes |\n|---|---|---|---|---|---|\n"
for s in sorted(d["skill_frequency"], key=lambda s: -(s.get("pct") or 0)):
    t += f"| {e(s['skill'])} | {e(s.get('category'))} | {s.get('count')} | {s.get('pct')} | {e(s.get('classification'))} | {e(s.get('notes'))[:160]} |\n"
t += "\n## Certifications mentioned\n\n| Certification | Mentions | Typical wording | Notes |\n|---|---|---|---|\n"
t += "\n".join(f"| {e(c['certification'])} | {c['mentions']} | {e(c['typical_wording'])} | {e(c.get('notes'))} |" for c in d["certification_signal"]) + "\n\n"
t += "## Level expectations\n\n" + "\n".join(f"- **{e(l['level'])}** ({e(l['years'])}): {e(l['expectations'])}" for l in d["level_expectations"]) + "\n\n"
t += "## Interview topics (official and community sources)\n\n" + "\n".join(f"- **{e(x['topic'])}:** {e(x['details'])} ([source]({x['source_url']}))" if x.get("source_url") else f"- **{e(x['topic'])}:** {e(x['details'])}" for x in d["interview_topics"]) + "\n\n"
t += "## Hype vs hiring\n\n" + "\n".join(f"- **{e(h['technology'])}:** {e(h['observation'])}" for h in d["hype_vs_hiring"]) + "\n\n"
t += "## Industry reports used\n\n" + "\n".join(f"- [{e(r['name'])}]({r['url']}) - {e(r['publisher'])}, {e(r['date'])}: " + "; ".join(e(k) for k in r.get("key_findings", [])[:4]) for r in d["market_reports"]) + "\n\n"
t += "## Companies not accessible\n\n" + "\n".join(f"- {e(c['company'])}: {e(c['reason'])}" for c in d["companies_not_accessible"]) + "\n\n"
t += f"## Limitations\n\n{e(d['limitations'])}\n\n## Sources: postings analysed\n\n| Company | Role | Family | Level | Location | Years | Accessed |\n|---|---|---|---|---|---|---|\n"
t += "\n".join(f"| {e(p['company'])} | [{e(p['role_title'])}]({p['url']}) | {e(p['role_family'])} | {e(p['level'])} | {e(p['location'])[:40]} | {e(p.get('years_experience'))} | {p.get('date_accessed')} |" for p in P) + "\n"
open("../Job_Market_Analysis_International.md", "w", encoding="utf-8").write(t)
print("written", len(t))
