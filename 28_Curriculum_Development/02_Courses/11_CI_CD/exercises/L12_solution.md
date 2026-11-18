# C11-L12 Declarative pipelines and multibranch projects: reference solution and marking notes

`labs/LAB12_Multibranch_CI_For_Orders_Api_And_Inventory_Api/files/solution/Jenkinsfile.orders-api` and `Jenkinsfile.inventory-api` are the reference Jenkinsfiles; `solution.sh` commits them, creates a feature branch and a pull request per repository. The Node.js and .NET parts were run on the authoring machine; the Jenkins and Gitea parts were not.

## What the reference does

| Requirement | Where |
|---|---|
| 1. Options and JUnit in `post { always }` | `options { timeout; timestamps; buildDiscarder; disableConcurrentBuilds }`; `junit allowEmptyResults: false` |
| 2. orders-api parallel with failFast; inventory-api restore, format, build, test, coverage | `parallel` with `failFast true`; `dotnet restore --locked-mode`; `dotnet format --verify-no-changes`; `recordCoverage` with the Cobertura parser |
| 3. PR-only stage | `when { changeRequest() }` printing `env.CHANGE_ID` and `env.CHANGE_TARGET` |
| 4. Credential stage | `withCredentials([string(...)])` with a single-quoted `sh` that prints only the length |
| 5. Failing PR check | A wrong return value on a branch fails the unit tests; the status is posted to the PR |
| 6. PIPELINE.md | See the model below |

## Model PIPELINE.md (about 120 words)

The credential check and the artifact publishing steps are identical in both repositories; they should move to a shared library as `checkCredential()` and `publishArtifacts()`, so a fix is made once and versioned. A malicious pull request could rewrite the Jenkinsfile to print or exfiltrate `deploy-token`. Two settings stop it: the organisation folder's trust level for pull requests from forks (untrusted contributors build with the target branch's Jenkinsfile), and the credential's scope: `deploy-token` is bound only in a stage that runs for protected branches, and PR builds run on agents with no route to production. A secret scanner stage adds a second defence.

## Marking notes

- Full marks require each requirement demonstrated with evidence (log excerpt, Gitea status, `grep` output), not only the files.
- Common errors: `|| true` after the test command; double-quoted `sh` with a secret; `allowEmptyResults: true`; running format and build in parallel on one workspace; claiming the credentials are safe because they are masked.
- Deduct if `env`, `set -x` or any transformed secret is shown in a log that is left in the build history.
- If the learner changes the plugin set, check it still passes the C11-LAB11 checks.
