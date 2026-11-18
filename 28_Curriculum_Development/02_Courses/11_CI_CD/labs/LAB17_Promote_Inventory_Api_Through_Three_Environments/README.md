# C11-LAB17: Promote inventory-api through three environments

**Tier:** local-vm. **Cost:** free (Azure DevOps free organisation; dev, staging and production are local Ubuntu 24.04 VMs registered as environment resources; no Azure subscription). **Time:** 3 to 4 hours. **Automation:** manual (see `lab.yaml`).

## Objective

Extend the inventory-api pipeline into Build, Dev, Staging and Production stages using shared templates, with deployments to VM resources running the service under systemd, automatic deployment to dev, a **branch control** check on staging and **manual approval** for production. Success: production runs the same artifact version as staging, a pipeline from a feature branch cannot reach staging, and redeploying the previous run restores the previous version within five minutes.

## Environment

- C11-LAB15 and C11-LAB16 done: organisation, project, `BrewbaseLocal` pool with an online agent (it needs the .NET 10 SDK access: `UseDotNet@2` installs it), the inventory-api repository.
- Three Ubuntu 24.04 VMs reachable from your machine and able to reach `dev.azure.com`: `dev` (192.168.56.21), `staging` (.22), `production` (.23). Any addresses work; adjust `check.sh` variables.
- A user who can approve (yourself, or a second Azure DevOps user). With one user, set "Allow approvers to approve their own runs" on the production approval (the course lab permits it; real policy usually forbids it).
- Free-plan note: the free organisation gets **one self-hosted parallel job** (verified in C11-L15). Stages here run one after another, so one job is enough; a run waiting for approval consumes no parallel job.
- The pipeline publishes a **self-contained** `linux-x64` build so the VMs need no .NET runtime. (Unverified here: requires the runtime pack to download on the build agent.)

## Steps

1. **Repository.** Copy `files/inventory-api/` over your repository: it now contains `azure-pipelines.yml` (entry, `extends`), `templates/` (release pipeline, build stage, deploy stage) and `deploy/deploy.sh`. Commit on `main`. Do **not** run it yet.
2. **Prepare each VM.** Copy `files/vm/` to the VM, create a normal Linux user `azagent` (the pipeline agent's user), and run `sudo bash prepare_vm.sh azagent`. It creates the service user, the folders, the systemd unit and a sudoers rule that lets `azagent` restart only `inventory-api`.
3. **Create the environments.** Pipelines, Environments: create `dev`, `staging`, `production`. In each, Add resource, Virtual machines, Linux; copy the generated registration script, **create a PAT with the scope the page names**, and run the script on that VM as `azagent` (it downloads and configures an agent that serves this environment). Confirm the VM shows Online in the environment.
4. **Checks.** On `staging`: Approvals and checks, Add check, **Branch control**, allowed branches `refs/heads/main`. On `production`: **Approvals**, add yourself (or a group `prod-approvers`), a timeout of 1 hour, instructions "Check staging first". Dev has no checks.
5. **Run from `main`.** Queue the pipeline on `main`. Watch Build, Dev (automatic), Staging (check passes), then Production waits for your approval. Approve. After the run, open Environments, `production`, Deployments: the run, the version and the approval are listed. `bash check.sh` (set the three URLs) must PASS.
6. **Run from a feature branch.** Create `feature/try-it`, change a file, push. Build and Dev run; the Staging stage is skipped by its condition. Now prove the *check* independent of the YAML: on the feature branch remove the condition from the Staging stage in `templates/release-pipeline.yml`, push, and run: the Staging stage stops at the Branch control check and fails with a message that the branch is not allowed. Revert.
7. **Roll back.** Make a second change on `main` and deploy it through production (new version). Then open the **previous** run and use "Rerun stage" for Production (or Staging then Production), selecting that run's artifact (it is the run's own `drop`). `deploy.sh` switches the `current` symlink back to that older release and restarts the service. Time it from clicking to `/version` showing the old version: it must be under five minutes. `EXPECT_VERSION=<old version> bash check.sh`.
8. **Template governance (optional but recommended).** On `production`, Add check, **Required template**: repository type Azure Repos (or GitHub), name your repo, ref `refs/heads/main`, path `templates/release-pipeline.yml`. A pipeline that does not extend that template is now refused. Test with a copy of the pipeline that defines its own stages.

## Validation

```bash
DEV_URL=http://192.168.56.21:8082 STAGING_URL=http://192.168.56.22:8082 PROD_URL=http://192.168.56.23:8082 bash check.sh
```

It checks that the three VMs answer `/version`, and that production runs the same version as staging (and the expected version after a rollback). The checks, approvals, feature-branch refusal and rollback time are evidenced by screenshots or run logs that you keep.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Deployment job waits: "waiting for an agent" | The environment VM agent is offline, or the resource's tags do not match | Environments, resource status; restart the agent service |
| `sudo: a password is required` in `deploy.sh` | The sudoers rule is missing or the user name differs | Re-run `prepare_vm.sh <actual agent user>`; `sudo -l -U <user>` |
| `deploy.sh` reverts: `/version` did not report the version | The service failed to start (permissions, missing executable bit, port busy) | `journalctl -u inventory-api -n 50` on the VM |
| Staging stage was skipped on `main` | Condition false: branch name differs from `refs/heads/main` | Print `Build.SourceBranch`; the default branch may be `master` |
| "This pipeline needs permission to access environment" | First use of an environment | Open the run, View, Permit |
| Approval never arrives | The approver is not a member, or approvals go to a group nobody is in | Environment, Approvals and checks, the list of approvers |
| Rerun stage uses a newer artifact | Rerunning from the newer run instead of the old one | Open the older run's page and rerun there |
| Artifact for the older run is gone | Retention removed it | Raise retention or keep releases on the VM (`releases/<version>`) |

## Cleanup

Stop and remove the agents on the VMs (`./config.sh remove` as `azagent`, needs the PAT again), revoke PATs, delete the environments, and destroy the VMs. Delete the pipeline if you do not need it.

## Stretch goals

- Add `preDeploy` and `routeTraffic`/`postRouteTraffic` steps (a health check before and after) and explain which hook you used for which.
- Change the dev deployment to a `rolling` strategy with `maxParallel: 1` if you register two dev VMs.
- Add a **Business hours** check or an **Exclusive lock** on production and describe the effect.
