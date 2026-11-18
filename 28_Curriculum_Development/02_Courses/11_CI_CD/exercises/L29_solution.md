# C11-L29 The broken-pipeline bank: reference solution

The eight broken pipelines and their fixes are in `labs/LAB29_The_Broken_Pipeline_Bank/`.

## Fault list and fixes

| # | Platform | Symptom | Root cause | Fix |
|---|---|---|---|---|
| 1 | GitHub Actions | Node 16 runtime blocked | Action version pinned to `node16` | Update action to current major version (`@v4`, `@v5`) |
| 2 | GitHub Actions | `upload-artifact` network error | `upload-artifact@v3` decommissioned | Update to `upload-artifact@v4` |
| 3 | GitLab | Deploy variable empty; job appears to pass | Protected variable not available on unprotected branch | Add a null-check guard; test from a protected branch |
| 4 | Jenkins | Agents offline after `docker compose pull` | Agent image updated to Java 17; controller requires Java 21 | Pin agent image to `jenkins/inbound-agent:...-jdk21` |
| 5 | Jenkins | Sandbox rejection on shared library method | New shared library method not approved in script security | Approve the method signature in Jenkins Manage > In-process Script Approval |
| 6 | Azure Pipelines | Runner not picking up jobs | Agent capability missing; job has a `demands:` the agent cannot meet | Add the capability to the agent (`jdk=21`) or remove/relax the demand |
| 7 | Bitbucket | Docker Hub `toomanyrequests` error | Runner has no authenticated Docker pull and hit the rate limit | Add `docker login -u $DOCKERHUB_USER -p $DOCKERHUB_TOKEN` to the step, or use the Nexus Docker proxy |
| 8 | GitHub Actions | `permissions:` denied on release creation | `GITHUB_TOKEN` lacks `contents: write` | Add `permissions: contents: write` at the job level |

## Sample incident note (Fault 1)

**Pipeline:** `orders-api CI` on GitHub Actions.
**Symptom:** "Error: This request has been blocked because it is using Node.js 16 actions" in the `Upload test results` step.
**Scope:** All runs of this workflow.
**Evidence:** The error message names `actions/upload-artifact@v3`; that version's `action.yml` specifies `using: node16`.
**Cause:** GitHub retired the Node 16 runtime; `upload-artifact@v3` relies on it.
**Fix:** Updated `uses: actions/upload-artifact@v3` to `uses: actions/upload-artifact@v4` in `.github/workflows/ci.yml`.
**Prevention:** Add Dependabot for GitHub Actions (`dependabot.yml` with `package-ecosystem: github-actions`) to automatically open PRs when action versions are updated.

## Marking the lab

- At least 6 of 8 pipelines fixed and green within the time box.
- Each incident note states: symptom (exact error), evidence (log line or tool output), cause (one sentence), fix (specific change), prevention (assigned action).
- No fix disables a test, a check or a security control to make the pipeline pass.
