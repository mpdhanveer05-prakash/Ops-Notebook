---
id: C23-L18
title: "Environment promotion and GitOps pipeline design"
course: C23
module: C23-M5
lesson_number: 18
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A service that only deploys to development is not production-ready. This lesson designs the Brewbase environment promotion pipeline: how a container image moves from dev through staging to production, what gates it must pass at each stage, and how the GitOps repository structures this flow.

## 2. Prerequisites

- C23-L10: Golden path to production with GitOps and observability defaults
- C15-L29: Argo CD and GitOps

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a multi-environment GitOps repository structure
2. Implement promotion gates (tests, approvals, canary) between environments
3. Automate image promotion using the Argo CD Image Updater
4. Understand the difference between push-based and pull-based promotion

## 4. Conceptual explanation

### GitOps repository structure for multi-environment

```
gitops-repo/
├── dev/
│   ├── orders-api/
│   │   └── values.yaml      # image.tag: sha-abc123
│   └── inventory-api/
│       └── values.yaml
├── staging/
│   ├── orders-api/
│   │   └── values.yaml      # image.tag: sha-abc123 (after dev passes gates)
│   └── inventory-api/
│       └── values.yaml
└── production/
    ├── orders-api/
    │   └── values.yaml      # image.tag: sha-xyz789 (approved by platform engineer)
    └── inventory-api/
        └── values.yaml
```

Each directory is watched by an Argo CD ApplicationSet. Promoting a service from dev to staging means opening a PR that updates the image tag in `staging/orders-api/values.yaml`.

**Two GitOps repository patterns:**

| Pattern | Structure | Trade-off |
|---|---|---|
| Mono-GitOps | All services and environments in one repository | Simple; one PR for cross-service changes; large repo at scale |
| Per-service GitOps | Each service has its own GitOps repository | Full isolation; harder to coordinate cross-service changes |

For Brewbase: **mono-GitOps** (one `gitops` repository for all services and environments). Simple for the current team size; can be split per-service if the repository becomes a bottleneck.

### Push-based vs. pull-based promotion

**Push-based:** CI pipeline updates the GitOps repository directly when a stage passes.
```
CI build passes → CI script: git commit image tag → Argo CD pulls → Deployed
```
Problem: CI pipeline must have write access to the GitOps repository. A compromised CI secret = attacker can deploy arbitrary images to production.

**Pull-based (image updater):** Argo CD Image Updater polls the container registry and updates the GitOps repository when a new tag matches a pattern.
```
Image pushed to registry → Argo CD Image Updater: detects new tag → Updates gitops/dev/ → Argo CD syncs
```
Benefit: CI never writes to the GitOps repository; the updater runs in the cluster with limited scope.

**For Brewbase dev environment:** Argo CD Image Updater (pull-based, automatic).
**For staging and production:** PR-based promotion with explicit approval gates.

### Argo CD Image Updater configuration

```yaml
# applications/brewbase-dev-services.yaml (ApplicationSet)
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: brewbase-dev-services
  namespace: argocd
spec:
  generators:
    - git:
        repoURL: http://localhost:3001/brewbase/gitops.git
        revision: main
        directories:
          - path: 'dev/*'
  template:
    metadata:
      name: 'dev-{{path.basenameNormalized}}'
      annotations:
        argocd-image-updater.argoproj.io/image-list: >
          app=localhost:5000/brewbase/{{path.basenameNormalized}}
        argocd-image-updater.argoproj.io/app.update-strategy: latest
        argocd-image-updater.argoproj.io/write-back-method: git
        argocd-image-updater.argoproj.io/git-branch: main
    spec:
      project: brewbase-dev
      source:
        repoURL: http://localhost:3001/brewbase/gitops.git
        targetRevision: main
        path: 'dev/{{path.basenameNormalized}}'
        helm:
          valueFiles: ["values.yaml"]
      destination:
        server: https://kubernetes.default.svc
        namespace: orders-team-dev
```

When a new image is pushed to `localhost:5000/brewbase/orders-api:sha-newcommit`, the Image Updater updates `dev/orders-api/values.yaml` with the new tag. No manual promotion needed in dev.

### Promotion gate: dev → staging

A CI pipeline job runs after dev deployment succeeds:

```yaml
# .forgejo/workflows/promote-to-staging.yaml
name: Promote to staging
on:
  workflow_dispatch:
    inputs:
      service:
        description: Service to promote
        required: true
      image_tag:
        description: Image tag to promote
        required: true

jobs:
  promote:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          repository: brewbase/gitops
          token: ${{ secrets.GITOPS_WRITE_TOKEN }}

      - name: Run integration tests in dev
        run: |
          kubectl run test-runner --image=brewbase/e2e-tests:latest \
            --namespace=orders-team-dev \
            --restart=Never \
            --rm -it -- \
            pytest tests/integration/ --service=${{ inputs.service }}

      - name: Open promotion PR
        run: |
          git checkout -b promote/${{ inputs.service }}/${{ inputs.image_tag }}
          
          # Update the staging values.yaml
          yq e ".image.tag = \"${{ inputs.image_tag }}\"" -i \
            staging/${{ inputs.service }}/values.yaml
          
          git commit -am "promote: ${{ inputs.service }} ${{ inputs.image_tag }} to staging"
          git push origin HEAD
          
          # Open PR via Forgejo API
          curl -X POST http://localhost:3001/api/v1/repos/brewbase/gitops/pulls \
            -H "Authorization: token ${{ secrets.GITOPS_WRITE_TOKEN }}" \
            -d '{"title":"[Promote] ${{ inputs.service }} to staging","head":"promote/${{ inputs.service }}/${{ inputs.image_tag }}","base":"main"}'
```

### Production promotion: PR with manual approval

```bash
# Production promotion is a manual PR to the gitops repository
# Platform engineer or service owner opens the PR after reviewing:
# - Staging metrics (error rate, latency)
# - Staging test results
# - Changelog / release notes

# The PR updates production/orders-api/values.yaml
# PR requires approval from: service owner + platform team member
# Argo CD syncs after PR is merged (or on a schedule with sync-windows)
```

### Argo CD Sync Windows for production

```yaml
# In the production Argo CD AppProject:
spec:
  syncWindows:
    - kind: allow
      schedule: "0 9-17 * * 1-5"   # allow auto-sync only Mon-Fri 9-17 IST
      duration: 8h
      applications: ["*"]
      namespaces: ["orders-team-prod"]
      clusters: ["*"]
    - kind: deny
      schedule: "0 0 * * *"         # deny all syncs at midnight (batch jobs)
      duration: 2h
```

Teams cannot accidentally deploy to production on weekends or during the nightly batch window.

## 5. Architecture and working principles

```mermaid
graph LR
    CI["CI: build + test"]
    DEV["dev environment\n(Image Updater: automatic)"]
    STAGING_GATE["Staging gate\n(integration tests + PR)"]
    STAGING["staging environment\n(PR-based, automatic sync after merge)"]
    PROD_GATE["Production gate\n(manual approval + sync window)"]
    PROD["production environment\n(PR-based, sync window Mon-Fri 9-17)"]

    CI --> DEV --> STAGING_GATE --> STAGING --> PROD_GATE --> PROD

    style CI fill:#1565c0,color:#fff
    style PROD fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The push-based CI secret that leaked:** A GCC's CI pipeline had write access to the production GitOps repository (push-based promotion). A developer accidentally committed the CI token to a service repository. An attacker found the token within hours and pushed a malicious image tag to production. After the incident: CI tokens limited to registry push only; GitOps repository writes done by the Image Updater (pull-based for dev) and by platform engineers (PRs for production). No CI pipeline ever writes to the production GitOps path.

**The sync window that prevented a midnight deployment:** A team merged a promotion PR at 23:45. Without a sync window, Argo CD would have deployed to production immediately. With the sync window (allow Mon-Fri 9-17), the deployment queued until 9:00 the next business day. The team woke up to a successful deployment during business hours. The sync window is not bureaucracy — it is the platform's deployment risk policy encoded as YAML.

**The image updater that promoted the wrong image:** An Argo CD Image Updater was configured with `update-strategy: latest` for the dev environment. A developer pushed a debug image (`sha-debug-nocache`) to the registry. The Image Updater detected it as the latest tag and deployed it to dev. The debug image had disabled authentication. The Brewbase team discovered it 2 hours later. Fix: use digest-pinned promotion (not `latest` strategy); update-strategy changed to `semver` with `v[0-9]+.[0-9]+.[0-9]+` pattern so only versioned tags trigger auto-promotion.

## 7. Technical demonstration

```bash
# Install Argo CD Image Updater
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj-labs/argocd-image-updater/stable/manifests/install.yaml

# Configure registry credentials
kubectl create secret generic image-updater-secret \
  --from-literal=registries.yaml='
registries:
  - name: Brewbase local registry
    api_url: http://localhost:5000
    prefix: localhost:5000
    insecure: true
' -n argocd

# Check Image Updater logs
kubectl logs -n argocd deployment/argocd-image-updater --tail=50 -f

# Manually trigger a promotion PR (staging)
curl -X POST \
  http://localhost:3001/api/v1/repos/brewbase/gitops/pulls \
  -H "Authorization: token $GITOPS_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "title": "[Promote] orders-api sha-abc123 to staging",
    "head": "promote/orders-api/sha-abc123",
    "base": "main",
    "body": "Auto-promotion after dev integration tests passed"
  }'
```

## 8. Hands-on lab

**Lab C23-LAB18: Build the promotion pipeline**

Configure Argo CD Image Updater for automatic dev promotion, implement the staging promotion CI workflow, and add a sync window for production.

**Success criteria:**
- Image Updater detects new image in registry and updates `dev/orders-api/values.yaml`
- Staging promotion CI workflow opens a PR with integration test results
- Argo CD sync window denies production deployment outside of Mon-Fri 9-17
- Production deployment requires a merged PR (no direct push to `production/`)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| CI pipeline with write access to production GitOps path | Security risk: compromised CI secret = production deployment | Limit CI tokens to registry push; use PR-based promotion with human approval for production |
| No sync window | Production deployments happen at midnight, weekends | Add `syncWindows` to the production AppProject |
| `update-strategy: latest` in Image Updater | Debug/experimental images auto-promoted | Use semver or digest-pinned strategy |

## 10. Best practices

1. **Never give CI write access to the production GitOps path** — CI tokens should push images to the registry only; production changes are made via PRs with approval.
2. **Encode the deployment policy as sync windows** — "no production deploys on weekends" is a sync window, not a verbal rule.
3. **Promotion PRs are the audit log** — every production deployment must have a PR that lists what changed, who approved it, and what tests passed.
4. **Gate on metrics, not just tests** — before promoting to production, check staging error rate and P99 latency; if they exceed SLO thresholds, block the promotion automatically.
5. **Use digest-pinned images in production** — `image:sha256:abc...` is immutable; `image:latest` is not; production should always use digest-pinned or version-tagged images.

## 11. Knowledge check

1. Pull-based promotion (Argo CD Image Updater) is more secure than push-based (CI writes to GitOps repo) because:
   a) Pull-based promotion is faster
   b) CI tokens no longer need write access to the GitOps repository — only the Image Updater (running in the cluster with limited scope) writes to the GitOps repository; a compromised CI secret cannot trigger a deployment
   c) Pull-based promotion supports more registries
   d) Argo CD Image Updater does not require authentication

2. An Argo CD Sync Window with `kind: allow, schedule: "0 9-17 * * 1-5"` means:
   a) Argo CD allows connections only during business hours
   b) Automated syncs for the matched applications are only permitted Mon-Fri between 09:00 and 17:00 — syncs triggered outside this window are queued until the next allowed window; this encodes the deployment policy as YAML in the platform configuration
   c) The Argo CD UI is only accessible during business hours
   d) Sync windows apply to all namespaces by default

3. Using `update-strategy: semver` instead of `latest` in Argo CD Image Updater prevents:
   a) Multiple image updates in the same minute
   b) Non-versioned tags (debug images, test builds, `latest`, `main-branch`) from triggering automatic promotion — only images with semver tags (e.g., `v1.2.3`) match the strategy, so experimental pushes to the registry do not accidentally deploy to dev
   c) The Image Updater from updating production environments
   d) Argo CD from syncing after the image is updated

4. The promotion PR pattern (CI opens a PR to the GitOps repo; a human approves; Argo CD syncs after merge) for production is valuable because:
   a) It is required by Argo CD
   b) It creates an audit trail for every production change (what image was promoted, who approved it, what tests passed) and enforces a human review gate — the GitOps repository becomes the source of truth for what is deployed and when
   c) It is faster than direct image tag updates
   d) It prevents Argo CD from detecting image changes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the full promotion policy for Brewbase: (a) dev (automatic, Image Updater), (b) staging (automated tests + PR, no manual approval), (c) production (manual approval + sync window). Write the Argo CD AppProject YAML for each environment with the appropriate sync windows and source/destination restrictions.
2. Write a promotion gate script that checks staging metrics before opening a promotion PR to production. The script queries Prometheus for: (a) error rate over the last 30 minutes, (b) P99 latency over the last 30 minutes. If either exceeds the SLO threshold (error rate > 1%, P99 > 500ms), the script exits with error and does not open the PR. Write the Python script.
3. Research progressive delivery in GitOps: how do Flagger and Argo Rollouts integrate with Argo CD for canary promotions? In a canary deployment, what does "10% of traffic" mean in terms of Kubernetes Deployments and Services? What metric (error rate? latency?) should trigger a rollback? Write a Flagger Canary resource YAML for the orders-api service.

## 13. Lesson summary

Environment promotion moves a container image from dev through staging to production, with gates at each step. Dev uses pull-based promotion (Argo CD Image Updater) for speed; CI never writes to the GitOps repository. Staging promotion requires a PR with integration tests; production requires manual approval and a sync window (Mon-Fri 9-17). The GitOps repository structure (`dev/`, `staging/`, `production/`) is the source of truth for what is deployed where. Sync windows encode the deployment policy in YAML, preventing weekend and midnight deployments without human intervention. Push-based CI promotion is a security risk — a compromised CI token should never be able to deploy to production.

## 14. Further learning

- [Argo CD Image Updater](https://argocd-image-updater.readthedocs.io/) — official reference
- [Argo CD Sync Windows](https://argo-cd.readthedocs.io/en/stable/user-guide/sync_windows/) — policy reference
- [Flagger progressive delivery](https://docs.flagger.app/) — canary promotions with metric-based analysis
- [GitOps repository structures](https://argo-cd.readthedocs.io/en/stable/user-guide/best_practices/) — Argo CD best practices
