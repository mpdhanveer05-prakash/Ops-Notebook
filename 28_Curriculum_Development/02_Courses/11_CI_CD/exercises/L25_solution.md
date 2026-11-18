# C11-L25 Practical assignment: reference solution and marking notes

## Threat model (shape of the answer for the lab workflows)

| Workflow | Trigger | Permissions | Secrets | Runner | Untrusted input | Executes | OWASP |
|---|---|---|---|---|---|---|---|
| issue-triage | issues opened | default (wide) | none | hosted | issue title | shell | SEC-4, SEC-5 |
| pr-preview | pull_request_target | default (wide) | all | hosted | fork code | `npm` scripts from the fork | SEC-4, SEC-5, SEC-6 |
| ci | push and pull_request | write-all | NPM_TOKEN | self-hosted | PR code | tests | SEC-4, SEC-5, SEC-6, SEC-7, SEC-3 (tag-pinned actions) |

## Hardened versions

See `labs/LAB25_*/files/solution/.github/workflows/`. Key changes: `permissions: contents: read` at the top of each workflow; `env` for the issue title; plain `pull_request` and no secrets for fork builds; hosted runner; no secret in the PR workflow (publishing moves to a tag or `main` workflow with an environment); actions pinned to full SHAs (the solution files use placeholders that must be replaced with real SHAs); `concurrency` and `timeout-minutes`.

## Dependabot

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule: {interval: weekly}
  - package-ecosystem: npm
    directory: /
    schedule: {interval: weekly}
```

## Analyser job (shape)

A job that downloads pinned releases of `actionlint` and `zizmor`, runs `actionlint` and `zizmor --min-severity=high .github/workflows`, and fails on a non-zero exit status. Keep one run's output as evidence.

## Marking

| Criterion | Points |
|---|---|
| Threat model table complete and correct (six identifiers or more) | 3 |
| Hardened workflow: permissions, pins, secrets, injection | 5 |
| Dependabot configuration | 2 |
| Analyser job and evidence | 2 |
| Demonstration that the exploit no longer works | 3 |

Pass: 12 of 15 with no missing item in the hardened workflow criteria.
