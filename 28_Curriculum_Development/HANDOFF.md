# Session Handoff

> For whichever Claude session (desktop chat or terminal) picks up this work next. Read this, then `Progress_Tracker.md`.
> Rule: only ONE session writes to `02_Courses/` at a time. Before starting, check the "Active session" line below and the newest file times.

## Ownership from 2026-11-12 06:10 IST (supersedes the C01 table below)

| Session | Owns | Must not touch |
|---|---|---|
| **Terminal** (resumes 08:40 IST) | **C02 Linux Administration** (started 04:00; L07 partial), the website (`site/`), commits of its own work | `02_Courses/04_Networking/`, `03_Practical_Labs/scenario_bank/netlab/` |
| **Desktop chat** | **C04 Networking** and the shared `netlab` toolkit (`03_Practical_Labs/scenario_bank/netlab/`) | `02_Courses/02_Linux_Administration/`, `site/` |

Each session commits only its own folders (`git add <its paths>`), never `git add -A`, so neither commits the other's half-finished files. The next course after C02 and C04 is decided by whichever session finishes first; it records the claim here before starting.

**Status log**
- 2026-11-12 ~08:45 IST, Terminal: resumed C02 with four authors (L01-L06, L07-L12, L13-L19, L20-L25), chunked writes per Lesson_Writing_Guide §5a. Website work since the C01 commit: browser drills (DRILL-NUMBERS, DRILL-SUBNET) and the YAML/JSON checker (CHK-YAML), committed in e5afdb9. Will not touch C04 or netlab.
- 2026-11-12 ~14:05 IST, Terminal: C02 at 15/25 lesson files (L03, L11, L16 incomplete); authors resumed for L03-lab, L04-L06, L11-L12, L16-L19, L23-L25. Website: SQL playground, SLO drills and systemd unit checker committed in 5b2e5da.
- 2026-11-12, Terminal: **C02 complete in draft (25/25)** and committed. Next course claim by Terminal: **C06 Bash** (follows C02; C04 stays with Desktop chat).
- 2026-11-12 ~16:10 IST, **Desktop Code session** (a third session; it wrote the site and browser-practice commits e5afdb9/5b2e5da): claims **C09 Git and Version Control** (next unclaimed course in the agreed order). It writes only `02_Courses/09_Git/`, commits only that folder, and from now on leaves `site/`, C02, C04 and C06 to their owners.

- 2026-11-12 night, Terminal: **C06 complete in draft (22/22)** and committed. Terminal's next claim: none yet (check this log before claiming).
- 2026-11-12 night, Terminal: claims **C05 Python** (next unclaimed in order). Writes only `02_Courses/05_Python/` and `site/`.
---

**Earlier (C01, complete and committed in 3a1a909):** desktop chat started C01 lessons at 01:05; the terminal finished them after 03:40.

## Current assignment (C01 lesson writing, Phase 5)

Reference standard: `01_Master_Curriculum/Lesson_Writing_Guide.md`; exemplar C01-L01 (complete).

| Lessons | Owner | State |
|---|---|---|
| L01 | terminal (earlier) | complete |
| L16, L17 | terminal (earlier) | lesson text done; exercises being added by the chat |
| L02, L03, L04 | chat, author A | in progress |
| L05, L06, L07 | chat, author B | in progress |
| L08, L09, L10 | chat, author C | in progress |
| L11, L12, L18 (+ `brewbase-mini` server/client) | chat, author D | in progress |
| L13, L14, L15 | chat, author E | in progress |

How to see what is really finished: `python 28_Curriculum_Development/_tools/check_lessons.py --course C01` (a lesson with no errors and its lab folder present is complete).

## If you are taking over

1. Run the checker above; finish only lessons that fail it, or that have no file.
2. Then: C01 course-level review (consistency between lessons, brewbase-mini reuse), update `Progress_Tracker.md`, and commit.
3. Next course in order: C02 (see Progress_Tracker "Next steps").
4. Update the "Active session" line when you start, and again when you stop.
- 2026-11-13, Terminal: **C05 complete in draft (22/22)**, committed. Not validated on Ubuntu 24.04; LAB21 (systemd) untested. Terminal's next claim: none yet.
- 2026-11-13, Terminal: claims **C16 Cloud Fundamentals** (next unclaimed in order). Writes only `02_Courses/16_Cloud_Fundamentals/`.
- 2026-11-13, Terminal: **C16 complete in draft (27/27)**, committed. Not validated on Linux or any real cloud. Terminal's next claim: none yet.
- 2026-11-13, Terminal: claims **C10 DevOps Fundamentals** (next unclaimed core course). Writes only `02_Courses/10_DevOps_Fundamentals/`.
- 2026-11-13, Terminal: **C10 complete in draft (12/12)**, committed. Research citations (DORA etc.) need checking against current sources. Terminal's next claim: none yet.
- 2026-11-16, Terminal: claims **C12 Docker** (core prerequisite for CI/CD, Kubernetes). Writes only `02_Courses/12_Docker/`.
- 2026-11-16, Terminal: **C12 complete in draft (20/20)**, committed. No Docker command was run (not installed); labs partial with static checks. Terminal's next claim: none yet.
- 2026-11-16, Terminal: claims **C07 PowerShell** (runnable on the Windows authoring machine). Writes only `02_Courses/07_PowerShell/`. C12 lab validation against a real Docker engine is pending (Docker Desktop engine would not start in the terminal session).
- 2026-11-17, Terminal (this session): claims **C11 CI/CD** (next unclaimed core course; needs C09, C10, C12). Writes only `02_Courses/11_CI_CD/`. Will pause for owner approval if account usage reaches 60%.
- 2026-11-17, Terminal (this session): also claims **C15 Kubernetes** and **C13 Terraform & IaC**. Writes only `02_Courses/15_Kubernetes/` and `02_Courses/13_Terraform_And_IaC/`.
- 2026-11-18, Desktop Code session: **C07 PowerShell complete in draft (20/20)**, committed 13deb98. Agents writing remaining lessons for C11, C13, C15 (see per-course counts in Progress_Tracker). Will commit each when agents finish and check_lessons passes.
- 2026-11-18, Desktop Code session: **C15 Kubernetes complete in draft (37/37)**, committed 3257e81. Agents now fixing remaining errors in C11, C13 and writing C04, C09, C08.
- 2026-11-18, Desktop Code session: also claims **C04 Networking** (fix 8 partial lessons + write L03-L25) and **C09 Git** (fix L02/L11 + write L03-L15) and **C08 Go** (write all 15 lessons). Writes only those course folders.
