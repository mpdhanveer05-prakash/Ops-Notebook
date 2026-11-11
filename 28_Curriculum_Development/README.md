# Curriculum Development

Original DevOps, SRE, Cloud, Platform, DevSecOps and Infrastructure engineering curriculum, built on the verified research in `../00_Master_Research` but written by us. External resources appear only as optional further reading.

**Start with [`Progress_Tracker.md`](Progress_Tracker.md)** for what is done, in progress and next.

| Folder | Contents | Phase |
|---|---|---|
| `00_Research_Analysis/` | Research analysis, gap analysis, reference-website analysis, design principles, brief requirements per course | 1-3 |
| `01_Master_Curriculum/` | Course catalogue, dependencies, progression, common foundations, mapping workbook, lesson template, authoring guide, reference application, `_data/` (source data) | 3 |
| `02_Courses/` | 28 course folders: `syllabus.yaml` (source), README, overview, prerequisites, generated syllabus/objectives/further reading; later lessons, labs, exercises, assessments, diagrams | 4-6 |
| `03_Practical_Labs/` | Lab index (generated) and, later, shared environment setup guides | 6 |
| `04_Projects/` | 24 project specifications (P01-P24) | 7 |
| `05_Original_Diagrams/` | Diagram index (generated); Mermaid sources live in course folders | 5 |
| `06_Assessments/` | Skill validation index (generated); job-readiness assessments later | 9 |
| `07_Career_Roadmaps/` | Seven detailed career roadmaps | 8 |
| `08_Interview_Preparation/` | Levelled interview bank and scenarios | 9 |
| `09_Further_Reading/` | Curated cross-course reading lists | 10 |
| `10_Content_Quality_Reviews/` | Review checklist and log | 10 |
| `_tools/` | `build_curriculum.py`: validates syllabuses and generates derived files | – |

## Regenerate derived files

```bash
python 28_Curriculum_Development/_tools/build_curriculum.py
```

Requires Python 3 with `pyyaml` and `openpyxl`.
