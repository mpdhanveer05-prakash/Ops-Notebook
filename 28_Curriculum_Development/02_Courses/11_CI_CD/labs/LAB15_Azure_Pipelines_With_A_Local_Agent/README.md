# C11-LAB15: Azure Pipelines with a local agent

**Tier:** saas-free. **Cost:** free (Azure DevOps Services organisation with Basic access for up to five users; one self-hosted parallel job; no Azure subscription). **Time:** 90 minutes. **Automation:** manual (see `lab.yaml`).

## Objective

Create an organisation and project, connect the Brewbase repository, register a self-hosted agent running in a local container, and run a two-stage hello pipeline that uses a variable group and a runtime parameter. Success: the run shows the self-hosted agent's name, the variable group value is used, and a demand that the agent cannot meet keeps a job queued with a clear message.

## Environment

- A Linux machine (Ubuntu 24.04) with Docker Engine and Compose v2; internet access to `dev.azure.com` and `download.agent.dev.azure.com`.
- A browser and an identity for Azure DevOps (Microsoft account or GitHub sign-in).
- Prerequisite lesson C11-L15. Free limits verified on 2026-11-17 in Microsoft's parallel-jobs article: self-hosted free tier = **1 parallel job, no time limit**, granted automatically; Microsoft-hosted free tier = 1 job, 60 minutes per job and 1,800 minutes per month, and it **requires linking an Azure subscription** (billing) first. This lab avoids the hosted agents. Re-check the page before you start: limits change.

## Steps

1. **Organisation and project.** Sign in at https://dev.azure.com, create an organisation (free) and a project `brewbase` (private). Note the organisation URL `https://dev.azure.com/<org>`.
2. **Repository.** Use Azure Repos (Repos, then import or push the Brewbase repository) or connect a GitHub repository when you create the pipeline (this creates a GitHub service connection and installs the Azure Pipelines GitHub app: accept only the repositories you need).
3. **Agent pool.** Organization settings, Agent pools, Add pool: self-hosted, name `BrewbaseLocal`. Check that your project can use it (pool Security and "Pipeline permissions").
4. **Create a PAT for the agent.** User settings, Personal access tokens, New token: expiry 7 days, scope **Agent Pools: Read & manage** only. Copy it once; do not save it in any file in the repository. (Alternative auth types, such as device code flow or a service principal, exist; see the lesson.)
5. **Start the agent container.**
   ```bash
   cd labs/LAB15_Azure_Pipelines_With_A_Local_Agent/files
   export AZP_URL="https://dev.azure.com/<org>"
   export AZP_TOKEN="<the PAT>"        # typed in your shell only
   docker compose up -d --build
   docker compose logs -f azp-agent    # expect: "Listening for Jobs"
   ```
   In Organization settings, Agent pools, BrewbaseLocal, Agents: the agent `brewbase-agent-1` is Online. Open its **Capabilities** tab and read `Agent.OS`, `git`, `docker` (not present unless installed).
6. **Variable group.** Pipelines, Library, + Variable group: `brewbase-lab` with variable `LAB_MESSAGE` = `variable groups work` (not secret). Authorise the pipeline to use it when asked.
7. **Create the pipeline.** Pipelines, New pipeline, choose the repository, "Existing Azure Pipelines YAML file", and add `files/azure-pipelines.yml` (commit it first). Run it. Read each job's log: the agent name, the predefined variables, the variable group value.
8. **Runtime parameter.** Run again, change *Greeting to print*, and see it in the log. Then run with **Add a job whose demand no agent can meet** ticked: the job `NeverRuns` stays queued; read the message in the run summary ("No agent found in pool ... which satisfies the specified demands"). Cancel the run.
9. **Triggers.** Edit a file on `main`, commit, and see the trigger start a run. Add `pr:` handling for your repository type and open a pull request.
10. **Stop and clean.** `docker compose down` (the start script removes the agent registration on stop); revoke the PAT in User settings; delete the variable group and the pool if you do not need them.

## Evidence to keep (acceptance)

- Screenshot or text of the run showing `Agent.Name = brewbase-agent-1`.
- The log line from the variable group step.
- The summary text of the queued job and the capability you did not have.
- The agent's capabilities list (without any tokens).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Container exits: could not find an agent package | Wrong `AZP_URL` or the token lacks the scope | Use `https://dev.azure.com/<org>` and a PAT with Agent Pools Read & manage |
| `No hosted parallelism has been purchased or granted` | The pipeline targets a Microsoft-hosted pool | Use `pool: name: BrewbaseLocal`, or link billing and request the free grant (not needed here) |
| Job queued: "waiting for an agent" | Pool permissions, offline agent, or a demand | Pool, Security; agent status; the demands in the YAML |
| `This pipeline needs permission to access a resource` | Variable group or pool not authorised for the pipeline | Open the run, click View, then Permit |
| `/azp/start.sh: no such file or directory` on start | Windows line endings in `start.sh` | Convert to LF (the `.gitattributes` in this folder does it) |
| PAT stops working after a week | It expired | Create a new one; consider a service principal for permanent agents |

## Cleanup

`docker compose down`, revoke the PAT, delete the pool and the variable group, and delete the organisation if it was only for the course (Organization settings, Overview, Delete).

## Stretch goals

- Add `--once` to the agent (`command: ["--once"]`) so each job gets a fresh container, and describe the orchestration you would need to keep it running.
- Add a second pool and send the second stage to it with a demand.
- Look at the agent's `_diag` logs for a failed job.
