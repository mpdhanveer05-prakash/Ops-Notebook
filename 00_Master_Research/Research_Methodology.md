# Research Methodology

> Research date: 2026-11-11 · Scope: learning resources for DevOps, SRE, Platform, Cloud, DevSecOps, Infrastructure and Cloud DevOps engineering, from absolute beginner to job-ready

## Objective

Identify 200-250 high-quality, verifiable learning resources (target 250), classify them for a free learning platform, map them to seven career paths, and validate the curriculum against current job descriptions in India and internationally. Quality, technical depth, progression and employability were prioritised over volume.

## Phases

| Phase | What was done | Output |
|---|---|---|
| 1. Skill-domain mapping | The 18 required modules were broken into concepts and mapped to the seven careers | `content_modules*.py`, module READMEs |
| 2. Discovery | 329 candidate resources across official documentation, standards bodies (NIST, OWASP, CIS, CNCF), free courses (Linux Foundation, Microsoft Learn, AWS Skill Builder, Cisco NetAcad, freeCodeCamp, university OCW), labs, GitHub projects, books/papers and engineering blogs (global and Indian) | `_build/data/res_*.txt` |
| 3. Validation | Every URL opened automatically (HTTP GET, GitHub API, YouTube oEmbed); titles reviewed for relevance; blocked/TLS-failing sites re-checked with the Windows TLS stack and search-index corroboration; platform status and deprecations checked against official announcements | `verify_urls.py`, `verification_results.json`, `Source_Verification_Log.md`, `Deprecated_And_Changed_Technologies.md` |
| 4. Classification | 21 required fields per resource; coded type, level, careers, theory/practice, cost model, registration, labs, certification, stage | `Complete_Resource_Catalogue.*` |
| 5. Curation | Duplicates rejected (unique keys and URLs enforced by the build); weaker or overlapping items moved to a ranked reserve; retired items excluded; core capped at 250 | `reserve_keys.txt`, `status_overrides.txt` |
| 6. Learning paths | Seven role paths x seven stages with resources, projects and exit criteria; common core vs specialisation identified | `26_Career_Learning_Paths/` |
| 7. Market validation | Real job descriptions from company applicant-tracking systems (international and India), industry reports and official interview-prep pages | `Job_Market_Analysis_*.md`, `Job_Market_Skills_Analysis.md` |
| 8. Deliverables | Folder structure, Markdown guides, Excel (24 sheets), CSV, Markdown catalogue generated from one source of truth | `build_all.py` |
| 9. Review | Build-time checks for duplicate keys/URLs and missing references; coverage counts per module; failed and replaced items logged | `Source_Verification_Log.md` |

## Selection criteria

1. **Authority:** official documentation or standards bodies preferred for concepts and reference.
2. **Practicality:** for every major technology, at least one conceptual resource, one authoritative doc, one hands-on resource and one project or implementation example (see the coverage line in each module README).
3. **Cost:** free first. Freemium and paid resources are labelled and never counted as "completely free". Only one paid item is in the core (Team Topologies, with free key-concepts pages); other paid books (DDIA, The Phoenix Project) are in the reserve with free alternatives.
4. **Currency:** maintained resources preferred; GitHub last-commit dates recorded; dated-but-foundational items (e.g., the 2016 Borg/Omega paper, the 2013 HPBN book) are labelled; tutorials affected by 2023-2026 changes are flagged.
5. **Uniqueness:** no duplicate URLs; overlapping tutorials were rejected in favour of the strongest one.
6. **Audience fit:** coverage from absolute beginner (Crash Course CS, Linux Journey) to senior specialist (MIT 6.5840, Kubebuilder, SLSA).

## Verification rules applied

- No resource is listed because of a search-result title alone. Every URL was fetched; where a site blocked automated access (HTTP 403) or failed certificate-chain validation on the research machine, the exact URL and its current content were corroborated through the search index, and the method is recorded per resource.
- Certificate validation was **never disabled**.
- Redirects to generic pages count as failures (the Google Cloud "deployment and testing strategies" article was removed and replaced).
- Retired platforms (Katacoda, Play with Docker, Play with Kubernetes, LFS169) are excluded and listed in the Unverified & Excluded sheet.
- Prices and free tiers change frequently; re-verify before publishing on a live platform.

## Limitations

- Free-tier terms, certification prices and course availability can change after 2026-11-11.
- Job-description samples come from publicly accessible applicant-tracking systems; LinkedIn/Naukri and some Workday career sites block automated access, so the samples are skewed towards companies with public APIs (see each job-market report's limitations section).
- Video-course recording dates are noted where content may lag current tool versions.
- Reproducing the build: `cd 00_Master_Research/_build && python verify_urls.py && python build_all.py` (Python 3.13 + openpyxl).
