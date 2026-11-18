---
id: C11-L20
course: C11
module: C11-M4
title: Release management
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L03, C09-L09]
environment: saas-free
cost: "Free (public GitHub repository; flagd runs locally in a container)."
tools: ["GitHub Actions", "release-please", "OpenFeature with flagd", "Docker Compose", "git, bash", "Node.js (local)"]
diagrams: []
labs: [C11-LAB20]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Release management

## 1. Lesson introduction

The `orders-api` team tags releases by hand: a developer edits `CHANGELOG.md`, runs `git tag -a v1.4.3 -m "Release 1.4.3"` from memory, and writes the GitHub release notes in the portal. Last sprint, two developers tagged at the same time, the tags disagreed, and the changelog entry for the payment feature was missed. Meanwhile, the team wants to release a rewritten checkout flow to 10 % of customers first, but the only way to do that today is to keep two versions of the code alive in separate branches, which is expensive to maintain.

This lesson automates versioning and changelog generation from commit messages, compares release models, and replaces the dual-branch strategy with a feature flag managed through OpenFeature.

**The problem this lesson solves:** consistent, automated releases with no manual changelog editing, and the ability to separate deployment from release with a feature flag.

## 2. Prerequisites

- C11-L03: CI for orders-api; tags, semantic versioning recap.
- C09-L09: semantic versioning, `git tag`, `git describe`; this lesson builds directly on those concepts.
- Conventional Commits format is introduced here from scratch; no prior reading required.
- Basic Node.js and npm (for running `orders-api` locally in the lab).

**Self-check:**

1. What does semantic versioning's MINOR increment mean? (A new, backwards-compatible feature was added; existing consumers do not need to change.)
2. What is `git tag -a` versus `git tag`? (Annotated tags store tagger name, date and message; lightweight tags are just a pointer. GitHub Releases require annotated tags to show tagger information correctly.)
3. What is a hotfix in the context of release branching? (A fix applied directly to a release or production branch and cherry-picked back to the main branch, bypassing the normal flow to minimise time-to-fix.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Automate versioning, changelogs and release notes from Conventional Commits using release-please.
2. Choose a release model (continuous, release train, release branches) and design a hotfix process for a team's context.
3. Separate deployment from release with feature flags managed through OpenFeature with flagd.
4. Design change-management evidence that comes from the pipeline rather than meetings.

## 4. Conceptual explanation

### 4.1 Conventional Commits

Conventional Commits is a lightweight convention for commit messages that makes the history machine-readable. The format:

```
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

**Types and their version bumps:**

| Type | Example | Version bump |
|---|---|---|
| `feat` | `feat(orders): add batch order endpoint` | MINOR |
| `fix` | `fix(orders): correct discount rounding` | PATCH |
| `feat!` or `BREAKING CHANGE:` | `feat!: remove v1 endpoints` | MAJOR |
| `chore`, `docs`, `test`, `ci`, `refactor`, `perf` | `chore: update dependencies` | None |

A `!` after the type or a `BREAKING CHANGE:` footer triggers a MAJOR bump. A `feat` with a scope triggers a MINOR bump. A `fix` triggers a PATCH bump. `chore`, `docs` and `test` do not change the version.

The commit message is the contract between developers and the release tooling. If the team is inconsistent ("Fixed stuff", "WIP", "asdf"), the tooling degrades to the same quality. Linting commit messages with `commitlint` in a pre-commit hook or a CI check enforces the format before it matters.

### 4.2 release-please vs semantic-release

Both tools automate versioning and changelog generation from Conventional Commits. They differ in approach:

| Aspect | release-please (Google) | semantic-release |
|---|---|---|
| Mechanism | Opens a "Release PR" with a bumped version and updated changelog; merge it to release | Runs in CI on every push; tags and publishes automatically |
| Human control | High: a human merges the Release PR | Low: fully automated; requires process discipline |
| Changelog location | `CHANGELOG.md` in the repository | Generated release notes; optional `CHANGELOG.md` |
| Monorepo support | Yes, via manifest and configuration per package | Via plugins |
| Configuration | `release-please-config.json` and `.release-please-manifest.json` | `.releaserc.json` or `package.json` |
| Preferred when | The team wants to review and batch changes before tagging | Continuous deployment; every merged commit becomes a release |

This lesson uses **release-please** because the Release PR gives the team a review point without manual changelog editing.

**release-please workflow:**

1. Developer merges a `feat` or `fix` commit to `main`.
2. The `release-please-action` GitHub Action opens a PR titled "chore(main): release 1.5.0" with an updated `CHANGELOG.md` and a bumped version in `package.json`.
3. The team reviews and merges the Release PR when ready.
4. release-please tags the merge commit and creates a GitHub Release with the changelog as the body.

```yaml
# .github/workflows/release.yml
name: Release
on:
  push:
    branches: [main]
jobs:
  release:
    runs-on: ubuntu-latest
    permissions:
      contents: write
      pull-requests: write
    outputs:
      release_created: ${{ steps.rp.outputs.release_created }}
      tag_name: ${{ steps.rp.outputs.tag_name }}
    steps:
      - uses: googleapis/release-please-action@v4
        id: rp
        with:
          release-type: node
```

After the Release PR is merged, the same workflow run detects `release_created: true` and can trigger a deployment or upload artifacts to the release.

### 4.3 GitHub Releases and artifact checksums

A GitHub Release is attached to a tag and can hold binary assets. For `orders-api` the release holds the Docker image digest and a checksum file:

```yaml
      - if: steps.rp.outputs.release_created
        run: |
          echo "${{ steps.push.outputs.digest }}" > orders-api.digest
          sha256sum orders-api.digest > orders-api.sha256
      - if: steps.rp.outputs.release_created
        uses: softprops/action-gh-release@v2
        with:
          tag_name: ${{ steps.rp.outputs.tag_name }}
          files: |
            orders-api.digest
            orders-api.sha256
```

Consumers can verify: `sha256sum --check orders-api.sha256`. Attaching the digest (not the full image) keeps the release asset small while making provenance verifiable without pulling the full image.

### 4.4 Release models

**Continuous deployment.** Every commit to `main` that passes CI is deployed to production. No release train, no branching strategy beyond short-lived feature branches. Appropriate when: the team has high test coverage and confidence, the product can tolerate very frequent changes, and all users share one production environment. `orders-api` in the lab uses this model.

**Release train.** Changes are batched on a schedule (weekly, bi-weekly, monthly) and deployed together. Each train has a cut-off: features merged after the cut-off ride the next train. Appropriate for: mobile apps (store review cycles), teams with many stakeholders, services with hard change windows.

**Release branches.** Long-lived `release/1.x` branches receive only backported fixes; new features go to `main` and to the next major release branch. Used by: projects with multiple simultaneously supported versions (databases, language runtimes, enterprise software). Costly to maintain; most SaaS teams avoid it.

**Hotfix flow for a continuous deployment model:**

1. Create `hotfix/fix-critical-bug` from the production tag: `git checkout -b hotfix/1.4.4 v1.4.3`.
2. Apply the fix; commit as `fix: correct null pointer in checkout`.
3. Open a PR against `main`; it will also trigger a CI run from the hotfix branch.
4. If the fix is unrelated to other pending work, merge the PR, let release-please open a release PR for `1.4.4`, and merge immediately.
5. No separate cherry-pick step: `main` is always the source of truth.

For release-branch models, cherry-pick the fix to the affected release branches and tag there.

### 4.5 Feature flags with OpenFeature and flagd

A **feature flag** decouples deployment from release: the new code is deployed but inactive; a flag switch makes it visible to users without a new deployment.

**OpenFeature** is a CNCF standard (graduated project) that defines a vendor-agnostic SDK interface. The application code calls the OpenFeature API; the flag evaluation is done by a **provider** (a backend that knows the flag values). **flagd** is a lightweight, open-source flag daemon that reads flag definitions from a file, a git repository or a Kubernetes ConfigMap and serves them over gRPC or HTTP.

**Flag lifecycle:**

1. **Birth:** create a flag with a default of `off`, deploy the code that checks it.
2. **Gradual rollout:** enable for internal users, then a percentage, then all.
3. **Full rollout:** flag is always `on`; code path is now the default.
4. **Death:** remove the flag check from the code and the flag definition. Flag debt accumulates when flags are never removed; a flag that has been `on` for six months and never turned off is dead code with extra steps.

**Example flag definition (flagd JSON):**

```json
{
  "flags": {
    "new-checkout-flow": {
      "state": "ENABLED",
      "variants": {
        "on": true,
        "off": false
      },
      "defaultVariant": "off",
      "targeting": {
        "fractional": [
          { "targetingKey": true },
          ["on", 10],
          ["off", 90]
        ]
      }
    }
  }
}
```

This flag evaluates to `on` for 10 % of requests (consistent per targeting key, e.g. user ID) and `off` for the rest.

**Node.js usage with OpenFeature SDK:**

```javascript
const { OpenFeature } = require('@openfeature/server-sdk');
const { FlagdProvider } = require('@openfeature/flagd-provider');

await OpenFeature.setProviderAndWait(new FlagdProvider({ host: 'flagd', port: 8013 }));
const client = OpenFeature.getClient();

const useNewCheckout = await client.getBooleanValue('new-checkout-flow', false, {
  targetingKey: req.user.id,
});
if (useNewCheckout) {
  return newCheckoutHandler(req, res);
} else {
  return legacyCheckoutHandler(req, res);
}
```

### 4.6 Change management from the pipeline

Regulated industries require evidence that every production change was reviewed and approved. The pipeline can produce this evidence:

| Evidence type | Source |
|---|---|
| Pull request review | GitHub PR with required reviewers; the merge event is the review record |
| Automated test results | Published test reports in the pipeline run |
| Security scan results | SAST/SCA reports attached to the run (C11-L26) |
| Deployment approval | Environment approval (C11-L17/18) with approver name and timestamp |
| Deployment marker | A timestamped event sent to an observability platform (C25) |
| Release notes | GitHub Release generated by release-please from Conventional Commits |

A change-management process that relies on a weekly meeting to discuss planned changes can be replaced by: PR review (the meeting), merge to `main` (the approval), and a release PR (the release record). The pipeline is the audit trail.

### Key terms

| Term | Definition |
|---|---|
| Conventional Commits | A commit message format that encodes the type of change (`feat`, `fix`, `BREAKING CHANGE`) to enable automated versioning |
| release-please | A tool (GitHub Action) that opens a Release PR with a bumped version and changelog from Conventional Commits |
| GitHub Release | A named artifact attached to a tag in GitHub, with release notes and optional binary assets |
| release train | A scheduled release model that batches changes from `main` on a fixed cadence |
| feature flag | A runtime switch that enables or disables a code path without a new deployment |
| OpenFeature | A CNCF open standard for feature flags with a vendor-agnostic SDK interface |
| flagd | An open-source flag daemon that evaluates OpenFeature flags from a file or config source |
| flag debt | Accumulated feature flags that are always `on` or `off` and have never been removed from the code |

## 5. Architecture and working principles

```mermaid
flowchart TD
    DEV["Developer merges feat commit to main"]
    RP["release-please-action\nopens Release PR\n(bumped version + CHANGELOG.md)"]
    REVIEW["Team reviews\nand merges Release PR"]
    TAG["release-please creates tag\nand GitHub Release\n(attaches digest + sha256)"]
    CD["CD pipeline triggers\non release tag\ndeploys image by digest"]
    FLAG["Feature flag in flagd\ncontrols new-checkout-flow\nfor 10% of users"]

    DEV --> RP
    RP --> REVIEW
    REVIEW --> TAG
    TAG --> CD
    CD --> FLAG
```

## 6. Real-world engineering examples

**Missed changelog entry.** A team manually maintained `CHANGELOG.md`. A `fix` commit was squashed with a `chore` commit in a PR and both were committed as a single message. The changelog entry was not written. After migrating to release-please, every `fix:` and `feat:` commit appears in the Release PR diff; the team reviews the changelog before merging.

**Flag debt.** A startup accumulated 43 feature flags over 18 months. 31 were always `on`. When a new engineer read the code, she counted 31 `if (useFeatureX)` blocks with dead `else` branches. The team spent a sprint removing them. They now enforce a flag lifecycle by adding a `// TODO: remove flag by <date>` comment and a CI check that fails when the date is past.

**Pipeline as change record.** A fintech company replaced a CAB (Change Advisory Board) meeting with a GitHub PR requirement and an environment approval. The auditor's question "who approved this change?" is answered by the GitHub PR reviewer and the environment approval event, both timestamped and linked to the deployment run.

## 7. Technical demonstration

**release-please configuration:**

```json
// release-please-config.json
{
  "packages": {
    ".": {
      "release-type": "node",
      "changelog-sections": [
        { "type": "feat", "section": "Features" },
        { "type": "fix", "section": "Bug Fixes" },
        { "type": "perf", "section": "Performance Improvements" },
        { "type": "deps", "section": "Dependencies", "hidden": false }
      ]
    }
  }
}
```

```json
// .release-please-manifest.json
{
  ".": "1.4.3"
}
```

**Triggering a version bump:**

```bash
git commit -m "feat(checkout): add Apple Pay support"
git push origin main
# release-please opens PR: "chore(main): release 1.5.0"
# CHANGELOG.md will include: "### Features\n- **checkout:** add Apple Pay support"
```

**Running flagd locally:**

```bash
docker run -d --name flagd -p 8013:8013 \
  -v $(pwd)/flags:/etc/flagd \
  ghcr.io/open-feature/flagd:latest start \
  --uri file:/etc/flagd/flags.json
```

**Verifying flag evaluation:**

```bash
curl -s -X POST http://localhost:8013/schema.v1.Service/ResolveBoolean \
  -H "Content-Type: application/json" \
  -d '{"flagKey":"new-checkout-flow","context":{"targetingKey":"user-42"}}' | jq .
# Expected: { "value": false, "reason": "TARGETING_MATCH", "variant": "off" }
```

## 8. Hands-on lab

**C11-LAB20: Automated releases and a feature flag for orders-api**

Full instructions: `labs/LAB20_Automated_Releases_And_A_Feature_Flag_For_Orders_Api/README.md`

**Overview.** You configure release-please on the `orders-api` repository, merge a series of `feat` and `fix` commits, review and merge the Release PR, verify the GitHub Release and its attached digest, and trigger the CD pipeline from the release tag. You then add a feature flag (`new-checkout-flow`) to flagd and wire the OpenFeature SDK into `orders-api` to serve the new checkout handler to 10 % of requests. As a stretch goal, write a CI step that fails when any flag in `flags.json` has a last-modified date more than 90 days in the past.

**Tier:** saas-free. **Cost:** Free on public GitHub; flagd runs locally in a container.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| release-please opens a PR with version `0.0.1` | `.release-please-manifest.json` is missing or has the wrong starting version | Create the manifest with the current version as the starting point |
| Release PR never appears | No `feat:` or `fix:` commits have been merged since the last release | Push a commit with a valid Conventional Commits type |
| Changelog entry is missing for a commit | The commit message does not follow Conventional Commits (`fix: ...`) | Add `commitlint` to enforce the format; squash PRs with the right type |
| flagd returns `FLAG_NOT_FOUND` | The flag key in the code does not match the key in `flags.json` | Check case-sensitivity; the flag key is an exact string match |
| OpenFeature SDK connects but flag always returns default | The flagd provider is not set, or the provider is set after the first evaluation | Call `setProviderAndWait` before any evaluation |
| GitHub Release has no assets | The asset upload step runs before the release is created, or `release_created` output is not checked | Gate the asset step on `steps.rp.outputs.release_created == 'true'` |
| `fractional` targeting is not stable | No targeting key is provided to the evaluation | Pass a stable identifier (user ID, session ID) as `targetingKey` in the evaluation context |

## 10. Best practices

1. **Lint commit messages.** A `commitlint` check on PRs ensures `feat:` and `fix:` messages are correct before they reach `main` and release-please.
2. **Review the Release PR.** release-please opens a PR, not a direct push. Use it as a checkpoint: does the changelog reflect what the team shipped? Is anything missing?
3. **Attach verifiable artifacts to GitHub Releases.** The image digest and its checksum allow any consumer to verify provenance without pulling the image.
4. **Choose the simplest release model that fits the team.** Continuous deployment is the default for most web services; add a train or branching only when the team's constraints require it.
5. **Give feature flags a death date.** Create a tracking issue or TODO comment when a flag is born; delete it and its code path when the rollout is complete.
6. **Never use flags as a substitute for good tests.** A flag that hides a known bug rather than releasing a tested feature is technical debt with a switch on it.
7. **Keep flagd configuration in version control.** A flag change is a code change and should go through PR review, not a portal click.

## 11. Knowledge check

Answers are in `exercises/L20_answers.md`.

1. **(Multiple choice)** Which Conventional Commits type triggers a MAJOR version bump?
   a) `fix!`  b) `feat!`  c) `chore`  d) `docs`

2. **(Conceptual)** Explain the difference between deploying a feature and releasing a feature. Give an example of how a feature flag enables this separation.

3. **(Practical)** Write the release-please GitHub Actions YAML snippet that opens a Release PR on every push to `main` and uploads a digest file to the release when `release_created` is true.

4. **(Scenario)** A team uses semantic-release and deploys to production on every merged commit. A `fix:` commit is merged at 11:45 PM on a Friday. What happens? Is this a problem with the tool or the process?

5. **(Conceptual)** Describe the flag lifecycle from birth to death. What is flag debt, and why is it harmful?

6. **(Scenario)** A developer checks the CHANGELOG and finds the payment feature is missing. The commit was `update payment logic`. How did release-please handle this commit, and what should the team do?

7. **(Practical)** Write the flagd flag definition JSON for a flag `dark-mode` that is enabled for 50 % of users by targeting key, with `on` and `off` variants and a default of `off`.

8. **(Conceptual)** Describe three types of change-management evidence that a CI/CD pipeline can produce automatically, and name the pipeline component that generates each one.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants automated releases for `orders-api` and a feature flag to safely roll out the new checkout flow.

**Requirements.** Complete **C11-LAB20** and in addition:

1. Configure release-please with a `release-please-config.json` and manifest for `orders-api`.
2. Merge at least three commits (one `feat`, one `fix`, one `chore`) and show the Release PR that release-please opens.
3. Merge the Release PR and show the resulting GitHub Release with the correct semver tag and changelog.
4. The release workflow attaches `orders-api.digest` and `orders-api.sha256` to the GitHub Release; verify the checksum locally.
5. Add the OpenFeature SDK to `orders-api` and wire the `new-checkout-flow` flag; `GET /checkout?user=X` must call the new handler for 10 % of values and the legacy handler for the other 90 %.
6. Start flagd locally and show the flag returning `on` for at least one user and `off` for another.
7. Write a CI step that reads `flags.json`, finds any flag with `"state": "ENABLED"` whose `defaultVariant` is `"on"` and whose flag entry has a `createdAt` date more than 90 days ago, and fails the build with a message listing the stale flags.
8. `bash check.sh` prints PASS for every check.

Acceptance: GitHub Release screenshot with assets; local flagd demo showing split behaviour; CI check failing on a stale flag and passing after removing it. Hints: `exercises/L20_hints.md`. Reference solution: `exercises/L20_solution.md`.

## 13. Lesson summary

- Conventional Commits encodes change type (`feat`, `fix`, `BREAKING CHANGE`) in the message; release-please reads the history and opens a Release PR with a bumped version and changelog.
- release-please gives the team a review point before tagging; semantic-release fully automates the process, requiring stricter process discipline.
- GitHub Releases attach release notes and binary assets to a tag; attaching an image digest and checksum file makes provenance verifiable.
- Release models: continuous (every commit), train (scheduled batch), release branches (multiple live versions); choose the simplest one that fits the team's constraints.
- Feature flags (OpenFeature + flagd) separate deployment from release: code is deployed inactive, a flag switch makes it visible, a gradual rollout reduces blast radius; remove flags when the rollout is complete.
- Change-management evidence comes from the pipeline: PR review, test reports, security scans, environment approvals, deployment markers and GitHub Releases are all timestamped and linked.

**Next:** C11-L21 covers deployment strategies and safe database changes.

## 14. Further learning

All optional.

- **Conventional Commits specification** (community): full specification and examples. https://www.conventionalcommits.org/
- **release-please** (Google): configuration, monorepo support, changelog customisation. https://github.com/googleapis/release-please
- **semantic-release** (community): automated versioning and publishing from Conventional Commits. https://semantic-release.gitbook.io/semantic-release/
- **OpenFeature specification** (CNCF): SDK, provider interface, targeting rules. https://openfeature.dev/docs/reference/intro/
- **flagd** (OpenFeature community): running flagd, flag definition format, fractional targeting. https://flagd.dev/
