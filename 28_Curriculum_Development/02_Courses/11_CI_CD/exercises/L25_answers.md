# C11-L25 Knowledge check: answers

1. **(b) `pull_request_target`.** It runs the base branch's workflow with secrets and a write-capable token. `pull_request` from a fork gets no secrets and a read-only token.
2. **(c) CICD-SEC-4 Poisoned Pipeline Execution.** (SEC-1 flow control, SEC-3 dependency chain abuse, SEC-9 artifact integrity.)
3. Expressions are replaced by their value before the shell runs, so a title containing quotes and shell syntax becomes part of the command and can run arbitrary commands. In `env` the value is stored as a variable and the shell sees `$TITLE` as data, not as code. It must still be quoted and never `eval`-ed.
4. A SHA identifies exact content, so the publisher cannot change what the reference points to (a tag can be moved). Cautions: use the full 40-character SHA from the action's own repository (a commit that exists only in a fork can look valid); and pins freeze you, so automate updates (Dependabot or Renovate) and review them.
5. The attacker opens a PR with a changed build script or `package.json` script; the workflow runs it with a write-capable token and secrets, so it can push code, create releases or steal secrets. Minimum changes: do not check out or execute PR code in `pull_request_target` (use `pull_request` with no secrets), set `permissions: contents: read`, and use no secrets in that workflow.
6. Workflow 1, on `pull_request`, builds the fork's code with no secrets and read-only token and uploads the build size as a small data artifact. Workflow 2, on `workflow_run` of the first, runs trusted code from the base branch, downloads only the artifact, validates it as data (for example, parse a number, do not execute anything), and posts the comment with a narrowly scoped token.
7. One person can merge and deploy alone: CICD-SEC-1 Insufficient Flow Control Mechanisms. Long-lived cloud key in a secret: CICD-SEC-6 Insufficient Credential Hygiene. Mutable image tag deployed to production: CICD-SEC-9 Improper Artifact Integrity Validation (also CICD-SEC-3 if it is a third-party image).
8. ```yaml
   permissions:
     contents: read
   jobs:
     publish:
       permissions:
         contents: read
         packages: write
   ```
9. Any three: it persists between jobs (files, processes, caches survive); it runs on your network with access to internal systems; pull-request code on a public repository can run arbitrary commands on it; it may hold credentials or tools; it must be patched and monitored by you; jobs from different trust levels can share it.
