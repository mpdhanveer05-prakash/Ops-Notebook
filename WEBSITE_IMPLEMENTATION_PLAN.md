# Website Implementation Plan

> Turns the research library in this folder into a free, open learning website for DevOps, SRE, Cloud and Platform Engineering.
> **Features and UX** are modelled on aiengineeringfromscratch.com (reviewed 2026-11-11). We borrow its patterns, not its name or branding.
> **UI and components** come from **Looseleaf** (kevintngo.github.io/looseleaf, MIT): a hand-drawn shadcn/ui registry with 123 components and 46 blocks on React 19 + Tailwind v4 + Radix. See §5A.
> Working title: **"DevOps from scratch"**. Placeholder until you choose one.

---

## 1. What we're building and how it differs from the reference

| | aiengineeringfromscratch.com | This site |
|---|---|---|
| Core unit | 542 original lessons with runnable code | **20 module guides + 250 verified external resources**, sequenced and tracked |
| Paths | 4 core paths + 6 career routes | **7 career paths × 7 stages** (from `26_Career_Learning_Paths`) |
| Proof of learning | Read → Build → Run → Prove → Continue checkpoints | Same loop, adapted: **Read → Study → Lab → Build → Prove** |
| Unique to us | — | **Job-market evidence** (381 postings, India vs international), **deprecation radar**, **verification trust layer** (every link checked, date stamped), **INR/USD certification costs** |

The site's main promise: *every resource is free, current, checked, and in the right order for the job you want.*

Content we already have (no new writing needed for MVP):

- 250 core resources (+69 reserve) with 27 metadata fields: `Complete_Resource_Catalogue.csv`
- 20 module guides (sections: overview, concepts, ordered resources, exercises, projects, career relevance, core vs optional, outdated-tutorial warnings)
- 7 path guides (stages 1-7, focus, resources, exit criteria)
- 24 portfolio projects (B1-B6, I1-I8, advanced)
- Certifications with prices, deprecations, job-market JSON, interview areas plus a six-week plan
- Structured Python sources: `MODULES`, `PATHS`, `STAGES`, `PROJECTS`, `INTERVIEW_AREAS`, `PRACTICE_PLAN` in `00_Master_Research/_build/content_*.py`

Content we need to write (§7): quizzes, glossary, interview questions, cheat sheets, simulation scripts.

---

## 2. Feature map (reference → our version)

| Reference feature | Our version | Phase |
|---|---|---|
| Home: hero, stats, CTAs, phase accordion | Hero with live counts (250 resources · 7 paths · 24 projects · 381 postings), "Start the path" / "Find my path", 20-module accordion with per-module progress | 1 |
| Lesson page with checkpoint loop, objectives, pre-quiz, sidebar TOC, prev/next | **Module page**: checkpoint loop, objectives, concepts, pre-check quiz, ordered resource list with per-item ✓, exercises, projects, "Outdated tutorial" callouts, hiring-demand badge, related certs | 1 (quiz in 2) |
| Catalog: search, filter, sort, done/not done | **Resource catalog**: filter by module, path, stage, level, type, cost, theory/practice, labs, registration; done/not done; shareable URL state; CSV download | 1 |
| Learning paths + career routes + "choose by the work, not the title" | **Career paths**: 7 paths, stage stepper, exit criteria per stage, core vs optional skills, "Which work would you repeat every week?" chooser, side-by-side comparison | 1 |
| Roadmap: interactive dependency graph, zones, keyboard nav, "recommended next" | **Roadmap graph** of 20 modules in 4 zones (Foundations → Delivery → Cloud & Platform → Reliability & Scale), prerequisite highlighting, progress colouring | 2 |
| Glossary: 250 terms, areas, A-Z, stable anchors | **Glossary**: ~200 terms, 10 areas, A-Z, `#term` deep links, "commonly confused with", linked modules | 2 |
| Practice: browser-run tasks with checks, streaks | **Practice**: (v1) lab directory of the 19 platforms + module exercises as checklists; (v2) browser-checked tasks (YAML/K8s manifest validation, Dockerfile lint, PromQL/regex/jq puzzles, "what's wrong with this config") | 2 → 3 |
| Interviews: question bank, levels L1-L4, role filter, try-then-reveal | **Interviews**: question bank by topic × level × path, India/international patterns, six-week plan tracker, scenario drills (incident walkthroughs) | 2 |
| Projects: staged builds with graders | **Portfolio projects**: 24 projects with stages, acceptance criteria, rubric, "evidence to keep" checklist; GitHub issue template to submit your repo | 2 |
| Certifications prep | **Certifications**: cost (USD/INR), format, validity, sequence per path, the evidence-based "not required by 381 postings" note | 1 |
| Interactive simulations ("Break the machine") | **3 simulations**: Inside a CI/CD pipeline · Inside a Kubernetes cluster · Inside an incident (SLO burn) | 3 |
| Cheat sheets (posters) | ~25 original cheat sheets: Linux, networking, Git, Docker, kubectl, Helm, Terraform, Ansible, AWS/Azure/GCP CLI, PromQL, SLO maths, incident roles | 3 |
| My Highlights + sync file | Highlights and notes on module pages; one **sync file** that also carries progress | 2 |
| Search across site | Full-text search (Pagefind) + `Ctrl/⌘+K` command palette | 1 |
| Book edition (EPUB/PDF) | PDF/EPUB of guides and paths, built in CI | 3 |
| "Learn in your terminal" agent skill | Optional `SKILL.md` tutor: placement quiz → path → checkpoints in Claude/Cursor/Codex | 4 (optional) |
| Newsletter, sponsors, logo wall | Skip for launch; add newsletter only if you want an audience channel | Later |
| — (ours only) | **Job-market dashboard**, **Deprecation radar**, **Trust & verification page** | 1-2 |

---

## 3. Information architecture

```
/                         Home
/start                    New here? Orientation, how to use the site, the checkpoint loop
/paths                    7 career paths + chooser + comparison
/paths/[path]             Stage 1-7 stepper, resources, exit criteria, progress
/modules                  20-module contents (accordion)
/modules/[slug]           Module page (the "lesson")
/roadmap                  Interactive dependency graph
/catalog                  Filterable table of all 250 resources
/resources/[id]           One resource: metadata, why, caveats, verification evidence
/labs                     Lab platforms + exercises (practice v1)
/practice                 Browser-checked tasks (v2)
/projects                 24 portfolio projects
/projects/[id]            Stages, acceptance criteria, rubric
/interviews               Question bank + six-week plan
/certifications           Certs with prices and sequences
/job-market               India vs international skills dashboard
/whats-changed            Deprecation radar
/glossary                 Terms with #anchors
/cheatsheets, /cheatsheets/[slug]
/simulations/[slug]       Interactive simulations
/highlights               My highlights + progress sync file
/about                    Methodology, verification, licence, how to contribute
```

Global layout: top bar (logo, Paths, Modules, Catalog, Roadmap, search, theme toggle, GitHub), collapsible left sidebar on module pages (module list + progress), right-hand on-page TOC, footer with "last verified" date.

---

## 4. Key page specs

### 4.1 Home
1. Hero: name, one-line promise, 3 CTAs (Start learning · Find my path · Browse catalog), counts read from `stats.json`.
2. "How this works": the problem (scattered tutorials, outdated content) and the approach (verified, sequenced, job-market-driven).
3. Simulation teaser cards (Phase 3; hidden until built).
4. "Choose the work you want to do": 7 path cards with one-line responsibility and core skills.
5. Curriculum accordion: 20 modules, each expands to its ordered resources; status chips (done / in progress / not started).
6. "What employers actually ask for": 6-bar mini chart (Kubernetes 59% intl / 76% India, etc.) linking to `/job-market`.
7. "Retired since your tutorial was written": 4 deprecations linking to `/whats-changed`.
8. Colophon: open source, no account, progress stays in your browser, `git clone` command.

### 4.2 Module page (the core screen)
- Header: number, title, time estimate (sum of resource durations where known), level range, hiring-demand badge.
- **"Act on this module" checkpoint loop**: 5 checkboxes (Read the guide · Study core resources · Do a lab · Build the related project · Prove it: write a note or link evidence). Stored locally and kept separate from quiz score, as on the reference site.
- Learning objectives (from concepts), **pre-check quiz** (3-5 MCQs, instant feedback, explanation).
- Concepts list → each term links to the glossary.
- **Ordered resource list**: card per resource with type icon, level, cost, theory/practice tag, "registration required", "last verified" date, ✓ toggle, and expandable "why recommended / caveats".
- Practical exercises (checkboxes), related projects (links), career relevance, core vs optional.
- **Outdated-tutorial callout** (amber) pulled from `deprecations.json` by matching tech.
- Post-module quiz (Phase 2) · prev/next module · "Pin while reading" TOC · highlight-on-select.

### 4.3 Catalog
- Client-side table (250 rows is small; no server needed). Facets: module, path, stage, level, type, cost model, nature, hands-on, certification, registration.
- Text search over name, publisher, topics, technologies.
- Sort by stage, level, name, module. Group-by-module toggle (like the reference's phase headers with "N lessons · M done").
- State in URL query (`?module=08&level=Beginner`) so filters are shareable.
- "Download CSV" (the existing file) and "Showing X of 250".

### 4.4 Career paths
- `/paths`: "Choose by the work, not the title" chooser: 7 prompts such as "Keep production reliable at 3 a.m.? → SRE". Path comparison table (core skills, typical first role, India vs international emphasis).
- `/paths/[path]`: horizontal stepper Stage 1 → 7; each stage has focus, resources (with ✓), exit criteria as a checklist, and a "you are here" marker computed from progress. Disclaimer, adapted from the reference: completing a path builds evidence, not a guaranteed job.

### 4.5 Roadmap graph
- SVG, generated at build time from a `prereqs` map (e.g. Kubernetes ← Containers ← Linux, Networking). Small hand-written JS for selection, highlighting and arrow-key navigation; no heavy graph library.
- Node shows `done/total`; states ready / upcoming / complete; zoom ± buttons; "Recommended next" = first module whose prereqs are complete.

### 4.6 Job-market dashboard
- Grouped bar chart: skill frequency, India vs international. Separate small charts for cloud split, experience bands, certification mentions.
- Methodology box with the caveats from your research: one-day snapshots, API-heavy sample, Naukri blocked.

### 4.7 What's changed (deprecation radar)
- Cards: technology, status (Shut down / Retired / Deprecated), effective date, replacement, source link. Filter by category. Each module page shows the cards that affect it.

### 4.8 Simulations (Phase 3, signature feature)
Each one follows the reference's "run → break a component → watch what fails" pattern. They are scripted state machines, not real infrastructure.
1. **Inside a CI/CD pipeline**: commit → build → test → scan → artifact → deploy → verify. Switches: skip tests, flaky test, no cache, leaked secret, missing approval, failed health check → auto-rollback.
2. **Inside a Kubernetes cluster**: Deployment → ReplicaSet → Pods → Service. Breaks: kill a pod (reconcile), bad readiness probe, OOMKilled, node drain, image pull error, wrong selector.
3. **Inside an incident**: SLO, error budget burn rate, alert fires, triage, mitigate (rollback / scale), postmortem. Shows multi-window burn-rate maths live.
Each has preset scenarios ("Try to break it"), step/run/reset, a speed control, a trace log, and keyboard shortcuts.

---

## 5. Technical architecture

### 5.1 Stack (recommended)
Revised for Looseleaf, which requires React 19, Tailwind CSS v4, the shadcn CLI 4.x and the `@/*` import alias. It documents setup for Vite and Next.js only, so the earlier Astro + Preact choice is replaced.

| Concern | Choice | Why |
|---|---|---|
| Framework | **Next.js (App Router) with `output: "export"`**, React 19, TypeScript | Looseleaf has a documented Next.js recipe; static export prerenders every page to HTML for SEO and free static hosting. Stateless parts (Card, Paper, Badge) render as server components; interactive ones are already `"use client"` |
| UI components | **shadcn CLI + Looseleaf registry** (`@looseleaf/*`), Radix underneath | Copied into the repo as our own code, not a dependency. Accessible (keyboard, focus, AA, 24 px targets, reduced motion, forced colours, axe-tested) |
| Styling | **Tailwind v4** + Looseleaf tokens (`--ll-*`) and `data-density` | One token set, three densities (§5A.3) |
| Content | **Velite** (or `next-mdx-remote` + Zod) for MDX and JSON collections | Typed content; build fails if data is malformed |
| Search | **Pagefind**, run on the `out/` folder after `next build` | Static, offline-capable, free; results shown in Looseleaf `Command` |
| Charts | Looseleaf **`Chart`** (hand-drawn bars and lines) | Matches the look; covers the job-market bar charts |
| Hosting | **GitHub Pages** or **Cloudflare Pages** | Free; PR previews on Cloudflare |
| CI | GitHub Actions | Build, deploy, scheduled link checks |
| Analytics (optional) | Cloudflare Web Analytics or none | No cookies, so no consent banner needed |

No backend, no accounts, no database for v1. Matches the reference ("no paywall, no account") and keeps hosting free.

### 5.2 Data pipeline (single source of truth stays in Python)
```
00_Master_Research/_build/
  content_*.py, certifications.json, deprecations.json, job_market_*.json, stats.json
        │  python export_site_data.py   (NEW: ~150 lines)
        ▼
site/src/data/
  resources.json     ← catalogue CSV (250 core; reserve flagged)
  modules.json       ← MODULES (+ slug, prereqs, zone, concepts, exercises, projects)
  paths.json         ← PATHS + STAGES + exit criteria
  projects.json      ← PROJECTS
  certifications.json, deprecations.json, jobmarket.json, stats.json
  interviews.json    ← INTERVIEW_AREAS + PRACTICE_PLAN
site/src/content/
  modules/*.md       ← overview prose from module READMEs
  glossary/*.md, quizzes/*.yaml, interviews/*.yaml, cheatsheets/*.mdx   (new, hand-authored)
```
- `build_all.py` gains one step that calls `export_site_data.py`, so the existing refresh flow (`verify_urls.py` → `build_all.py`) also refreshes the site.
- Progress is keyed by each resource's stable **`key`** (e.g. `k8s_docs`), plus module numbers, path slugs and project IDs (`B1`, `I2`). Display IDs such as `M08-003` come from a counter in `core.py` and can shift when a resource is swapped from the reserve, so they are **never** used as storage keys (changed in Phase 0).

### 5.3 Client-side progress (no account)
```ts
// localStorage key: "progress.v1"
{
  version: 1,
  updatedAt: "ISO",
  resources:   { "M08-003": { done: true, at: "ISO" } },
  modules:     { "08": { checkpoints: [true,false,false,false,false], quiz: { best: 4, of: 5 } } },
  stages:      { "sre:3": { exitCriteria: [true, false] } },
  projects:    { "I2": { stages: [true, true, false] , repo: "https://..." } },
  interviews:  { "q-k8s-014": "confident" },
  highlights:  [{ id, page, text, color, note, at }]
}
```
- Every read and write is wrapped in try/catch; the site works fully with storage unavailable.
- **Sync file**: export/import JSON with merge (union of done items; newest `at` wins on conflicts), as the reference's highlights page does.
- "Reset progress" with confirmation.

### 5.4 Repository layout
```
DevOps/                         (git init; research folders stay as they are)
  00_Master_Research/ ... 27_Certifications/
  site/
    next.config.ts (output: "export")  components.json (registers @looseleaf)
    package.json  tsconfig.json  velite.config.ts
    src/
      app/         routes from §3 (app/modules/[slug]/page.tsx, ...) + providers.tsx
      components/
        ui/        Looseleaf components, copied in by the shadcn CLI (we own them)
        blocks/    Looseleaf blocks we adapt (sidebar-16, onboarding-01, footer-01, ...)
        site/      our compositions: ResourceItem, ResourceTable, CheckpointCard, Quiz,
                   StageFolder, RoadmapGraph, DeprecationNote, DemandStamp, CertTicket,
                   VerificationReceipt, SearchPalette, Highlighter, ProgressSync, sims/*
      lib/         ink/ (Looseleaf drawing engine), utils.ts, progress.ts, filters.ts, merge.ts
      data/        (generated, git-ignored or committed; pick one)
      content/     (hand-authored collections)
      styles/      looseleaf.css, fonts.css, site.css (our tokens and dark theme)
  .github/workflows/
    deploy.yml           on push to main: export data → astro build → pagefind → deploy
    verify-links.yml     weekly cron: verify_urls.py → open PR with status changes
    content-check.yml    on PR: Zod validation, broken internal links, a11y (axe), Lighthouse CI
```

## 5A. UI system: Looseleaf

### 5A.1 Why it fits
The metaphor works for us: a learner's **notebook on a desk**. Resources are ticked off on ruled paper, retired tools are struck through in red pencil, certifications are tickets, verification evidence is a receipt, and projects are clipped to a clipboard. Underneath, it is ordinary shadcn/Radix: the same props and `data-slot` names, keyboard support and axe-tested pages. The hand-drawn look is decoration; the semantics stay standard.

### 5A.2 Install approach
- Register once: `npx shadcn@latest registry add "@looseleaf=https://kevintngo.github.io/looseleaf/r/{name}.json"`.
- Add **individual** components and blocks (`npx shadcn@latest add @looseleaf/accordion`), not the `looseleaf` bundle, to keep art kits and bundle size down.
- Files land in our repo, so we own and review them. Record the registry snapshot date in `site/LOOSELEAF.md`; re-pull deliberately, never automatically.
- Keep the MIT licence notice; credit Looseleaf on `/about`.

### 5A.3 Density by page (Looseleaf's "charm is a dial")
| Density | Hit size | Use on |
|---|---|---|
| **comfortable** (full hand: wobble, tape, tilt) | 40 px | Home, `/start`, path chooser, simulations, 404 |
| **compact** (same hand, smaller controls) | 32 px | Module, path, project, interview and certification pages |
| **calm** (hairline pencil, no wobble or tilt) | 28 px | Catalog table, glossary, cheat sheets, job-market tables, long guide prose |

Learners can also choose **calm everywhere** from the settings panel, which helps anyone who finds the motion or wobble distracting.

### 5A.4 Theme and typography
- **Light:** Looseleaf "Notebook" (sage desk, cream paper, terracotta marker), adjusted only via `--ll-marker` if we want a brand accent.
- **Dark ("Night desk"):** our own token block: dark slate desk, warm off-white ink, desaturated paper. It must pass AA contrast and be checked component by component, since Looseleaf is drawn and tested on light paper only.
- **Fonts:** Kevin Sans (Looseleaf's hand font) for titles, labels and badges; IBM Plex Mono for code, `kbd` and numbers. **Long guide prose uses a plain text face** (e.g. IBM Plex Sans) inside `Typography`'s Prose wrapper, so 20 modules of reading stay comfortable.

### 5A.5 Component map: page by page

**App shell (every page)**
| Need | Looseleaf part | Notes |
|---|---|---|
| Layout | `Desk` + `Page` | Desk background, paper content column |
| Header + sidebar | **`sidebar-16`** block (sidebar under a sticky header), with collapsible groups as in `sidebar-02` | Groups = 4 roadmap zones; each module row shows done/total; collapses to a `Sheet` on mobile |
| Top navigation | `navigation-menu` | Paths · Modules · Catalog · Roadmap · More |
| Location | `breadcrumb` | Home / Modules / 08 Kubernetes |
| Search | `command` + `kbd` | ⌘K palette over Pagefind results |
| Notices | `announcement-bar` block | e.g. "ingress-nginx retired March 2026 →" |
| Footer | `footer-01` block | Licence, last verified date, GitHub |
| Feedback | `sonner` toasts | "Progress saved", "Sync file imported" |
| Errors | `error-404`, `error-500`, `empty-search` blocks | |
| Scrolling | `scroll-area` | Sidebar and long tables |

**Home**
| Section | Looseleaf part |
|---|---|
| Hero | `landing-hero-01` block (riso lettering) + `highlight` on "free, verified, in order" |
| Live counts | `index-card` row with numbers in Plex Mono |
| How this works | `features-01` block (three index cards with doodle icons) |
| Choose your path | `card` × 7 with `label-tag` (e.g. "Most hired: DevOps") |
| Curriculum | `accordion` (ruled rows), as in `faq-01`; `progress` per module |
| Hiring demand teaser | `chart` (marker-filled bars) |
| Retired since your tutorial | `strike` over the old name + `arrow` to its replacement, on `sticky-note`s |
| Colophon | `code-block` with copy |

**Module page (core screen)**
| Section | Looseleaf part |
|---|---|
| Header | `lettering` title, `badge` (level, time), **`stamp`** "Asked in 76% of Indian postings" |
| "Act on this module" (5 checkpoints) | **`onboarding-01`** block: taped card, progress bar and pencil tally that follow five tasks; `checkbox` per step |
| Learning objectives | `index-card` |
| Pre-check / post quiz | `radio-group` + `field` + `button`; result in `alert`; `confetti` on a perfect score (off under reduced motion) |
| Concepts | `highlight` on glossary terms + `hover-card` with the definition |
| Ordered resources | `item` rows: type `icon`, title, `badge`s (cost, level, theory/practice), `checkbox` "done", `collapsible` for "why recommended / caveats", `tooltip` on "registration required" |
| Commands | `code-block` |
| Outdated-tutorial warning | `alert` (warning slip) |
| Side tips | `callout` (margin note with hand arrow), desktop only |
| Exercises | `checkbox` list on ruled `paper` |
| Save for later | `bookmark` |
| Highlights + notes | `highlight` mark, `popover` colour picker, `textarea` note |
| Previous / next | `button` pair |

**Catalog** (calm)
| Need | Looseleaf part |
|---|---|
| Table | `table` (ruled page) with sortable headers |
| Search | `input-group` (icon + field + clear button) |
| Facets | `combobox` (module, path), `select` (level, type), `toggle-group` (Theory / Practice / Combined), `switch` ("Free only", "Has labs") |
| Mobile filters | `drawer` |
| Columns / sort | `dropdown-menu` |
| Paging | `pagination` |
| Loading / none | `skeleton`, `empty` |

**Resource detail**: `paper` sheet, `label-tag` for cost, and **`receipt`** for verification evidence ("GET 200 · title 'CS50x 2026' · verified 2026-11-11").

**Career paths**
| Need | Looseleaf part |
|---|---|
| "Which work would you repeat every week?" | `radio-group` as large choice cards → recommended path |
| Path comparison | `table` |
| Stages 1-7 | **`folder`** (manila folder whose tabs are the stages) |
| Stage progress | `progress` |
| Exit criteria | `checkbox` list; **`seal`** "Stage complete" when all ticked |
| You are here | `circled` + `arrow` |

**Roadmap graph**: our own SVG drawn with Looseleaf's `ink` engine (rough strokes) and `arrow`s; nodes are `index-card`s; zoom with `button-group`; `kbd` legend for keyboard navigation. Read-only, so no drag-and-drop.

**Portfolio projects**
| Need | Looseleaf part |
|---|---|
| Project list | `card` grid + `toggle-group` filter (Beginner / Intermediate / Advanced) |
| "My projects" board | **`kanban-board`** block (sticky notes in To do / Building / Done) |
| Acceptance criteria | **`clipboard`** holding a `checkbox` checklist |
| Level | `label-tag` |
| Repo link | `input` + `field` |

**Interviews**
| Need | Looseleaf part |
|---|---|
| Try-then-reveal | **`flip-card`** (question front, answer back) |
| Filters | `toggle-group` L1-L4, `select` role, `tabs` India / International |
| Self-rating | `rating` (how confident) |
| Six-week plan | **`calendar-planner`** block (dots on study days) + `progress` |

**Certifications**: each cert as a **`ticket`** (exam name, code, USD/INR price on the stub), `tabs` for per-path sequences, `table` for comparison, `stamp` "No posting in our sample required a cert".

**Job market**: `chart` (grouped bars India vs international), `tabs` (skills / cloud / experience), `callout` for sampling caveats, `quote` for notable findings.

**What's changed**: `sticky-note` per change, `strike` + `arrow` (old → replacement), status `badge`, filter `toggle-group`.

**Glossary** (calm): `index-card` per term, A-Z `toggle-group`, search `input-group`, `#term` anchors.

**Cheat sheets** (calm): `notebook` (open notebook) or graph-stock `paper`, `code-block`, `kbd`, `table`.

**Simulations** (comfortable): `paper` stage on the `desk`; `switch` to remove components; **`stamp-button`** "Break it"; `toggle-group` of preset scenarios; `slider` for speed; **`typewriter`** for the trace log; `spinner`, `progress`, `sonner` for events; `annotate` / `arrow` to point at the failing part; `boil` for animated lines (off under reduced motion).

**Highlights and settings**
| Need | Looseleaf part |
|---|---|
| Highlights + notes list | **`notes-app`** block (notebooks as binder tabs = modules) |
| Import sync file | **`dropzone`** (drop the `.json` file) |
| Export | `button` |
| Reset progress | `alert-dialog` |
| Theme + density | `settings-appearance` block |

**Start / about**: `onboarding-01` ("Your first 15 minutes"), `quote`, `mascot` only on empty states and 404.

### 5A.6 What we use, by phase
- **Phase 0-1 (≈40):** desk, page, sidebar (+ sidebar-16 block), navigation-menu, breadcrumb, command, kbd, sheet, drawer, scroll-area, button, button-group, badge, label-tag, card, paper, index-card, item, checkbox, collapsible, accordion, tooltip, hover-card, alert, callout, code-block, progress, stamp, receipt, strike, arrow, highlight, lettering, typography, table, input, input-group, combobox, select, toggle-group, switch, pagination, skeleton, empty, sonner, folder, seal, circled, ticket, tabs, dropdown-menu, bookmark; blocks: landing-hero-01, features-01, onboarding-01, footer-01, announcement-bar, error-404, empty-search.
- **Phase 2:** radio-group, field, form, confetti, chart, flip-card, rating, clipboard, sticky-note, popover, textarea, dropzone, alert-dialog; blocks: kanban-board, calendar-planner, notes-app, settings-appearance.
- **Phase 3:** stamp-button, slider, typewriter, spinner, annotate, boil, notebook, quote.

### 5A.7 Deliberately not used
Login, sign-up, OTP, forgot/reset-password, checkout, pricing, billing and profile blocks (no accounts or payments); the chat parts (bubble, message, prompt-input, typing-indicator); signature, signature-pad, sketchpad; sticker-board, sticker-picker, corkboard; marquee and logos-01 (no logo wall). Use stickers, doodles, tape and the mascot sparingly: a learning site has to be readable first.

### 5A.8 Custom components we still build
Compositions on top of Looseleaf parts: `ResourceItem`, `ResourceTable`, `CheckpointCard`, `Quiz`, `StageFolder`, `RoadmapGraph`, `DeprecationNote`, `DemandStamp`, `CertTicket`, `VerificationReceipt`, `ProgressSync`, `Highlighter`, and the three simulation engines. Keep them in `src/components/site/`, separate from the copied `ui/` files, so re-pulling Looseleaf never overwrites our code.

## 5B. Non-functional requirements
- **Accessibility**: WCAG 2.2 AA; keyboard-operable graph, quizzes and simulations; visible focus; `prefers-reduced-motion` stops animations.
- **Performance**: Lighthouse ≥ 90 performance and ≥ 95 for the other three scores; LCP < 2.5 s on mid-range mobile. Looseleaf's ink engine and baked paper textures (base64 PNGs) weigh more than plain CSS, so install components one by one rather than the `@looseleaf/looseleaf` bundle (that pulls in every art kit), lazy-load simulations and charts, and measure the JS budget in Phase 0 before fixing a number.
- **Responsive**: works from 360 px up; sidebar collapses to a drawer; tables become cards on mobile.
- **Theming**: Looseleaf ships one light theme ("Notebook") and no dark tokens, so we write a **"Night desk"** dark token block (§5A.4). Theme and density toggles are remembered per browser.
- **SEO**: per-page meta and OG images (generated at build), `Course` / `LearningResource` JSON-LD, sitemap.
- **Trust**: every resource shows "Verified 2026-11-11 · HTTP 200 / search-confirmed"; outbound links get `rel="noopener"`.
- **Privacy**: no cookies or third-party trackers; progress never leaves the browser.
- **Licence**: code MIT; your original guide text CC BY 4.0; external resources are links only (as now).

---

## 6. Delivery phases

Estimates assume one developer working with Claude Code; content authoring runs in parallel.

### Phase 0: Foundations (week 1): **done 2026-11-11, not yet deployed**
- [x] `git init` (nothing committed yet); Next.js 16.4 + Tailwind v4 in `site/`; `shadcn init` (Radix); `@looseleaf` registered; Pagefind; ESLint
- [x] `providers.tsx` (InkProvider, TooltipProvider, Toaster); app shell from `sidebar-16` parts (sticky header, zone-grouped collapsible sidebar with per-module progress), PageSheet layout, ⌘K search. `navigation-menu`/`footer-01` deferred to Phase 1
- [x] Phase 0-1 components installed one by one; bundle measured (results below). Lighthouse **not run yet**; add Lighthouse CI in Phase 1
- [x] "Night desk" dark tokens + theme menu (system / notebook / night); "calm everywhere" toggle; per-page density wrapper
- [x] `export_site_data.py` (hooked into `build_all.py`) + Zod schemas + referential-integrity checks; the build fails on invalid data
- [x] GitHub Actions: `deploy.yml` (lint, typecheck, data freshness check, build, Pages deploy on `main`) and weekly `verify-links.yml` (opens a PR). **Not run yet**: needs a GitHub repo
- [x] Beyond scope, to prove the data path: `/catalog` (250 rows, filters in URL), `/modules` and all 20 module pages (checkpoints, ordered resources with ✓, exercises, deprecation warnings, prev/next), home with live counts
- **Done when:** a deployed skeleton renders 250 resources from generated JSON. Renders locally from the static export; deployment waits on decision §10.1-2.

#### Phase 0 results and findings
| Measure | Home | Module 08 | Catalog |
|---|---|---|---|
| JS (gzipped) | 601 KB | 602 KB | 608 KB |
| HTML (raw / gzipped) | 436 / 241 KB | 896 / 283 KB | 515 / 253 KB |

- **Weight is the main risk.** About 244 KB gzipped is Looseleaf's baked base64 paper textures, which barely compress. Module HTML is large because every hand-drawn stroke is inlined SVG. Phase 1 must: move textures to cached image files or drop unused ones, check whether the ink engine can draw client-side for below-the-fold items, and add Lighthouse CI with a budget once a target is agreed.
- **Next.js 16 on Windows:** segment-prefetch files export into nested folders, so client navigation 404s. Worked around by `site/scripts/fix-export-windows.mjs` (postbuild). Linux CI is unaffected.
- **Looseleaf fetches its font from its own site at runtime.** We self-host Kevin Sans and set `data-ll-fonts`, so no third-party request remains (verified in the browser). The font's licence file isn't published; confirm before launch.
- **Data:** 319 eligible resources exported (250 core + 69 reserve); every key used by paths and projects resolves. There are **25** projects (B1-B6, I1-I9, A1-A10), not 24 as earlier summaries said.
- **Verified in the browser:** desktop and 375 px mobile (no horizontal scroll), light and Night desk themes, ticking a resource updates the sidebar and page counters, catalog filters round-trip through the URL, Pagefind search returns results.

### Phase 1: MVP launch (weeks 2-4)
- [ ] Home (sections 1, 2, 4, 5, 6, 7, 8)
- [ ] `/modules` + 20 module pages with checkpoint loop, resource cards, exercises, deprecation callouts, demand badge
- [ ] `/catalog` with facets, URL state, CSV download; `/resources/[id]`
- [ ] `/paths` chooser + comparison; 7 path pages with stage stepper and exit-criteria checklists
- [ ] `/certifications`, `/whats-changed`, `/about` (methodology + verification), `/start`
- [ ] `progress.ts` + sync file export/import; reset
- [ ] Pagefind search + ⌘K palette
- [ ] Accessibility and Lighthouse pass; mobile QA
- **Done when:** a beginner can pick a path, follow it stage by stage, tick resources, and keep progress across devices via the sync file.

### Phase 2: Engagement (weeks 5-8)
- [ ] Roadmap graph with prerequisites, zones, keyboard nav, "recommended next"
- [ ] Job-market dashboard
- [ ] Pre/post quizzes for 20 modules (~100-160 questions)
- [ ] Glossary (~200 terms) with deep links, auto-linked from module concepts
- [ ] `/projects` + 24 project pages with stages, acceptance criteria, rubric, GitHub submission issue template
- [ ] `/interviews`: question bank (~300 Qs, L1-L4, by path), try-then-reveal, six-week plan tracker, India/international patterns
- [ ] `/labs` directory (practice v1)
- [ ] Highlights + notes (stored in the same sync file)
- [ ] Weekly link-check workflow opening PRs

### Phase 3: Signature interactivity (weeks 9-12)
- [ ] Simulations: CI/CD pipeline, Kubernetes cluster, Incident/SLO (about 1 week each); part of the six engines in the browser practice strategy
- [ ] ~25 cheat sheets (printable, searchable)
- [ ] **Browser practice** (decided 2026-11-11: free and serverless only). Spike first, then drills, checkers and Pyodide; the in-browser Linux terminal (v86 + Alpine, offline) for C02/C06/C09; simulation engines SIM-NET, SIM-PIPE, SIM-K8S. 148 lessons are tagged. Design: `28_Curriculum_Development/01_Master_Curriculum/Browser_Practice_Strategy.md`
- [ ] PDF/EPUB "book edition" via Pandoc in CI

### Phase 4: Optional
- [ ] `SKILL.md` agent tutor (placement quiz → path → checkpoints inside a coding agent)
- [ ] Hindi translations (fills a research gap); i18n routing is planned from Phase 0 so this needs no rewrite
- [ ] Fill research gaps: MLOps/AI platform module, more Azure/GCP and advanced resources
- [ ] Newsletter, community project gallery

---

## 7. Content authoring backlog (new writing)

| Content | Volume | Format | Phase | Notes |
|---|---|---|---|---|
| Module objectives + time estimates | 20 | YAML fields in `modules.json` | 1 | Derive from existing concepts |
| Path chooser prompts + comparison | 7 | YAML | 1 | From path "core vs optional" |
| Quiz questions | 100-160 | `quizzes/*.yaml` (q, options, answer, explanation, module, level) | 2 | Original; no exam-dump material |
| Glossary terms | ~200 | `glossary/*.md` (definition, why it matters, confused with, modules) | 2 | Original wording; link to CNCF Glossary as further reading |
| Interview questions + scenarios | ~300 + 20 | `interviews/*.yaml` | 2 | Tag level, path, region relevance |
| Project stage criteria + rubrics | 24 | extend `PROJECTS` | 2 | |
| Cheat sheets | ~25 | MDX | 3 | Commands verified against current docs |
| Simulation scripts | 3 | TS state machines + scenario JSON | 3 | |
| Practice tasks + checkers | ~30 | TS checker + fixtures | 3 | |

Every authored item gets a `sources:` field pointing to official docs, the same trust standard as the research.

---

## 8. Testing and quality gates
- **Unit** (Vitest): progress merge, filters, quiz scoring, simulation state machines, practice checkers.
- **E2E** (Playwright): pick a path → tick resource → reload → still ticked; export/import sync; catalog filter URL round-trip; keyboard-only roadmap.
- **Content**: Zod schemas; every resource ID referenced by a path, module or project must exist; no internal 404s.
- **A11y**: axe in CI; manual screen-reader pass on quiz, graph and simulation.
- **Links**: existing `verify_urls.py` weekly; a resource that fails twice is flagged `status: "check"` and shown with a warning badge, never silently removed.

---

## 9. Risks and mitigations
| Risk | Mitigation |
|---|---|
| Link rot after launch | Weekly verification workflow; reserve list of 69 verified extras for swaps |
| Looking like a copy of the reference | Own name, palette, typography and copy; reuse interaction patterns only |
| Looseleaf is young and single-maintainer | Code is copied into our repo, so nothing breaks upstream; pin the snapshot date and review diffs before re-pulling |
| Hand-drawn style hurts readability or speed | Calm density for dense pages, a plain text face for prose, user "calm everywhere" toggle, per-component install, Lighthouse CI gate |
| No dark theme upstream | Build and contrast-test "Night desk" tokens in Phase 1 |
| Scope creep (simulations, practice) | MVP ships without them; Phase 3 is independent |
| Progress lost on browser clear | Sync file + clear messaging "saved in this browser only" |
| Data drift between Markdown guides and site | Site reads the same Python sources; generated Markdown and site come from one build |
| Content accuracy in authored quizzes/cheat sheets | `sources:` field required; PR review checklist |

---

## 10. Decisions needed from you
1. **Site name and domain** (and whether the GitHub repo is public).
2. **Hosting**: GitHub Pages (simplest) or Cloudflare Pages (PR previews, analytics).
3. **Audience emphasis**: India-first (INR prices, Indian job patterns up front) or global with a region toggle (recommended).
4. **Phase 3 scope**: all three simulations, or start with Kubernetes only.
5. **Newsletter or community features** at launch: recommended *no*.

## 11. First steps once approved
1. `git init` in this folder; add `.gitignore` (`node_modules`, `dist`, `__pycache__`).
2. Scaffold `site/` (Next.js static export + Tailwind v4 + shadcn + Looseleaf registry + Pagefind).
3. Write `export_site_data.py` and Zod schemas; render the catalog from real data.
4. Build the module page template on `08_Kubernetes` first (richest module, 21 resources), then generate the other 19.
