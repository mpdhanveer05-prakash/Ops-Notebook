# Executive Summary

> Research completed 2026-11-11 · DevOps, SRE, Platform, Cloud, DevSecOps, Infrastructure and Cloud DevOps engineering · Scope: research and resource collection only (no website design)

## Headline numbers

| Measure | Result |
|---|---|
| Candidate resources evaluated | 329 (250 core + ranked reserves) |
| Unique URLs checked (resources + supporting links) | 424 |
| **Core resources independently verified** | **250** (target met) |
| Additional verified reserves (outside the core) | 69 |
| Unverified / excluded (retired or not verifiable) | 10 |
| Completely free | 227, plus 3 with free content where cloud usage may cost |
| Freemium / paid | 19 freemium · 1 paid (Team Topologies; free key-concepts pages) |
| Theoretical / practical / combined | 80 / 82 / 88 |
| Official documentation · standards & frameworks | 91 · 18 |
| Dedicated hands-on labs/platforms · resources with built-in practice | 19 (+1 project challenge) · 81 |
| GitHub repositories / project resources | 20 (+ 24 authored portfolio projects) |
| Books · research papers/whitepapers | 14 · 9 |
| Courses · video courses | 22 · 7 |
| Engineering blogs, case studies, conferences, community | 14 (+ case-study repos such as Dan Luu's post-mortems and How They SRE) |
| Job postings analysed | 381 (276 international from 95 companies; 105 India from 67 companies) |
| Certifications verified against official pages | 93 (54 fully, 37 partially, 2 unverifiable) |
| Deprecations / platform changes verified | 85 technology changes · 35 platform-status checks |

Official documentation exceeds the 25-35 target on purpose. The brief requires an authoritative documentation source for every major technology (Prometheus, Argo CD, Trivy, Vault and so on), and those are free, maintained and primary. All other categories fall within their target ranges.

## Career-path coverage

Seven roadmaps (Stage 1 absolute fundamentals to Stage 7 job readiness) are in [26_Career_Learning_Paths](../26_Career_Learning_Paths/README.md). Number of core resources tagged to each career: DevOps 207, Platform 196, Cloud DevOps 177, SRE 169, DevSecOps 122, Cloud 119, Infrastructure 102. Stages 1-2 are shared by all paths.

## Key findings

1. **The real core is narrower than the hype.** In both markets the consistently required skills are Kubernetes (59% of international, 76% of Indian postings), Python (60% / 67%), a major cloud (AWS 49% / 58%), Terraform (36% / 62%), troubleshooting, incident response and networking. Learn these first; specialise later.
2. **India vs international.** Indian postings ask for Terraform, Jenkins, Azure and networking more often, and IT-services roles are templated, tool-led and the main place certifications appear. International roles weigh Go (55%), distributed systems and system design more heavily, and entry-level roles are scarce in both markets.
3. **Certifications are accelerators, not requirements.** None of the 381 postings made one mandatory. They help most in Indian IT services and consulting pipelines.
4. **Many tutorials are now outdated.** The community ingress-nginx controller was retired (no patches since March 2026). Play with Docker and Play with Kubernetes shut down on 2026-03-01. Free Microsoft Learn sandboxes are gone. Google Cloud Skills Boost became Google Skills. AWS changed its free tier for new accounts (July 2025). The GitHub Actions Node 20 runtime and Jaeger v1 have both been removed or reached end of life. See [Deprecated_And_Changed_Technologies.md](Deprecated_And_Changed_Technologies.md).
5. **The free ecosystem is strong enough** to go from zero to job-ready at near-zero cost. Free courses (Linux Foundation, Cisco NetAcad, MIT, Harvard CS50) cover the theory, and free labs and sandboxes (Killercoda, iximiuz Labs free tier, Red Hat labs, VMware HOL, SadServers, OWASP Juice Shop) cover the practice. Every portfolio project can be built locally or within free tiers.

## Deliverables

All files are in `C:\Users\dhanveerp\Pictures\DevOps`:

- `00_Master_Research/` - this summary, `Complete_Resource_Catalogue.xlsx` (24 sheets: the 20 requested plus Summary, Unverified & Excluded, Deprecations & Changes, Additional Verified), `.csv`, `.md`, `Research_Methodology.md`, `Source_Verification_Log.md`, `Job_Market_Skills_Analysis.md` (plus detailed India and International reports), `Deprecated_And_Changed_Technologies.md`, `Progress_Tracker.md`, and `_build/` (data, scripts and raw JSON for reproducibility)
- `01`-`20` module guides: overview, concepts, ordered resources, exercises, projects, career relevance, core vs optional, outdated-tutorial warnings
- `21` labs · `22` projects (24 projects, beginner to advanced) · `23` books & papers · `24` case studies · `25` interview preparation · `26` seven career paths · `27` certifications (catalogue + guide)

## Research gaps and caveats

- **Verification method:** 9 core URLs (OverTheWire, Brendan Gregg, Netflix TechBlog, Spotify Engineering, Red Hat docs and others) block automated access or fail certificate-chain validation on this machine. They were corroborated through the search index rather than fetched directly, and this is recorded per resource.
- **Advanced depth:** only 14 resources are strictly "Advanced" (67 more are intermediate-advanced). Senior specialisations such as eBPF, multi-cluster management and large-scale capacity modelling are thinner.
- **Cloud balance:** AWS, Azure and GCP have 7, 8 and 5 dedicated entries respectively, plus cloud-specific items in other modules. Vendor documentation hubs make this sufficient, but structured free Azure/GCP courses are fewer since the sandboxes were removed.
- **Not covered:** MLOps / AI-platform engineering (emerging in about a third of postings) and non-English resources (for example Hindi-language courses).
- **Job-market samples:** both are one-day snapshots skewed towards companies with public applicant-tracking APIs. Naukri and LinkedIn limited automated access, and India company-group sub-samples are small.
- **Volatile details:** certification prices are only partially published (AWS is the only vendor with official INR prices), and free tiers and course availability change. Re-run `verify_urls.py` before publishing.
