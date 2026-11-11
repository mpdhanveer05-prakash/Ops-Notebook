# Progress Tracker

> Persistent record of research batches (2026-11-11)

| Phase | Status | Notes |
|---|---|---|
| 1. Skill-domain mapping (18 modules) | Done | All modules 01-20 have authored guides; none omitted |
| 2. Resource discovery | Done | 329 candidates in 11 data batches (`_build/data/res_*.txt`) |
| 3. Validation | Done | 424 unique URLs checked; 44 moved URLs corrected and re-verified; 9 bot/TLS-blocked core URLs corroborated via search index |
| 4. Classification | Done | 21 required fields + module, verification method and evidence |
| 5. Curation & dedupe | Done | Core = 250; 69 verified reserves; 10 excluded (retired/unverified) |
| 6. Career learning paths | Done | 7 paths x 7 stages with exit criteria |
| 7. Job-market validation | Done when both job-market reports are present | International and India agents (applicant-tracking-system APIs + reports) |
| 8. Deliverables | Done | Excel (24 sheets), CSV, Markdown catalogue, 28 folders populated |
| 9. Review | Done | Build checks: unique keys/URLs, missing references, per-module coverage |

## Batches

| Batch | File | Modules |
|---|---|---|
| 1 | res_01_foundations_linux.txt | 01, 02 |
| 2 | res_03_networking.txt | 03 |
| 3 | res_04_programming_git.txt | 04, 05 |
| 4 | res_06_cicd.txt | 06 |
| 5 | res_07_containers.txt | 07 |
| 6 | res_08_kubernetes.txt | 08 |
| 7 | res_09_iac.txt | 09 |
| 8 | res_10_cloud_finops.txt | 10, 11, 12, 19 |
| 9 | res_13_devsecops.txt | 13 |
| 10 | res_14_observability_sre.txt | 14, 15 |
| 11 | res_16_platform_infra.txt | 16, 17 |
| 12 | res_18_distributed_production.txt | 18, 20 |
| 13 | res_21_crosscutting.txt | 21-27 |

## Next steps (suggested, not yet started)

- Re-run `verify_urls.py` monthly; free tiers, certification prices and course availability change often.
- Re-check the reserve list when adding new modules (e.g., AI/MLOps platform engineering).
- Website/platform design was intentionally **not** started, per the brief.
