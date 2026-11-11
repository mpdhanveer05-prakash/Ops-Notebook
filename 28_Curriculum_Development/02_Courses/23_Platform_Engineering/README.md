# C23 Platform Engineering

> Status: **draft** (syllabus only; no lessons written, nothing tested) · Version 0.1 · 2026-11-11
> Part E (Specialisations) · Level: advanced → specialist · About 90 hours
> Full design: [`syllabus.yaml`](syllabus.yaml) · Generated views: `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`

## In one paragraph

When ten teams each assemble their own pipeline, chart, dashboards and database requests, the organisation pays for
the same work ten times and still waits on tickets. Platform engineering builds an internal developer platform that
removes that toil: a paved road that is easier to follow than to avoid. In this course you treat the platform as a
product with users and a roadmap, run Backstage locally as the portal, build golden-path templates that take a new
Brewbase service from nothing to production, offer databases through Crossplane APIs, share clusters safely between
teams, scale GitOps with Argo CD ApplicationSets, and measure whether any of it actually helped.

## Who it is for

- DevOps and SRE engineers whose job has become supporting many teams with shared tooling
- Learners on the **Platform Engineer** path (core course); optional for other paths
- Senior engineers asked to start or rescue an internal developer platform
- Tech leads and managers who must decide what a platform team builds and how to judge it

## What you will be able to do

- Write a platform product brief and roadmap grounded in developer research
- Design platform team boundaries and interaction modes
- Run Backstage with a full catalog, TechDocs and live Kubernetes status
- Build golden-path templates that create repository, CI, chart, GitOps registration and observability defaults
- Design self-service infrastructure APIs with Crossplane and expose them through the portal
- Run multi-tenant Kubernetes with quotas, policies and virtual clusters
- Manage many applications and clusters with ApplicationSets and pull-request promotion
- Measure platform impact with DORA, SPACE and DevEx-style metrics without harming teams
- Diagnose failures across every platform layer and plan platform upgrades

## How the course is organised

| Module | Title | Lessons | Hours (lessons) |
|---|---|---|---|
| C23-M1 | Platform engineering as a product discipline | 3 | 5.5 |
| C23-M2 | The developer portal with Backstage | 4 | 10.0 |
| C23-M3 | Golden paths and software templates | 4 | 10.0 |
| C23-M4 | Self-service infrastructure | 4 | 9.0 |
| C23-M5 | Multi-tenant Kubernetes platforms | 3 | 7.5 |
| C23-M6 | GitOps at platform scale | 3 | 7.5 |
| C23-M7 | Measuring, governing and evolving the platform | 4 | 10.5 |

25 lessons and 22 labs; 6 labs start from a deliberately broken platform.

## Time

About **60 hours** of lessons and labs plus about **30 hours** of practical assignments: roughly 90 hours, or
10-12 weeks at 8 hours a week. Project P18 is extra.

## Environment you need

- 16 GB RAM strongly recommended (module 7 runs Backstage, Argo CD, Crossplane, a database operator, Prometheus and
  Grafana across two kind clusters); 4+ CPU cores; 50 GB free disk
- Docker Engine or Podman with Compose v2, kind, kubectl, Helm 4, Argo CD CLI
- Node.js LTS and Yarn (Backstage), a local Forgejo Git server with an Actions runner
- Crossplane 2.x with provider-kubernetes and provider-helm
- **Cost: free.** One optional extension (C23-LAB14) backs a database API with a managed cloud database for about
  USD 1-3 if deleted within two hours.

## How to study it

1. Start with module 1 even if you are an experienced engineer: the product brief you write there drives every
   later design choice and is assessed in C23-SV4.
2. Keep one platform repository and one set of kind clusters for the whole course; each module adds a layer.
3. Treat the broken-platform labs as on-call shifts: restore service first, then fix causes, then write the note.
4. If your hardware is limited, run modules 2-4 on one cluster and stop Backstage when you do not need it.

## Prerequisites in short

Required: C15 Kubernetes, C11 CI/CD, C13 Terraform. Recommended: C21 DevSecOps (policies), C25 Observability,
C08 Go, C10 DevOps Fundamentals (DORA). See [Prerequisites.md](Prerequisites.md).

## Project

- **P18 Internal Developer Platform** (advanced): the capstone; C23-LAB25 is its starting point.

## What changed recently

Crossplane graduated in the CNCF (2025) and its 2.x model makes composite resources namespaced and treats claims as
legacy; CNCF TAG App Delivery was spun down and platform work moved under TAG Developer Experience (DEP-44). Flux
continues after Weaveworks closed (DEP-08). Golden paths must use Gateway API rather than the retired ingress-nginx
(DEP-04), avoid the changed Bitnami images and charts (DEP-27) and target Helm 4 (DEP-30b). The Kubernetes Dashboard
is archived (DEP-07). Backstage's new backend system is now the default for new apps.

## Status

Draft syllabus written 2026-11-11. No lessons, labs, diagrams or assessments exist yet, and nothing has been
executed or validated.
