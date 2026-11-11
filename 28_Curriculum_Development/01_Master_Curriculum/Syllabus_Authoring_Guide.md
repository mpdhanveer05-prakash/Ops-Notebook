# Syllabus Authoring Guide (Phase 4)

> For anyone writing a course syllabus in `02_Courses/<folder>/`. Read first:
> 1. `../00_Research_Analysis/Curriculum_Design_Principles.md` (binding rules, **topic ownership §4**, lab tiers §5, IDs §2.2)
> 2. `_data/courses.yaml` (your course's scope, prerequisites, path roles, projects) and `../00_Research_Analysis/Course_Requirements_From_Brief.md` (every topic and practical item the brief requires for your course: all must be covered)
> 3. `Reference_Application.md` (Brewbase, used by labs)
> 4. `../00_Research_Analysis/Curriculum_Gap_Analysis.md` (gaps for your course)
> 5. Research for your course: `../../<research module folders>/README.md` (listed under `research_modules`), `../../00_Master_Research/Deprecated_And_Changed_Technologies.md`, `../../00_Master_Research/Job_Market_Skills_Analysis.md`
> 6. Resource keys for further reading: `../../site/src/data/resources.json` (`key`, `name`, `module`, `level`, `inCore`)

A syllabus is the **complete design** of a course: modules, every lesson with measurable objectives and topics, every lab, diagrams, assessments and further reading. Lessons are written later from it, so it must be specific enough for a lesson author to start without guessing.

## Files you write (per course)

| File | Written by | Content |
|---|---|---|
| `syllabus.yaml` | **you** | Machine-readable course design (schema below). Source of truth. |
| `README.md` | **you** | Course landing page: one-paragraph pitch, who it is for, what you will be able to do, how the course is organised (module list), time, environment needed, how to study it, status. 60-120 lines. |
| `Course_Overview.md` | **you** | Narrative: the problem space and why it matters, where it sits in the curriculum (before/after), what the job market says (cite the percentages from the research), what learners build, how the course is taught (theory/practice balance, lab tiers, Brewbase use), what is deliberately out of scope and which course owns it, currency notes (retired/renamed tech). 80-160 lines. |
| `Prerequisites.md` | **you** | Required and recommended prior knowledge, each mapped to the lesson IDs that teach it; a 10-question self-assessment with an answer key and "if you got fewer than N right, take X first"; hardware/software/accounts needed; skip guidance for experienced learners (which modules they can test out of). |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | **generated** from `syllabus.yaml` by `_tools/build_curriculum.py` | Do not write these by hand. |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | later phases | Create the empty folders only (each with a `.gitkeep`). |

## `syllabus.yaml` schema

```yaml
course:
  id: C15                       # from courses.yaml
  title: Kubernetes Engineering
  status: draft
  version: 0.1
  last_updated: 2026-11-11
  entry_level: intermediate     # foundation|beginner|intermediate|advanced|specialist
  exit_level: advanced
  estimated_hours: 90           # honest total: reading + labs + assignments (not projects)
  summary: >-                   # 2-4 sentences
  audience: [ "..." ]           # 3-6 bullets: who should take it
  outcomes:                     # 6-12 course-level outcomes, measurable verbs, each tagged with competency level
    - {id: C15-O1, text: "Deploy and expose a multi-service application on Kubernetes using Deployments, Services and Gateway API routes", level: junior}
  prerequisites:
    required: [C12, C04-L05]    # course IDs or lesson IDs (other courses' lesson IDs are fine: they are checked later)
    recommended: [C06]
    entry_checks: ["Can you build and run a container image from a Dockerfile?", "..."]
  environment:
    tiers: [local-k8s, cloud-paid]        # lab tiers used in this course
    baseline: "kind 0.x on Docker; kubectl matching the cluster minor"   # what learners install
    total_cost: "Free (all core labs local). Optional managed-cluster lab: ~USD 3-5 if deleted the same day."
  modules:
    - id: C15-M1
      title: Why orchestration and how Kubernetes thinks
      summary: >-
      lessons:
        - id: C15-L01
          title: From containers to orchestration
          level: intermediate
          type: concept            # concept|hands-on|mixed
          minutes: 75              # reading + in-lesson lab
          prerequisites: [C12-L09] # lesson IDs (any course) or course IDs
          objectives:              # 3-6, measurable
            - Explain the problems that appear when running containers on many hosts by hand
          topics:                  # concrete subtopics the lesson must cover (6-15 items)
            - desired state vs imperative commands
          lab:                     # null for pure concept lessons; otherwise:
            id: C15-LAB01
            title: Create a local multi-node cluster with kind
            tier: local-k8s
            cost: Free
            summary: >-            # what the learner does and what proves success
          troubleshooting_scenario: false   # true if the lab starts from a broken environment
          browser:                 # optional: zero-setup version in the learner's browser (free, serverless); see Browser_Practice_Strategy.md
            runtime: linux         # linux|linux-net|python|sql|simulation|checker|drill
            mode: practice         # full = whole lab in the browser; practice = companion to the real lab
            engine: null           # required for simulation/drill/checker, e.g. SIM-K8S, DRILL-SUBNET, CHK-YAML
            summary: "What the learner does in the browser"
          diagrams:
            - {id: C15-D01, title: Kubernetes control loop, kind: flow}   # kind: flow|architecture|sequence|state|topology|concept
          job_market: [kubernetes]          # skill tags from the job-market analysis this lesson serves (optional)
          deprecations: []                  # DEP ids relevant to this lesson
          owner_links: []                   # lessons in OTHER courses this lesson refreshes instead of re-teaching
  assessments:
    knowledge: >-                  # how lesson knowledge checks are used in this course (1-3 sentences)
    skill_validations:             # 2-5 per course, environment-based, at least one troubleshooting
      - id: C15-SV1
        title: Deploy and expose an application
        level: junior              # beginner|junior|intermediate|senior|specialist
        format: "60-minute hands-on task on a provided kind cluster"
        task: >-
        pass_criteria: ["kubectl rollout status succeeds", "..."]
    final: >-                      # optional capstone assessment for the course
  projects: [P10, P15, P16]        # optional: project IDs this course owns or directly prepares for (may be empty)
  further_reading: [k8s_docs, learnk8s_troubleshooting]   # research keys only (validated); 5-20, best first
  deprecations: [DEP-04, DEP-02]   # all DEP ids that matter to this course
  open_questions: []               # things you need from other courses, unresolved scope decisions, research gaps
```

## Quality bar for a syllabus

- **Coverage:** every topic in the course `scope` (courses.yaml) appears in some lesson's `topics`, unless `Curriculum_Design_Principles.md` §4 gives it to another course (then add an `owner_links` refresher).
- **Granularity:** a lesson is one meaningful capability, usually 60-180 minutes. No one-paragraph lessons, no 6-hour mega-lessons. Typical course: 4-9 modules, 12-40 lessons depending on breadth. Do not pad.
- **Practice:** most lessons that teach a tool have a lab. At least one `troubleshooting_scenario: true` lab per module for technical courses from module 2 on. Labs are local-first (tier rules in the principles §5).
- **Objectives:** measurable verbs. Each module has at least one objective at the course's exit level.
- **Sequence:** lesson prerequisites only point backwards (earlier lessons in this course) or to other courses' lessons/courses.
- **Currency:** use current tools; reference `DEP-nn` IDs where relevant (see `Deprecated_And_Changed_Technologies.md` / `site/src/data/deprecations.json`).
- **Job market:** spend depth where postings do (see `Job_Market_Skills_Analysis.md`); say so in `Course_Overview.md`.
- **Realism:** labs and scenarios use Brewbase where it fits, with costs and cleanup for cloud tiers.
- **Originality:** our own lesson design; no copying another course's structure or titles.
- **Honesty:** status stays `draft`. Never claim anything was tested.

## Validate

```bash
python 28_Curriculum_Development/_tools/build_curriculum.py --check    # schema, IDs, keys, DEP ids, prerequisites
python 28_Curriculum_Development/_tools/build_curriculum.py            # also generates the derived Markdown files
```
