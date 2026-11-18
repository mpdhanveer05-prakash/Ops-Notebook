# C11-LAB12: Multibranch CI for orders-api and inventory-api

**Tier:** local-containers. **Cost:** free. **Time:** 2 to 3 hours. **Automation:** partial (see `lab.yaml`).

## Objective

Write Jenkinsfiles for `orders-api` (Node.js) and `inventory-api` (.NET 10) that lint, test, publish JUnit and coverage and archive outputs on the agents from C11-LAB11, with the credential injected from the Jenkins store. Create a Gitea organisation folder so every branch and pull request gets its own build. Success: feature branches and pull requests have builds, a failing test marks the PR as failed in Gitea, and the deploy token appears in no console log.

## Environment and prerequisites

- The **C11-LAB11 stack running with the solution applied** (controller, `agent-node`, `agent-dotnet`, Gitea): `bash ../LAB11_.../solution.sh` if needed.
- Ubuntu 24.04, `git`, `curl`. The agent images already carry Node.js 24 and the .NET 10 SDK.
- Lesson C11-L12. Free; no accounts.
- The `inventory-api` stand-in is a minimal ASP.NET Core API with xUnit tests, a `packages.lock.json`, `global.json`, analyzers as errors and an `.editorconfig`. Locally it was run with `dotnet restore --locked-mode`, `dotnet build`, `dotnet test` (6 tests) and `dotnet format --verify-no-changes` on SDK 10.0.403.

## Steps

1. **Prepare.** `bash setup.sh` adds the `deploy-token` secret-text credential through a second JCasC file (`~/c11-lab11/casc/10-lab12.yaml`), restarts the controller, and pushes both repositories to Gitea **without** Jenkinsfiles. Working copies are in `~/c11-lab12`.
2. **Write the Jenkinsfiles.** In `~/c11-lab12/orders-api` create `Jenkinsfile` with: agent label `node`; options for timeout, timestamps, a build discarder and `disableConcurrentBuilds`; stages Lint and Unit tests **in parallel** (the tests write JUnit XML with `node --test --test-reporter=junit`); a stage that binds `deploy-token` with `withCredentials` and prints only its length; a stage that runs only for pull requests (`when { changeRequest() }`); and a Package stage that archives a `.tgz`. A `post` block publishes the JUnit results and cleans the workspace. In `~/c11-lab12/inventory-api` create `Jenkinsfile` on agent label `dotnet`: restore with `--locked-mode`, format check, build, test with the `junit` logger and coverlet coverage, `recordCoverage`, publish and archive. Compare with `files/solution/` only after your attempt.
3. **Create the multibranch discovery in Jenkins** (UI):
   1. Manage Jenkins, System, **Gitea Servers**: add server name `gitea`, URL `http://gitea:3000`; tick *Manage hooks* and choose the `gitea-brewadmin` credentials (the plugin then registers webhooks itself). Save.
   2. New Item, name `brewbase`, type **Organization Folder**. Projects, Repository Sources: **Gitea Organization**; server `gitea`; credentials `gitea-brewadmin`; owner `brewadmin`.
   3. Behaviours: discover branches (all), discover pull requests from the origin repository. Save and wait for the scan, or choose "Scan Organization Folder Now".
4. **Push and open a pull request.** Push your Jenkinsfiles to `main`, create a branch `feature/add-notes`, change a file, push, and open a pull request in Gitea. `bash solution.sh` does this from the reference files.
5. **Break a test on purpose.** On the feature branch change `Stock.Available` (or `totalCents`) to return a wrong value; push. The branch job and the PR job fail; in Gitea the pull request shows a failing status check. Revert the change.
6. **Check the log.** Open the console log of any build with the credential stage and confirm the token is not in it; try `echo "$DEPLOY_TOKEN" | base64` in a scratch branch and observe that the transformed value is **not** masked, then delete that line and the log (Delete Build) - this is the masking limit from the lesson.

## Validation

```bash
bash check.sh
```

Checks, per repository: jobs exist for `main`, the feature branch and the PR; `main` built successfully; the deploy token is absent from the log. Plus a success status on the orders-api `main` commit in Gitea.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Scan finds no repositories | Gitea server not defined or wrong credentials | Re-check step 3.1; scan log of the organisation folder |
| `credentialsId 'deploy-token' not found` | The restart did not load `10-lab12.yaml` | `ls ~/c11-lab11/casc`; `docker compose logs jenkins | grep -i casc` |
| Stage 'Unit tests': no test results found | The test reporter wrote no file, or the path differs | Run the command locally in the agent container; list `junit.xml` |
| `dotnet restore --locked-mode` fails with NU1004 | The lock file is out of date with the project files | Regenerate locally with `dotnet restore --force-evaluate` and commit it |
| `dotnet: command not found` | The job ran on `agent-node` | Label must be `dotnet`; check the node's labels |
| No Gitea status on the commit | The Jenkins user lacks write access on the repository | Make `brewadmin` owner/collaborator with write; see the Gitea plugin notes |
| PR job never appears | Behaviour "discover pull requests" missing | Edit the organisation folder, add it, rescan |

## Cleanup

```bash
bash cleanup.sh        # deletes the inventory-api repository and the working copies; LAB11's cleanup.sh removes the stack
```

## Stretch goals

- Add a `matrix` over two Node versions using per-stage `agent { docker { image '...' } }` (needs the Docker socket on the agent: read the security note in the lesson first).
- Add `options { skipDefaultCheckout() }` and an explicit `checkout scm` into a custom directory.
- Add `when { branch 'main' }` to the Package stage so only `main` archives.
