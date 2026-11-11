# C23 Platform Engineering: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

## The problem space

"You build it, you run it" gave teams ownership, and then gave them everything else too: Dockerfiles, Helm charts,
pipelines, dashboards, alert rules, policies, secrets, database requests and cloud accounts. Each team learns the
same twenty tools, makes slightly different choices and waits on the same central teams for anything that needs
permission. The result is cognitive overload for developers and an invisible ticket queue for operations.

Platform engineering responds by building an internal developer platform (IDP): a curated set of capabilities,
exposed as self-service, that makes the right way the easy way. The difficult part is not the tooling. Most failed
platforms had good tooling and no users, because they were built as infrastructure projects instead of products,
mandated instead of adopted, or abstracted so heavily that teams could not debug their own services.

This course therefore teaches two things together: the product and organisational discipline (users, research,
roadmaps, team design, metrics) and the engineering (Backstage, software templates, Crossplane, multi-tenancy,
GitOps at scale). Brewbase is the running example: three teams, seven components, one shared platform.

## Where the course sits

- **Before:** C15 Kubernetes (including Argo CD basics, RBAC, quotas, NetworkPolicy, CRDs), C11 CI/CD and C13
  Terraform are required. C21 DevSecOps (policy as code, signed images), C25 Observability (dashboards and alerts) and
  C10 DevOps Fundamentals (DORA metrics) are recommended because the platform packages their outputs.
- **This course owns:** platform engineering, IDPs, platform as a product, Backstage, golden paths, self-service
  infrastructure with Crossplane, multi-tenancy, platform governance, GitOps at platform scale (ApplicationSets,
  promotion) and developer productivity metrics (SPACE, DevEx, platform metrics).
- **After:** C28 covers modern platform architecture and AI platforms at a specialist level. Project P18 turns the
  course labs into a portfolio platform.

## What the job market says

- **Internal developer platforms / self-service** appear in **35.5%** of international postings and **22.9%** of
  Indian postings: a real specialisation, strongest at international product companies.
- **Argo CD / GitOps** appears in about 12% of international postings overall but **23% of Platform roles**, and
  25.7% in India. That is why module 6 is a full module, not a lesson.
- **Backstage was named in 0 of 105 Indian postings**, and "Platform Engineer" titles are rare in India (6 of 105).
  We still use Backstage for hands-on work because it is the open reference implementation behind many commercial
  portals, but lessons frame catalog, ownership and template skills as transferable to any portal, and Backstage
  plugin development is kept out of scope.
- DORA 2025 reports that most organisations now run some internal platform, while platform titles remain rare. The
  market wants platform *thinking* in senior DevOps and SRE roles more than it wants platform job titles.
- **Kubernetes** (58.7% / 76.2%) is the base layer of almost every platform in this course.

## What learners build

1. A platform product brief and roadmap for Brewbase (M1)
2. A Backstage portal with catalog, ownership, TechDocs and live workload status (M2)
3. A golden-path template that produces a deployable, observable, policy-compliant service (M3)
4. A versioned Crossplane database API exposed through the portal (M4)
5. Automated tenant onboarding and offboarding with quotas, policies and a virtual cluster (M5)
6. An ApplicationSet-driven, two-cluster GitOps setup with pull-request promotion (M6)
7. A platform impact dashboard, service scorecards and an upgrade runbook, assembled into a working IDP (M7)

This is the foundation of project **P18 Internal Developer Platform**.

## How it is taught

- **Product before platform.** Module 1 starts from developer research (provided interview transcripts and pipeline
  data). Every later design choice is checked against the brief.
- **Mechanism, then abstraction.** Learners write Kubernetes objects by hand in earlier courses; here they wrap them
  in templates and APIs and learn what the abstraction hides, so they can debug through it.
- **Local first.** Every core lab runs on kind with a local Forgejo Git server. One optional extension uses a
  managed cloud database (costed, with cleanup).
- **Theory/practice balance.** Roughly 30% concepts and design, 70% hands-on. Concept-only lessons: C23-L01,
  C23-L02, C23-L12.
- **Troubleshooting.** From module 2 on, every module has a lab that starts with a broken platform (C23-LAB07,
  LAB11, LAB15, LAB18, LAB21, LAB24). Learners restore service without removing guardrails and write an incident note.
- **Specialist-level judgement.** Each module includes at least one specialist-level lesson in which learners make
  and defend organisation-level decisions (tenancy model, repository strategy, metrics, build or buy).

## Out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Kubernetes objects, RBAC, quotas, NetworkPolicy, Helm, Argo CD basics, CRDs and operators | C15 |
| Pipeline design and CI tools | C11 |
| Terraform and OpenTofu depth | C13 |
| Policy engines (Kyverno, Gatekeeper), image signing, secrets management | C21 |
| Dashboards, alert rule mechanics, OpenTelemetry | C25 |
| SLO design, production readiness reviews, incident management | C22 |
| DORA metrics fundamentals and DevOps culture | C10 |
| Cost allocation and showback depth | C27 |
| Writing Kubernetes controllers in Go | C08 (optional extension) |
| Backstage frontend plugin development in TypeScript | not covered; links only |

## Currency notes

- **Crossplane (DEP-44):** graduated in the CNCF in November 2025. Labs target the 2.x model: namespaced composite
  resources, composition function pipelines, and claims treated as legacy. Many tutorials still show v1 claims and
  native patch-and-transform; lessons include a "what changed" note.
- **CNCF TAG App Delivery (DEP-44):** spun down in 2025; its platform white paper and maturity model remain the
  reference texts, and platform work continues under TAG Developer Experience.
- **Backstage:** the new backend system is the default; older tutorials that edit `packages/backend/src/plugins/*.ts`
  use the legacy system. The newer frontend system is still maturing; lessons state the version used.
- **Flux (DEP-08):** continues as a graduated CNCF project after Weaveworks closed.
- **Ingress (DEP-04):** golden-path charts generate Gateway API routes, not ingress-nginx Ingress objects.
- **Bitnami (DEP-27):** golden paths must not depend on the free Bitnami images or packaged charts.
- **Helm (DEP-30b):** templates target Helm 4; Helm 3 security support ends 2027-02-10.
- **Kubernetes (DEP-03, DEP-48, DEP-07):** PSP is gone; ServiceAccount token Secrets are no longer auto-created (the
  Backstage Kubernetes plugin uses time-limited tokens); the Kubernetes Dashboard is archived.
- **IaC (DEP-09, DEP-10):** self-service Terraform automation must account for BSL licensing and HCP Terraform's
  per-resource pricing; OpenTofu is the open option.

Every lab records the exact versions of Backstage, Argo CD and Crossplane it was written against, because all three
release frequently.
