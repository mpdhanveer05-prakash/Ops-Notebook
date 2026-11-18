# C11-L15 Azure DevOps and Azure Pipelines fundamentals: reference solution and marking notes

The reference files are `labs/LAB15_Azure_Pipelines_With_A_Local_Agent/files/azure-pipelines.yml`, `Dockerfile`, `start.sh` and `compose.yaml`. The YAML parses and `start.sh` passes `bash -n`; nothing was run against Azure DevOps because that requires the learner's account and token.

## Expected evidence

| Requirement | Evidence |
|---|---|
| 1. Two stages, parameter, group, inline variable, demand | The pipeline file; the run graph shows Build then Report; the Report job has `Agent.OS -equals Linux` |
| 2. Log lines | `agent name: brewbase-agent-1` (or the learner's name), the group value, the chosen greeting |
| 3. Queued job | Run summary text for `NeverRuns` saying no agent satisfies the demands; the agent's capability list |
| 4. Variable forms and secret | `$(Build.BuildNumber)` printed next to `$BUILD_BUILDNUMBER`; a secret mapped with `env:` and its length printed, value masked |
| 5. AZURE.md | Numbers with source and date |
| 6. Cleanup | PAT revoked (screenshot of the token list) and the agent absent from the pool |

## Model AZURE.md (about 180 words)

Facts read from Microsoft's parallel-jobs article on <date>: the self-hosted free tier is one parallel job (plus one per active Visual Studio Enterprise subscriber), with no time limit; the Microsoft-hosted free tier is one job of up to 60 minutes and 1,800 minutes per month, and needs an Azure subscription linked for billing; paid hosted jobs get 360 minutes per job. Concurrency is counted in parallel jobs, so a second simultaneous job needs a second purchased self-hosted parallel job (registering another agent alone does not help). Risks: (1) the agent runs repository code, so a malicious pull request can run on my machine; mitigation: run the agent in a container as an unprivileged user, use `--once`, keep it off networks it does not need, and protect branches that can change the YAML. (2) The PAT used for registration can manage pools; mitigation: scope it to Agent Pools Read and manage, 7-day expiry, revoke after use, or use a service principal.

## Marking notes

- Each number in AZURE.md must carry a source and a date; unsourced numbers or the old "request the free grant by form" process earn no credit.
- The learner must show a queued-by-demand message, not merely a queued run.
- A token in any file, log or screenshot is a significant deduction.
- Accept any correct quoting of YAML scalars; check that the group is referenced with the list form of `variables`.
