# Lesson Writing Guide (Phase 5-6)

> For anyone writing lessons, labs and exercises. **The reference example is C01-L01**: `02_Courses/01_IT_Fundamentals/lessons/L01_What_A_Computer_Does_With_Data_And_Instructions.md` with its `exercises/L01_*.md`, `labs/LAB01_*/` and `diagrams/C01-D01_*.mmd`. Match its depth, tone and structure.
> Binding rules: `../00_Research_Analysis/Curriculum_Design_Principles.md`. Template: `Lesson_Template.md`. Lab packaging: `../03_Practical_Labs/Lab_Automation_Standard.md`.

## 1. Files per lesson

| File | Content |
|---|---|
| `lessons/Lxx_<Title_Words>.md` | The lesson: YAML front matter + the 14 sections in order (headings exactly `## 1. Lesson introduction` ... `## 14. Further learning`) |
| `exercises/Lxx_answers.md` | Knowledge-check answers with explanations |
| `exercises/Lxx_hints.md` | Graded hints for the practical assignment (collapsible `<details>`) |
| `exercises/Lxx_solution.md` | Reference solution and marking notes |
| `labs/LABxx_<Title_Words>/README.md` + `lab.yaml` (+ `setup.sh`, `solution.sh`, `check.sh`, `cleanup.sh`, `files/` when automatable) | The lab |
| `diagrams/<Diagram-ID>_<Title_Words>.mmd` | Mermaid source of each diagram listed in the syllabus, also embedded in the lesson |

IDs, titles, levels, types, objectives, topics, labs and diagrams come **from `syllabus.yaml`**. Don't change them in the lesson; if the syllabus is wrong, note it in your report instead.

## 2. Writing standard

- **Teach, don't summarise.** A beginner must be able to understand and do the lesson without any external resource. Typical length 3,000-7,000 words.
- **Problem first** (section 1), **terms before use**, an analogy only if followed by the accurate explanation.
- **Cover every topic** listed for the lesson in the syllabus; every objective must be taught and assessed (knowledge check or assignment).
- **Original:** own words, own examples (use Brewbase where it fits), own diagrams. No copying or close paraphrase of any source; quotations under 15 words with attribution only when exact wording matters.
- **Current:** follow the DEP notes in the syllabus and `00_Master_Research/Deprecated_And_Changed_Technologies.md`; add a short "What changed" note when learners may meet older instructions.
- **Accurate numbers:** every calculation, size, port, default and command output must be checked. Run what can be run (Python, Git Bash, calculators) and compute everything else explicitly. If something cannot be verified here, say so in your report rather than guessing.
- **Commands** state the OS they are for; show expected output in a separate `text` block; explain the important flags; include common errors and how to debug them.
- **Real-world examples** are illustrative scenarios; no unsupported claims about named companies.
- **Knowledge check:** at least 6 questions mixing multiple choice, conceptual, scenario and practical; answers only in `exercises/Lxx_answers.md`.
- **Assignment:** realistic task, testable acceptance criteria, hints and solution in separate files.
- **Further learning:** 2-4 items from the course's `further_reading` keys (look up name/URL/publisher in `site/src/data/resources.json`); optional by definition.
- **Front matter:** `status: draft`, `validated_on: null`. Never claim a lab or command was executed in CI or on a VM unless it was.

## 3. Labs

- Follow `Lab_Automation_Standard.md`. Linux command labs that can run on a clean Ubuntu 24.04 machine should be `automation: full` with working `setup.sh`, `solution.sh`, `check.sh`, `cleanup.sh` (Bash, `set -euo pipefail`, non-interactive, idempotent where possible). `check.sh` prints `PASS ...`/`FAIL ...` lines and exits non-zero on any failure.
- Broken-start labs (`troubleshooting_scenario: true` in the syllabus): `setup.sh` injects the fault, `lab.yaml` sets `broken_start: true`, and `check.sh` must fail after setup and pass after the solution.
- GUI, hypervisor, Windows, macOS or account-based labs are `manual` (or `partial`) with a `reason`.
- Scripts must never need secrets, never call paid services, and must clean up after themselves.
- Lab steps that the learner performs inside a VM use the VM names from earlier lessons (C01 uses an Ubuntu 24.04 Desktop VM; C02 builds `ubu1` and `rocky1`).

## 4. Diagrams

Mermaid only (`flowchart`, `sequenceDiagram`, `stateDiagram-v2`, `classDiagram`, `erDiagram`). The first line of the source is `%% <ID> <Title>`; the second is `%% Used in: <lesson>. Alt text: <one or two sentences>`. In the lesson, follow the diagram with an italic caption, a numbered flow explanation and the alt text.

## 5. Check before you finish

```bash
python 28_Curriculum_Development/_tools/check_lessons.py --course C01
```

It verifies front matter against the syllabus, the 14 sections, diagram blocks and sources, exercise files and lab packaging. Fix every error. Also bash-syntax-check scripts: `bash -n script.sh`.

## 5a. Writing large files (for AI authors)

Never write more than about 12 KB (~1,800 words) in a single tool call. Create a lesson with its front matter and sections 1-4, then append the remaining sections in further chunks. Very long single writes have stalled authoring agents (2026-11-12) and lost all their work.

## 6. Report

When done, report per lesson: words, lab automation level, what you verified by running it (and how), what you could not verify, and any syllabus problems found.
