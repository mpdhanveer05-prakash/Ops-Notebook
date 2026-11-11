# Reference Website Analysis: aiengineeringfromscratch.com

> Phase 2 deliverable · Reviewed 2026-11-11 in a browser (desktop and 375 px mobile)
> Pages inspected: home, catalog, learning paths, roadmap, a setup lesson (`00-setup-and-tooling/01-dev-environment`), an advanced lesson (`14-agent-engineering/01-the-agent-loop`), "How to learn", projects, practice, interviews, glossary, cheat sheets, highlights, one interactive simulation ("Inside an AI agent"), certifications teaser.
> This document describes **educational patterns** only. It does not reproduce the site's text, lessons, diagrams, code or branding, and our platform must not copy them.

## 1. Summary: why it works

The site succeeds because **every lesson has the same shape and ends in evidence**. A learner always knows where they are, what to do next, and how to prove they learned it. Four ideas carry most of the value:

1. **A single spine.** One numbered sequence (20 phases, 542 lessons) with dependencies, and multiple "paths" that reuse the same lessons instead of duplicating them.
2. **A fixed lesson loop.** Problem, then concept, then build it yourself, then use the real tool, then ship something you keep, then exercises, then key terms and further reading.
3. **Proof over completion.** Separate checkpoints ("read / build / run / prove / continue") that the learner marks, kept apart from quiz correctness.
4. **Practice surfaces outside lessons.** Projects with graded stages, a practice bank with automated checks, an interview bank by level, a glossary, cheat sheets and interactive simulations, all linking back to the teaching lesson.

## 2. Analysis by area

| Area | What the site does | Pattern worth reusing | Caution for us |
|---|---|---|---|
| **Learning structure** | Phases → lessons. Each lesson is a folder with the text, runnable code, outputs and a quiz file. Paths (core domains, focused paths, career routes) are *views* over the same lessons. | One canonical lesson set; paths are curated sequences of lesson IDs, never copies. | Our unit is the **course** (28) → module → lesson, because DevOps subjects are tool families, not one linear theory. |
| **Learning progression** | Top-to-bottom dependency graph in four zones; "recommended next" computed from progress; career routes state shared foundations first, then specialist overlays, with time estimates that cover guided lesson time only. | Explicit prerequisites per course and lesson; zones; "do not repeat fundamentals" by sharing foundation courses across paths; honest time estimates. | Their graph is mostly linear. Ours branches earlier (Windows vs Linux tracks, cloud choice). |
| **Lesson presentation** | Header with type (Build / Learn), languages, prerequisites, time. A motto line, then "The Problem", "The Concept" (with an animated figure that can be paused, stepped, expanded and pinned while reading), "Build It", "Use It", "Ship It", "Exercises", "Key Terms" (term, common alias, meaning), "Further Reading". | Problem-first framing; define terms in a table; a figure for each concept, pinned beside the text; time and prerequisites up front. | Our template (master prompt §9) is longer: we add architecture, real-world examples, a full lab, common mistakes, best practices, knowledge check and an assignment. |
| **Practical learning** | "Build It" writes the small version with plain code; "Use It" repeats it with the industry library; "Ship It" leaves a reusable artefact. Learners are told to type, not paste, to run after each step, and to change one value and predict the output. Every lesson shows the exact command to run its code from the repository root. | **Build it small, then use the real tool.** For us: write the shell loop before the systemd timer, the raw `curl` before the SDK, the hand-written manifest before Helm. Show the exact command, working directory and expected output. | DevOps labs need environments (VMs, clusters, cloud accounts). We must state the environment, cost and cleanup, which their laptop-only code doesn't need. |
| **Visual learning** | Animated SVG figures with play, step, expand and a caption that explains the flow; "Pin while reading". Three standalone simulations where you switch a component off and watch the system fail. | One figure per concept, with a flow caption. **"Break the machine" simulations** fit DevOps well: pipelines, clusters and incidents fail in instructive ways. | Our diagrams are authored as Mermaid source first (portable, reviewable); animation is a website concern for later. |
| **Navigation** | Left sidebar of lessons in the phase; breadcrumb; "Lesson N of M"; previous/next with titles; links to the phase list and full catalog; "terms in this lesson" and related cheat sheets at the bottom; full-text search; a skip link. | Lesson N of M; prev/next; related terms and cheat sheets; course-level progress. | Need cross-course links (e.g. a Kubernetes lesson pointing back to the Linux namespaces lesson). |
| **Assessments** | Inline pre-lesson checks (multiple choice with retry); end-of-lesson quiz; checkpoints separate from quiz results; a practice bank whose tasks run in the browser with automated checks (implement / research / train / lab, by difficulty); an interview bank with levels L1-L4, role views and measured scenarios. | **Separate knowledge checks from skill validation** (master prompt §13 asks for the same). Levelled interview questions. Automated checks where possible. | Our skill validation is mostly environment-based (a working server, a passing pipeline, a healthy pod), so checks are scripts the learner runs, plus rubrics. |
| **Projects** | A five-level ladder (starter → builder → ...); each project has ~4 stages and an hour estimate, starter stubs with exact signatures, and a grader that re-checks every earlier stage; filter by role; community submissions. | **Staged projects with a grader per stage.** Levels that each add one new kind of engineering. Role filter. | Our graders validate infrastructure state (e.g. `curl` returns 200, `terraform plan` shows no drift, `kubectl rollout status` succeeds). |
| **User experience** | No account; progress, highlights and notes stay in the browser with an export/import sync file; "How to learn" page explains the lesson loop and what to do when stuck; honest disclaimers (completion ≠ job; not affiliated with vendors). Mobile: no horizontal scroll, sidebar becomes a "Lessons" button, floating highlights control, skip link, `lang` set, `aria-live` regions, reduced-motion styles. | A "How to learn" page; "when you are stuck" routine; vendor-neutral disclaimers; no-account progress. | Accessibility and UX are website work for later; the curriculum must provide the inputs (glossary terms, alt text for every diagram, plain language). |

## 3. Patterns we adopt (mapped to our deliverables)

| # | Pattern | Our implementation |
|---|---|---|
| P1 | Fixed lesson shape | The 14-section lesson template (master prompt §9), in the same order in every lesson. "Build it small, then use the real tool" goes in sections 7-8. |
| P2 | Problem-first opening | Section 1 opens with an operational problem a team actually has ("the deploy worked on my machine but not on the server"). |
| P3 | Header metadata | Every lesson starts with ID, course, level, type (Concept / Hands-on / Mixed), estimated time, prerequisites (lesson IDs), environment and cost. |
| P4 | Key terms table | Each lesson ends its concept section with Term · What it means · Often confused with. These feed a glossary. |
| P5 | Figure per concept | Mermaid source in `05_Original_Diagrams` with a caption explaining the flow and alt text. |
| P6 | Checkpoints apart from quizzes | Lesson knowledge check (§11) is separate from the practical assignment (§12) and from course skill validations in `06_Assessments`. |
| P7 | Staged, graded projects | Each project in `04_Projects` has stages with acceptance tests the learner runs. |
| P8 | Paths as views | Career roadmaps reference course and lesson IDs; no content is duplicated per path. |
| P9 | Shared foundations, specialist overlays | Stages 1-2 shared by all seven paths; later stages pick specialist courses. |
| P10 | Levelled interview bank | `08_Interview_Preparation` uses Beginner / Junior / Intermediate / Senior / Specialist levels (master prompt §13), tagged by path and region. |
| P11 | Break-the-machine scenarios | Troubleshooting labs start from a deliberately broken environment and a symptom, not from instructions. |
| P12 | "How to learn" and "When you are stuck" | `01_Master_Curriculum/Learning_Progression.md` includes the study routine. |
| P13 | Honest disclaimers | Not affiliated with vendors; completing content does not guarantee a job; costs stated. |

## 4. Patterns we deliberately change

| Reference approach | Why we differ |
|---|---|
| Build every algorithm from raw maths before frameworks | DevOps value is in operating real tools; we build a small version only where it teaches the mechanism (e.g. a tiny reconcile loop before Kubernetes controllers), not universally. |
| One linear spine of phases | Our learners enter with different backgrounds (sysadmin, developer, network engineer). Courses have entry tests so experienced learners can skip, per path. |
| Lesson code runs only on the learner's laptop | Ours also need VMs, clusters and cloud accounts, so every lab declares environment, cost and cleanup. |
| AI-tutor-in-the-terminal emphasis | Out of scope for content; an optional later website feature. |

## 5. Things not to copy

- Names, slogans, phase titles, figure designs, simulation designs, code, quiz items or wording.
- The visual identity (typography, "FIG_" labelling, colour scheme). Our site uses its own identity.
- Specific project names or interview question text.

We reuse **educational structure**, which is not proprietary: problem-first lessons, consistent sections, checkpoints, staged projects and levelled assessments.
