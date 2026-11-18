---
id: C11-L15
course: C11
module: C11-M5
title: Azure DevOps and Azure Pipelines fundamentals
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C11-L10]
environment: saas-free
cost: "Free: Azure DevOps Services free organisation (Basic access for up to five users) with one self-hosted parallel job; no Azure subscription required."
tools: ["Azure DevOps Services (web)", "Ubuntu Server 24.04 LTS with Docker Engine and Compose v2", "Azure Pipelines agent (4.x) in a container", "A personal access token"]
diagrams: []
labs: [C11-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Azure DevOps and Azure Pipelines fundamentals

## 1. Lesson introduction

Many Brewbase customers are banks, retailers and IT-services firms whose engineering teams live in Azure DevOps: work items in Boards, code in Repos, builds and releases in Pipelines, packages in Artifacts. A new engineer on such a team is handed a project, a YAML file called `azure-pipelines.yml` and a message: "the pipeline is queued and nobody knows why". They need a map of the product, the vocabulary of the YAML, and an understanding of *who actually runs the job and how many jobs can run at once*, because in Azure Pipelines the answer to "why is my build waiting?" is very often "no agent is free, or no agent qualifies".

This lesson gives you that map. You create an organisation and a project, write YAML pipelines with triggers, stages, jobs, steps, tasks and scripts, register a self-hosted agent in a container, and learn what the free parallel-job rules are today. You then use predefined variables, user variables, variable groups and runtime parameters, each at the correct scope.

**The problem this lesson solves:** getting a first correct, understandable Azure Pipelines run on infrastructure you control, and knowing the rules (agents, parallelism, permissions, variables) that decide whether it runs.

## 2. Prerequisites

- C11-L10: translating pipelines between tools (you can map GitHub Actions or Jenkins concepts to Azure's). C11-L01: stages, jobs, triggers, artifacts as generic ideas.
- C12-L13: Docker Compose (the agent runs in a container).
- YAML (C06): indentation, lists, mappings, why a `: ` inside an unquoted value breaks a file.
- A browser identity for Azure DevOps (Microsoft account or GitHub sign-in). No Azure subscription.

**Self-check:**

1. What is the difference between a stage and a job in the generic pipeline model? (A stage is a phase made of jobs, usually with a gate; a job is a unit of work that runs on one machine.)
2. Why must a YAML value such as `echo "done: yes"` be quoted when written as `- script: ...`? (An unquoted `: ` inside a plain scalar makes the parser read a nested mapping.)
3. Why should an agent's token never be baked into an image? (Anyone who can pull the image can register agents or read the pipeline's secrets.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Set up an Azure DevOps organisation and project and connect a pipeline to a GitHub or Azure Repos repository.
2. Write YAML pipelines with triggers, stages, jobs, steps, tasks and scripts.
3. Install and register a self-hosted agent and explain hosted parallel-job grants and limits.
4. Use predefined variables, variables and variable groups at the correct scope.

## 4. Conceptual explanation

### 4.1 The product map

**Azure DevOps Services** is Microsoft's hosted suite (there is also a self-installed product, Azure DevOps Server). The pieces:

| Service | What it is | Where this course uses it |
|---|---|---|
| **Organisation** | The top-level account; has users, billing, agent pools, security policies. URL `https://dev.azure.com/<org>` | C11-LAB15 |
| **Project** | A container inside an organisation for repos, pipelines, boards, artifacts. Private by default | `brewbase` |
| **Repos** | Git hosting (Azure Repos); pipelines can also use GitHub, Bitbucket Cloud and others | Optional |
| **Pipelines** | YAML pipelines, environments, library (variable groups, secure files), service connections, agent pools | The whole module |
| **Artifacts** | Package feeds (NuGet, npm, Maven, Python, Universal) with a free storage allowance | C11-L16 |
| **Boards** | Work tracking | Not covered |

Two organisational rules to know. **Organisation-level settings** (agent pools, parallel jobs, billing, user access) are not inside any project. And **public projects have been retired**: new public projects cannot be created and existing ones convert to private in 2027; open-source teams are pointed to GitHub.

**Access levels.** A person is *Basic* (full features, the first few users are free; check the current pricing page for the free count), *Stakeholder* (limited, free) or *Visual Studio subscriber*. There is no per-user charge for Azure Pipelines itself; you pay for parallel jobs.

**Classic pipelines.** Older material shows *classic build* and *classic release* pipelines edited in a graphical designer. They are legacy: they cannot be reviewed as code, are hard to reproduce and are not where Microsoft is investing; new work uses YAML pipelines and environments (C11-L17). You will still meet them in old projects; read them, and plan to migrate. Check the current retirement and "disable classic pipelines" options in the organisation settings before you assume anything about a specific tenant.

### 4.2 YAML pipeline structure

```yaml
trigger:
  branches:
    include: [main]

pr:
  branches:
    include: [main]

pool:
  name: BrewbaseLocal

stages:
  - stage: Build
    jobs:
      - job: Compile
        steps:
          - script: echo "hello"
            displayName: Say hello
```

The hierarchy is **pipeline, stages, jobs, steps**:

- **trigger** (CI trigger): which branch or tag pushes start a run; `trigger: none` disables it. **pr** (PR trigger): which pull requests start validation runs. For Azure Repos Git, PR validation is configured with a **branch policy** (build validation) rather than `pr:`, and for GitHub the `pr:` section applies through the GitHub app. Also: `schedules` for cron runs and `resources` for other pipelines, repositories and containers.
- **stage**: a logical phase (Build, Test, Deploy). Stages run in order unless you set `dependsOn`; each can have a `condition`. Approvals and checks attach to stages that deploy to an environment (C11-L17).
- **job**: a set of steps that runs on **one agent**. Jobs in a stage run in parallel by default (limited by parallel jobs), unless you declare `dependsOn`. Types: ordinary jobs, **deployment jobs** (C11-L17), and *server jobs* (no agent).
- **step**: the smallest unit. A step is either a **script** step (`script`, `bash`, `pwsh`, `powershell`) or a **task** (`task: UseDotNet@2`) or a **checkout** step. The shorthand `steps:` directly under the pipeline means one job and one stage.

**Tasks versus scripts.** A **task** is a packaged, versioned unit (`DotNetCoreCLI@2`, `PublishTestResults@2`, `Cache@2`); tasks take typed inputs, integrate with the UI (test result tabs, logs) and are the way to use features such as service connections. A **script** is shell you write: more transparent and portable, less integrated. Good practice: scripts for logic you want to run identically on a laptop, tasks where integration matters. Each task has a **major version** in its name (`@2`); pin to the major, read the task's changelog when upgrading.

By default a job **checks out** the pipeline's repository to `$(Build.SourcesDirectory)` at the commit that triggered the run; the `checkout` step controls depth, submodules and clean behaviour.

### 4.3 Agents, pools and parallel jobs

A **job** needs an **agent**: a machine running the Azure Pipelines agent software, which polls Azure DevOps for jobs (outbound HTTPS only, like a Jenkins inbound agent). Agents belong to **agent pools**.

- **Microsoft-hosted agents** (`vmImage: ubuntu-24.04`, `ubuntu-latest`, and others): a fresh virtual machine per job, with common tools preinstalled. Convenient and clean, but metered.
- **Self-hosted agents**: machines or containers you run, in a pool you create. You control the tools, network access (reach your internal servers and VMs) and cost; you are responsible for patching, cleanliness and security.

**Parallel jobs** are the limit on concurrency. "Parallel job" counts the jobs running at the same time in the *organisation*; extra jobs wait in a queue. Rules checked against Microsoft's article on 2026-11-17:

| | Microsoft-hosted | Self-hosted |
|---|---|---|
| Free tier for private projects | 1 parallel job, up to 60 minutes per job, 1,800 minutes (30 hours) per month | 1 parallel job (plus one per active Visual Studio Enterprise subscriber in the organisation), **no time limit** |
| How you get it | You must **link an Azure subscription for billing**; once billing is set up the free grant applies automatically | Automatic |
| Paid tier | 360 minutes per job, no monthly limit | Pay per parallel job; any number of agents can be registered, the charge is for concurrency |

Three corollaries. Registering more agents does **not** increase concurrency; paid parallel jobs do. A run waiting for an approval does not consume a parallel job. And the older "email Microsoft to request the free grant" process for hosted parallelism has been replaced by the billing link: if you see `No hosted parallelism has been purchased or granted`, you are targeting a hosted pool in an organisation with no hosted grant; either link billing (an Azure subscription), or use a self-hosted pool as this course does.

**Pools, capabilities and demands.** Each agent advertises **capabilities**: system ones (operating system, installed tools it detects, environment variables) and user ones you add. A job states **demands**: `demands: [Agent.OS -equals Linux, docker]`. The scheduler gives the job only to an agent whose capabilities satisfy every demand. If no agent in the pool qualifies, the job waits and the run summary says no agent satisfies the demands: a configuration issue, not a capacity one. Capabilities are read when the agent starts, so install a tool, then **restart the agent** for it to appear.

**Registering a self-hosted agent.** You need a user who may administer the pool and an **authentication method**: a **personal access token (PAT)** with the *Agent Pools (Read & manage)* scope, a **device code flow** (interactive sign-in), or a **service principal** (recommended for permanent, unattended agents because it does not expire like a PAT). The agent (version 4.x, built on .NET 8) is downloaded from the organisation and configured with `config.sh --unattended --url ... --auth pat --token ... --pool ... --agent ... --replace`; then `run.sh` runs it interactively, `svc.sh` installs a systemd service, and `run.sh --once` accepts one job and exits (the pattern for disposable container agents). The PAT is only used to register; protect it like a password and give it a short expiry.

In the lab the agent is a **container**: the Dockerfile installs a few packages, `start.sh` downloads the agent package, registers it, runs it, and removes the registration on shutdown. A container agent is as trusted as any machine that runs pipeline code: it holds the job's secrets while a job runs.

### 4.4 Variables: kinds, syntax and scope

Azure Pipelines has several variable mechanisms; mixing them up is a main source of confusion.

| Kind | Defined | Example | Notes |
|---|---|---|---|
| **Predefined** | By the system | `Build.BuildNumber`, `Build.SourceBranchName`, `Agent.Name`, `System.TeamProject` | Read-only; available as `$(Agent.Name)` or the environment variable `AGENT_NAME` in scripts |
| **Pipeline variables** | In YAML `variables:` (or in the pipeline UI) | `buildConfiguration: Release` | Scope: the pipeline, a stage or a job, depending on where declared |
| **Variable groups** | In Pipelines, Library | `- group: brewbase-lab` | Shared across pipelines; can be secret; permissions control which pipelines use them; can link to Azure Key Vault |
| **Runtime parameters** | `parameters:` at the top | `greeting` (string, boolean, number, object) | Chosen when queuing the run; typed; usable in template expressions |
| **Secret variables** | UI, a group, or Key Vault | `LAB_TOKEN` | Masked in logs; **not** available to scripts unless mapped explicitly (`env:`), and not passed to forked-PR builds by default |

Three syntaxes read a variable at different times:

- **Macro syntax** `$(name)`: replaced just before a task runs. The common one in scripts and task inputs. If the variable does not exist, the text `$(name)` stays as it is.
- **Template expression** `${{ variables.name }}` or `${{ parameters.greeting }}`: evaluated at **compile time**, when the YAML is expanded, before any job runs. It can change the *shape* of the pipeline (`${{ if ... }}`), but cannot see values that exist only at run time.
- **Runtime expression** `$[ variables.name ]`: evaluated at run time, for conditions and for variables that depend on job output.

Environment variable names in scripts: dots become underscores and the name is upper-cased (`Build.BuildNumber` is `$BUILD_BUILDNUMBER`).

A runtime **parameter** with `type: boolean` and a template `if` can add or remove jobs, which is how the lab creates a job that cannot be scheduled: `${{ if eq(parameters.runDemandTest, true) }}:`.

### 4.5 Service connections and permissions

A **service connection** stores how a pipeline authenticates to something outside Azure DevOps: GitHub, a container registry, an Azure subscription (preferably with workload identity federation, C11-L17 and C18), an SSH host. When you create a pipeline from a **GitHub** repository the wizard creates a GitHub connection and installs the Azure Pipelines GitHub app on selected repositories; give it only the repositories it needs.

Azure DevOps authorises resources per pipeline: a pipeline must be **permitted** to use a service connection, a variable group, a secure file, an environment or an agent pool. The first run that touches an unpermitted resource stops with "This pipeline needs permission to access a resource"; an authorised person must approve. This is a security control (a malicious branch cannot silently use production credentials), not a bug. Resources can instead be opened to all pipelines for convenience, which is acceptable for a lab pool and rarely for a connection to production.

## 5. Architecture and working principles

### 5.1 From a push to a running job

1. A commit lands on `main`. Azure DevOps (or the GitHub app) evaluates the pipeline's `trigger` and queues a **run**.
2. The YAML is **expanded**: template expressions (`${{ }}`) and parameters are resolved, templates are inlined (C11-L17), and the result is a plan of stages and jobs. Syntax or reference errors fail the run here, before any agent is involved.
3. Each stage's jobs are queued to the named **pool**. The scheduler checks the organisation's available **parallel jobs**, then finds an **online agent in the pool whose capabilities satisfy the demands**.
4. The agent receives the job over its long-poll connection, checks out the repository, and runs each step. Output streams back to the portal.
5. Results (logs, test results, artifacts) are stored by Azure DevOps; the stage result decides whether dependent stages run.

```text
          outbound HTTPS only
 Agent  ------------------------>  Azure DevOps Services (queue, logs, results)
 (your container)  <------------   "here is a job for you"
```

Because the agent initiates every connection, it needs no inbound firewall opening, and it works from a laptop or a private network, the same property as Jenkins WebSocket agents.

### 5.2 Mapping from tools you know

| Concept | Azure Pipelines | GitHub Actions | Jenkins |
|---|---|---|---|
| Pipeline file | `azure-pipelines.yml` | `.github/workflows/*.yml` | `Jenkinsfile` |
| Phase | stage | (jobs with `needs`) | stage |
| Unit of work on one machine | job | job | stage on an agent |
| Step | step: script or task | step: `run` or `uses` | step |
| Reusable unit | task, template | action, reusable workflow | shared library |
| Runner | agent in a pool | runner | agent with a label |
| Capability matching | demands | `runs-on` labels | labels |
| Shared variables | variable group | organisation/repo variables | folder-level properties and credentials |

### 5.3 Where each setting lives

- **In the YAML (reviewed):** triggers, stages, jobs, pool name, demands, steps, parameters, inline variables.
- **In the project (Library):** variable groups, secure files.
- **In the organisation settings:** pools, parallel jobs, users, billing.
- **In per-resource security:** which pipelines can use which pool, group, connection or environment.

## 6. Real-world engineering examples

**"Queued" for forty minutes.** A team's pipeline sat queued after the project was moved to a new organisation. Cause: it still targeted a Microsoft-hosted pool, and the new organisation had no hosted grant (no billing link). Fix: move the project's builds to a self-hosted pool for private networks, and keep hosted agents for the jobs that need clean images, after linking billing.

**One agent, many pipelines.** A single self-hosted agent served five teams. The free self-hosted parallel job allows one job at a time, so a long deployment blocked everyone else's builds. They bought parallel jobs for the busiest hours instead of registering more agents (which would not have helped), and moved long jobs to a dedicated pool.

**A demand typo.** A job demanded `Docker` (capital D) while the agent advertised `docker`. The job waited indefinitely. Demand matching on capability names is a text comparison: the fix was copying the name from the agent's capabilities page.

**Secrets in a variable group.** A team stored a deploy token as a normal variable in a group and printed all variables for debugging. The token appeared in the log. They moved it to a secret variable linked to Key Vault, restricted the group to the release pipeline, and banned `printenv`.

## 7. Technical demonstration

The demonstrations use the lab files in `labs/LAB15_Azure_Pipelines_With_A_Local_Agent/files/`. The YAML was parsed locally and the shell script syntax-checked (`bash -n`); **nothing was run against Azure DevOps or Docker** because that needs an account and a token that the author must not hold. Output blocks show the expected shape.

### 7.1 The pipeline

```yaml
trigger:
  branches:
    include: [main]

parameters:
  - name: greeting
    displayName: Greeting to print
    type: string
    default: hello from Brewbase
  - name: runDemandTest
    displayName: Add a job whose demand no agent can meet
    type: boolean
    default: false

variables:
  - group: brewbase-lab
  - name: buildConfiguration
    value: Release

stages:
  - stage: Build
    jobs:
      - job: Hello
        pool:
          name: BrewbaseLocal
        steps:
          - script: |
              echo "${{ parameters.greeting }}"
              echo "agent name:    $(Agent.Name)"
              echo "configuration: $(buildConfiguration)"
            displayName: Print predefined variables
          - script: echo "variable group value is $(LAB_MESSAGE)"
            displayName: Use the variable group

  - stage: Report
    dependsOn: Build
    condition: succeeded()
    jobs:
      - job: Linux
        pool:
          name: BrewbaseLocal
          demands:
            - Agent.OS -equals Linux
        steps:
          - script: echo "second stage ran on $(Agent.Name)"
      - ${{ if eq(parameters.runDemandTest, true) }}:
        - job: NeverRuns
          pool:
            name: BrewbaseLocal
            demands:
              - Brewbase.NotInstalled
          steps:
            - script: echo "this job waits because no agent has Brewbase.NotInstalled"
```

Walk through it: `${{ parameters.greeting }}` is substituted **when the YAML is expanded**, so the log shows the final text in the script; `$(Agent.Name)` and `$(LAB_MESSAGE)` are macros replaced at run time; the `variables` list mixes a *group* with an inline variable (when you use a group you must use the list form of `variables`); `dependsOn` plus `condition` make stage order explicit; the `${{ if }}` block adds the unsatisfiable job only when the box is ticked.

One trap this lesson file avoided: a plain YAML scalar containing a colon followed by a space, for example `- script: echo "value: $(X)"`, is read as a nested mapping and the file fails to parse. The authoring check caught exactly that mistake in an earlier draft. Quote the whole value, or avoid `: `.

### 7.2 The agent container

```bash
export AZP_URL="https://dev.azure.com/<org>"
export AZP_TOKEN="<PAT: Agent Pools Read and manage>"      # typed in your shell, never committed
docker compose up -d --build
docker compose logs -f azp-agent
```

```text
1. Finding the agent package for this organisation
2. Downloading and extracting
3. Configuring
>> Connect: ... Succeeded
>> Register Agent: ... Succeeded
4. Running
... Listening for Jobs
```

(The `>>` lines are from the agent's `config.sh`; wording may differ between agent versions.) In the portal, Organization settings, Agent pools, BrewbaseLocal, Agents shows `brewbase-agent-1` Online. The start script removes the registration on a normal stop; if the container is killed, delete the stale agent in the portal, or the next start uses `--replace`.

Key lines of `start.sh`, with the reason for each:

```bash
(umask 177 && printf '%s' "$AZP_TOKEN" > "$TOKEN_FILE"); unset AZP_TOKEN   # token in a 0600 file, not in the environment
export VSO_AGENT_IGNORE="AZP_TOKEN,AZP_TOKEN_FILE"                         # not advertised as agent capabilities
curl ... "${AZP_URL}/_apis/distributedtask/packages/agent?platform=${TARGETARCH}&top=1"   # ask the organisation for its agent package
./config.sh --unattended --url ... --auth PAT --pool ... --replace         # register; replace a stale agent of the same name
./run.sh "$@" & wait $!                                                    # run; trap signals so the registration is removed
```

### 7.3 Reading a run

The run page lists stages and jobs. Open `Hello`:

```text
hello from Brewbase
agent name:    brewbase-agent-1
configuration: Release
variable group value is variable groups work
```

Run again with the boolean ticked. The job `NeverRuns` stays in the queued state; its details say that no agent in the pool satisfies the demands. Open the agent's **Capabilities** tab to see what it does advertise (`Agent.OS`, `git`, and so on) and why `Brewbase.NotInstalled` is absent. Adding a user capability to the agent in the portal, or installing the tool and restarting the agent, would make it qualify.

### 7.4 Checking parallelism

Organization settings, Pipelines, **Parallel jobs** shows the numbers for the organisation. You should see one self-hosted job; the Microsoft-hosted line shows zero until billing is linked. While your job runs, start a second run in another browser tab: it queues until the first finishes, which is the one-parallel-job rule made visible.

### 7.5 Common errors

- `##[error]No hosted parallelism has been purchased or granted`: the job targets a Microsoft-hosted pool; use a self-hosted pool or link billing.
- `##[error]Unexpected value 'x'` or `A mapping was not expected`: YAML structure; the run fails at compile time with the line.
- `Unable to resolve ... variable group 'brewbase-lab'` or a permission prompt: the group does not exist, is spelled differently, or the pipeline is not authorised.
- `Could not find a pool with name BrewbaseLocal`: wrong name, or the project may not use the pool.
- `$(LAB_MESSAGE)` printed literally: the variable is undefined in this scope (typo or group not linked).
- Agent log: `VS30063: You are not authorized to access https://dev.azure.com`: the PAT is wrong, expired or lacks the Agent Pools scope.
- Container exits at once on Windows hosts with `no such file or directory`: CRLF line endings in `start.sh`.

## 8. Hands-on lab

**C11-LAB15: Azure Pipelines with a local agent** (tier: saas-free, free, about 90 minutes). Full instructions: `labs/LAB15_Azure_Pipelines_With_A_Local_Agent/README.md`.

Summary: create an organisation and a private project, connect the Brewbase repository (Azure Repos or GitHub), create a pool `BrewbaseLocal`, start the agent container with a short-lived PAT, create a variable group `brewbase-lab`, add the two-stage pipeline, run it, change the runtime parameter, and tick the box that adds a job with an unsatisfiable demand to see a clear "queued" message. Evidence is collected by you; there is no automatic check because the lab needs your account and token.

**Honest status.** `lab.yaml`: `automation: manual`, with the free-plan limits and the reason (account and PAT). Verified locally: the YAML parses, `start.sh` passes `bash -n`, and the Compose file parses. **Not** verified: any interaction with Azure DevOps, the agent download, and the container build.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| Run stays queued | No hosted grant, offline agent, pool permission, or a demand not met | Run summary message; pool, Agents; the demands in the YAML |
| `No hosted parallelism has been purchased or granted` | Microsoft-hosted pool without billing | Self-hosted pool, or link an Azure subscription |
| More agents registered, still one job at a time | Concurrency is parallel jobs, not agents | Organization settings, Parallel jobs |
| Pipeline fails on first use of a group | Not permitted | Open the run and permit the resource |
| A variable is empty | Wrong syntax or scope | Use `$(name)` in scripts; `${{ }}` only for compile-time values; check where it is declared |
| Secret variable is empty in a script | Secrets are not mapped automatically | `env: { TOKEN: $(secretName) }` on the step |
| YAML will not parse | Tabs, indentation, or `: ` in a plain scalar | Quote the value; use the editor's validate option |
| Agent registration conflict | An agent with the same name is already registered | `--replace`, or remove the stale agent in the portal |
| New tool not found by the job | Capabilities are read at agent start | Install, then restart the agent |
| PAT leaked into a repository | Token written to a file or pipeline log | Revoke it at once in User settings; prefer a service principal or device code flow |

## 10. Best practices

- Use YAML pipelines, reviewed through pull requests; treat classic editors as legacy.
- Keep scripts runnable locally; use tasks where integration (test results, caching, service connections) matters; pin task majors.
- Use self-hosted agents where you need private network access or control; remember concurrency is paid by parallel jobs, and plan for it.
- Run agents as an unprivileged user, in containers or VMs that you can rebuild; use `--once` and an orchestrator for disposable agents.
- Give agent tokens the narrowest scope and the shortest expiry; prefer a service principal for permanent agents.
- Put shared values in variable groups with narrow pipeline permissions; keep secrets in secret variables or Key Vault, and map them explicitly.
- Choose the variable syntax by when you need the value: template (compile time), macro (before the task), runtime expression (conditions).
- Authorise resources per pipeline; do not mark connections "open to all pipelines" for anything sensitive.
- Set `timeoutInMinutes` on jobs, and `condition` and `dependsOn` explicitly.
- Document the pool and its capabilities so that demands match what the agent really offers.

## 11. Knowledge check

Answers are in `exercises/L15_answers.md`.

1. **(Multiple choice)** Which statement about Azure Pipelines parallel jobs is correct?
   a) Registering more self-hosted agents increases the number of jobs that can run at once  b) Concurrency is limited by the parallel jobs available to the organisation, not by the number of agents  c) Parallel jobs are limited per project  d) Waiting for approval consumes a parallel job

2. **(Multiple choice)** Which value form is evaluated at compile time?
   a) `$(Agent.Name)`  b) `${{ parameters.greeting }}`  c) `$[ variables.x ]`  d) `$AGENT_NAME`

3. **(Conceptual)** Explain the difference between a task and a script step and give one reason to prefer each.

4. **(Scenario)** A pipeline targeting `vmImage: ubuntu-latest` in a new organisation fails with "No hosted parallelism has been purchased or granted". Give two ways forward and the trade-off of each.

5. **(Scenario)** A job demands `docker` but stays queued. The agent container has Docker installed. List three reasons and how you would check each.

6. **(Practical)** Write the `variables` section that uses the group `brewbase-lab` and defines `buildConfiguration: Release`, and say why the list form is needed.

7. **(Conceptual)** Describe what happens between a push and the first step of a job running on a self-hosted agent.

8. **(Scenario)** A secret variable `DEPLOY_TOKEN` is empty in a bash script. Explain why and fix the step.

9. **(Practical)** Write the command that registers an agent unattended with a PAT, and name the PAT scope.

10. **(Conceptual)** Why does the agent open only outbound connections, and what does that mean for firewall rules and for Jenkins-style comparison?

11. **(Scenario)** The YAML line `- script: echo "status: ok"` makes the file fail to parse. Explain and correct it.

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants a first Azure Pipelines project that runs on their own agent, with documented rules for parallelism and variables.

**Requirements.** Complete **C11-LAB15** and in addition:

1. The pipeline has two stages (`Build` and `Report`), a runtime parameter, a variable group, an inline variable and a pool demand; it runs on your self-hosted agent only.
2. The run log shows the agent name, the group value, and the parameter you chose.
3. A second run demonstrates a job queued because of an unmet demand, with the message captured.
4. Add a step that prints `$(Build.BuildNumber)` and the shell environment name of the same variable, and a secret variable that you map to an environment variable and prove is masked (print its length only).
5. Write `AZURE.md` (under 300 words): the free-plan facts you verified on the day (copy the numbers and the date from the Microsoft article), what you would do to run a second job at the same time, and two security risks of the self-hosted agent with mitigations.
6. Revoke the PAT and show the agent registration removed.

Acceptance: the evidence listed in the lab README is present, `AZURE.md` states sources and dates for each number, and no token appears in any file. Hints: `exercises/L15_hints.md`. Reference solution: `exercises/L15_solution.md`.

## 13. Lesson summary

- Azure DevOps Services: organisation, projects, Repos, Pipelines, Artifacts, Boards. Public projects are retired; classic pipelines are legacy, YAML is the standard.
- YAML structure: `trigger`, `pr` (branch policy for Azure Repos), `stages`, `jobs`, `steps`; steps are scripts, tasks (versioned, `@2`) or checkout.
- A job runs on one agent from a pool. Microsoft-hosted agents are metered and now need an Azure subscription linked for the free grant; self-hosted agents get one free parallel job with no time limit.
- Concurrency equals parallel jobs, not agents. Waiting for an approval consumes none.
- Agents advertise capabilities; jobs state demands; no match means the job waits.
- Register agents with a PAT (Agent Pools: Read & manage), device code flow or a service principal; the agent connects outbound only; `--once` for disposable agents.
- Variables: predefined, pipeline, group, runtime parameters, secrets; macro `$()`, template `${{ }}`, runtime `$[ ]`.
- Resources (groups, pools, connections) must be permitted per pipeline.

**Next:** C11-L16 builds, tests and packages the .NET `inventory-api` on this setup.

## 14. Further learning

All optional.

- **Azure Pipelines documentation** (Microsoft): YAML schema, agents and pools, variables, parallel jobs. https://learn.microsoft.com/en-us/azure/devops/pipelines/
- **Azure DevOps documentation** (Microsoft): organisations, projects, security and billing. https://learn.microsoft.com/en-us/azure/devops/
- **Martin Fowler: Continuous Integration** (Martin Fowler, Thoughtworks): the practices behind every pipeline. https://martinfowler.com/articles/continuousIntegration.html
