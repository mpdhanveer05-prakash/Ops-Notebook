---
id: C13-L07
course: C13
module: C13-M3
title: Remote state, locking and team workflows
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C13-L06]
environment: local-containers
cost: "Free. Docker Engine and public images; the optional object-storage stretch is described only."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7 or OpenTofu 1.12.12", "postgres:17-alpine as the pg backend", "provider kreuzwerker/docker ~> 4.0", "jq"]
diagrams: [C13-D05]
labs: [C13-LAB07]
deprecations: [DEP-10]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Remote state, locking and team workflows

## 1. Lesson introduction

On Monday, Asha applies a change to Brewbase's network from her laptop. Ravi, working from his own laptop, applies a different change at the same moment. Each laptop has its own copy of `terraform.tfstate`. Asha's run creates a subnet that Ravi's state does not know about; Ravi's run overwrites the state file that Asha's run just wrote. Now the real network has a subnet that no state records, and the next plan tries to create it again.

Local state works for one person on one machine. A team needs **one shared state**, kept where everyone (and the pipeline) can reach it, with a **lock** that lets only one run change it at a time. This lesson teaches the **backend**, the part of the tool that stores state; how to move local state into a remote one; how locking behaves when two engineers collide and what to do when a lock is left behind; how one configuration can read another's published values; and how to compare the common backends for a team, including HCP Terraform's free tier.

**The problem this lesson solves:** letting several people and a pipeline change the same infrastructure without overwriting each other's state or losing track of what exists.

## 2. Prerequisites

- [C13-L06](L06_Understanding_And_Managing_State.md): what state contains, serial and lineage, secrets in state.
- [C13-L05](L05_Diagnosing_Failed_Plans_And_Applies.md): partial applies.
- [C12-L11](../../12_Docker/lessons/L11_Container_Networking_Port_Publishing_And_Service_Discovery.md): published ports and container networks (for the lab's PostgreSQL).

**Self-check:**

1. What do `serial` and `lineage` protect against? (Overwriting newer or foreign state.)
2. Why must state not be committed to Git? (It contains secrets and is a record that must have one authoritative copy.)
3. What does `state rm` do to the real object? (Nothing; it only forgets it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Configure a remote backend with locking and migrate local state into it.
2. Demonstrate state locking with two concurrent applies and recover safely from a stale lock.
3. Share outputs between configurations with `terraform_remote_state` or data sources and explain the coupling each creates.
4. Compare object-storage backends, the `pg` backend and HCP Terraform for a team.

## 4. Conceptual explanation

### 4.1 Backends

A **backend** decides where state is stored and how operations run. The default is the **local backend**: a file next to your configuration. A **remote backend** stores state on a server, usually with locking and often with versioning. Backends are configured in the `terraform` block:

```hcl
terraform {
  backend "pg" {}
}
```

Only one backend per configuration. The backend block cannot use variables or other expressions in Terraform (OpenTofu allows variables and locals there from version 1.8, taught in [C13-L10](L10_Multiple_Environments_Workspaces_Directories_And_Promotion.md)); settings are therefore usually given by **partial configuration**.

### 4.2 Partial configuration and `-backend-config`

A backend block may be left empty or incomplete and finished at `init` time:

```bash
terraform init -backend-config="conn_str=$CONN" -backend-config="schema_name=network"
```

The options may also be a file (`-backend-config=prod.pg.hcl`) of `key = "value"` lines, and some backends read environment variables (the `pg` backend reads `PG_CONN_STR`). This keeps credentials and environment-specific names out of the committed code. The values are saved inside `.terraform/` (and credentials may end up there), so that directory stays uncommitted.

### 4.3 `init -migrate-state` and `-reconfigure`

When the backend configuration changes, `init` notices and refuses to continue silently. Two flags answer it:

- **`-migrate-state`** copies the existing state from the old backend to the new one, asking for confirmation (`-force-copy` answers yes in automation). Use it when you move local state to a remote backend, or between backends.
- **`-reconfigure`** ignores the previous backend settings and does **not** copy state. Use it when the old settings are irrelevant, for example a connection string changed but points to the same data.

Always run a plan afterwards: it must report no changes. Take a backup of the old state first (`terraform state pull > backup.tfstate`).

### 4.4 State locking

A **lock** prevents two runs from changing one state at once. Before an operation that may write state, the tool asks the backend for the lock. If it cannot get it, it fails with `Error acquiring the state lock` and prints **lock information**: an ID, the operation, who holds it, the machine and when it started. The `-lock-timeout=30s` option makes the tool wait instead of failing at once, and `-lock=false` disables locking (dangerous; for repairs only).

How the lock is implemented depends on the backend, and so does what happens when a process dies:

| Backend | Lock mechanism | After a crash |
|---|---|---|
| `local` | OS file lock on the state file | Released when the process ends |
| `pg` (PostgreSQL) | Advisory lock tied to the database session | Released when the connection closes, so a killed process frees it automatically |
| `s3` | Lock object `<key>.tflock` using conditional writes (`use_lockfile = true`; the older approach used a DynamoDB table, now deprecated) | The lock object stays; needs `force-unlock` |
| `azurerm` | Lease on the blob | Lease expires or needs `force-unlock` |
| `gcs` | Lock object in the bucket | Needs `force-unlock` |
| HCP Terraform | Managed by the service per workspace | Unlock in the service |

### 4.5 `force-unlock`: when it is safe

`terraform force-unlock LOCK_ID` removes a lock. It is safe only when you are **certain the holder is gone**: the process crashed, the CI runner was destroyed. Check the lock information (who, which machine, when), check whether a pipeline job is still running, and ask the holder. Forcing a lock that belongs to a live apply lets two writers in, which is exactly what locking prevents. If the dead run left a half-finished apply, the next plan will show what remains (C13-L05).

### 4.6 Sharing information between configurations

Large infrastructures are split into several configurations (network, data, applications), each with its own state. A downstream configuration needs values from an upstream one: a network ID, a cluster endpoint. There are two main ways.

**`terraform_remote_state`** is a data source that reads another configuration's *root outputs* from its state:

```hcl
data "terraform_remote_state" "network" {
  backend = "pg"
  config = {
    conn_str    = var.pg_conn
    schema_name = "network"
  }
}
# use: data.terraform_remote_state.network.outputs.network_name
```

It is easy, and it has costs: the reader needs **read access to the whole state** of the other configuration (including its secrets), and the two configurations are coupled to the other's backend layout and output names. **Data sources and published outputs** avoid that: the downstream configuration asks the platform itself ("find the network with this name or tag"), or reads values the upstream stack published to a parameter store or registry made for the purpose. They need a naming or tagging convention, but only grant access to what is needed. A good default is data sources against the platform; use remote state when the platform cannot be queried that way and you control who can read the state.

### 4.7 Choosing a backend for a team

| Option | Strengths | Watch out for |
|---|---|---|
| S3 (or compatible) object storage with `use_lockfile` | Common, cheap, versioning, encryption at rest, IAM access control | Needs a bucket (bootstrap problem); locking behaviour depends on version and store support |
| `azurerm` / `gcs` | Native to those clouds | Same bootstrap problem |
| `pg` | Simple, locks cleanly, works on a laptop for labs | You must run, secure and back up the database |
| HCP Terraform | Managed state, locking, remote runs, policy; free tier (500 managed resources at the time of writing) | HashiCorp service; Terraform only (OpenTofu does not use the `cloud` block); a resource cap |
| Self-hosted platforms | Control | Operational burden |

The **bootstrap problem**: the bucket that holds state is itself infrastructure. Create it once, by hand or with a small configuration that uses local state, and protect it (versioning, encryption, least-privilege access, deletion protection).

### 4.8 HCP Terraform and workspaces

**HCP Terraform** (formerly Terraform Cloud) stores state, runs plans and applies remotely, and has its own concept of **workspace**: a unit that holds one configuration's state, variables and run history (different from the CLI workspaces of C13-L10). It is configured with a `cloud {}` block. The legacy Free plan ended in 2026 and a Free tier with a managed-resource cap replaced it; limits change, so check the pricing page. OpenTofu has no equivalent managed service from the project; teams using OpenTofu choose a backend and a CI system, or third-party platforms.

### 4.9 State per component

One huge state is slow to plan (every resource is refreshed), has a large **blast radius** (any mistake can touch everything) and forces everyone to coordinate on one lock. Splitting by component or lifecycle (network, shared data, each application) gives smaller plans, smaller blast radius and independent locks. The price is the sharing problem of section 4.6 and the need for an apply order.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Backend | Where state is stored and how operations run | A provider |
| Remote state | State stored on a server rather than a local file | A backup |
| Partial configuration | Finishing the backend block at `init` with `-backend-config` | Variables |
| Lock | Only one writer at a time | A file permission |
| Stale lock | A lock left by a holder that no longer exists | A busy lock |
| `terraform_remote_state` | Data source reading another state's outputs | A normal data source |
| Blast radius | How much one mistake can affect | Resource count |
| Workspace (CLI vs HCP) | Named state in one backend vs a service unit | Each other |

## 5. Architecture and working principles

```mermaid
%% C13-D05 Remote state and locking with two engineers
sequenceDiagram
    participant A as Asha (laptop)
    participant B as Ravi (laptop)
    participant L as Backend (state plus lock)
    A->>L: acquire lock
    L-->>A: lock granted
    B->>L: acquire lock
    L-->>B: refused: held by Asha (ID, operation, started)
    Note over B: apply stops with "Error acquiring the state lock"
    A->>L: read state
    A->>A: plan and apply changes
    A->>L: write new state (serial + 1)
    A->>L: release lock
    B->>L: acquire lock (retry)
    L-->>B: lock granted
    B->>L: read state (includes Asha's changes)
```

*Figure 5. Two engineers apply at once. The backend serialises them: the second waits or fails, and reads Asha's state once the lock is free.*

1. Asha's run asks the backend for the lock and receives it.
2. Ravi's run asks for the lock and is refused with the lock information.
3. Ravi's apply stops (or waits when `-lock-timeout` is set).
4. Asha reads state, plans and applies, writes the new state with a higher serial and releases the lock.
5. Ravi retries, now reads Asha's state, and his plan accounts for her changes.

**Alt text:** A sequence diagram with Asha, Ravi and a backend. Asha gets the lock; Ravi is refused; Asha reads, applies, writes state and releases; Ravi then gets the lock and reads the updated state.

### 5.1 What the lock does not do

The lock serialises *writes to one state*. It does not stop two different configurations from changing the same real object, it does not stop someone changing the platform by hand, and it does not review anything. It also does not protect a long-running apply from a manual `force-unlock`. It is a mutual-exclusion mechanism for one file, nothing more.

### 5.2 How a backend operation runs

For `plan` or `apply` the tool (1) acquires the lock, (2) downloads the state, (3) refreshes and computes the plan, (4) applies and uploads updated state as it goes, (5) releases the lock. A plan alone also takes the lock because it may refresh and write; `-lock=false` on a plan is common for read-only checks, with the caveat that the plan may be computed against a state that is changing. Network failures during upload can leave local copies named `errored.tfstate`; keep them and push or import carefully (C13-L06).

### 5.3 How `terraform_remote_state` reads

The data source connects to the other backend with the credentials of the *current* run, downloads the other state, and exposes only its root-module **outputs**. Resources of the other state are not visible. If an output is renamed upstream, the downstream plan fails, a visible but unplanned coupling. For this reason treat the outputs of a state that others read as a **public interface** and change it with the same care as an API.

### 5.4 Migration flow

Moving to a remote backend: (1) back up (`state pull`), (2) add the backend block, (3) `init -migrate-state` with the settings, (4) plan (clean), (5) remove the old local files (the local state is now stale and could be mistaken for the real one). Tell the team: from now on nobody runs this configuration without the backend settings.

## 6. Real-world engineering examples

**Example 1: the Monday collision.** Two engineers apply to the same environment in the same minute. Because state lives in a bucket with locking, the second `apply` fails with the lock information naming the first engineer, who is in the same chat channel. The second engineer waits three minutes, retries, and the plan includes the first engineer's change. Without a lock the same minute would have produced a corrupted state and an hour of cleanup.

**Example 2: the CI runner that vanished.** A pipeline job applying to a bucket-backed state is killed when its runner is preempted. The lock object remains. The next job fails with the lock information: the ID, the job name and the time. The engineer confirms in the CI system that the first job is dead and no other run is in progress, runs `force-unlock` with that ID, and then runs a plan to see what the interrupted apply had left (two resources were created). Then they continue. The safety was in checking *before* unlocking.

**Example 3: the platform and application stacks.** The platform team owns the network configuration; application teams own theirs. The application stack finds the network with a data source on a tag; it has no access to the network state, which also contains a database admin password. A proposal to use `terraform_remote_state` is declined for that reason. (Illustrative scenarios.)

## 7. Technical demonstration

PostgreSQL runs in a container; commands are for Ubuntu 24.04.

### 7.1 Start the backend database

```bash
docker run -d --name c13-demo07-pg -e POSTGRES_PASSWORD=lab-only-password -e POSTGRES_DB=terraform_state \
  -p 127.0.0.1:5433:5432 postgres:17-alpine
docker exec c13-demo07-pg pg_isready -U postgres -d terraform_state
```

```text
/var/run/postgresql:5432 - accepting connections
```

The port is bound to the loopback address only, so nothing outside the machine can connect.

### 7.2 Migrate local state

After an apply with local state (a docker network), add `backend.tf` with `terraform { backend "pg" {} }`, then:

```bash
CONN='postgres://postgres:lab-only-password@127.0.0.1:5433/terraform_state?sslmode=disable'
terraform init -migrate-state -backend-config="conn_str=$CONN" -backend-config="schema_name=network"
```

```text
Initializing the backend...
Do you want to copy existing state to the new backend?
  Enter a value: yes

Successfully configured the backend "pg"! Terraform will automatically
use this backend unless the backend configuration changes.
```

`-force-copy` skips the question for scripts. `schema_name` is the PostgreSQL schema in which the backend keeps its table; using a different schema per configuration keeps their states apart. Check:

```bash
docker exec c13-demo07-pg psql -U postgres -d terraform_state -c 'select id, name from network.states'
```

```text
 id |  name
----+---------
  1 | default
```

(One row per CLI workspace; the default workspace is named `default`. The table layout is taken from the backend's documentation; confirm it against your version.)

### 7.3 Two applies at once

Make an apply slow (a `terraform_data` with a `local-exec` `sleep 15`), start it in terminal A, and in terminal B run the same command with `-lock-timeout=0s`:

```text
Error: Error acquiring the state lock

Error message: ... Lock Info:
  ID:        6f5b...
  Path:
  Operation: OperationTypeApply
  Who:       ravi@laptop
  Version:   1.16.7
  Created:   2026-11-17 09:14:02 +0000 UTC
  Info:
```

(Abridged; the exact layout varies by backend and version.) Read it as: who, doing what, since when. Do not unlock; wait for A to finish.

### 7.4 Kill an apply and observe the lock

Start another slow apply, then `kill -9` its process. For the `pg` backend, the lock is an advisory lock on the database session; when the process dies its connection closes and PostgreSQL releases the lock, so the next `terraform apply -lock-timeout=30s` simply proceeds. This is a property of this backend. With a backend that stores a lock record (S3 `use_lockfile`, Azure, GCS), the next run would instead fail with the lock information and you would apply section 4.5:

```bash
terraform force-unlock 6f5b0c2e-1111-2222-3333-444455556666     # ID taken from the error, only when the holder is certainly gone
```

```text
Terraform state has been successfully unlocked!
```

After either recovery run `terraform plan`: the interrupted resource may be tainted or missing.

### 7.5 Read another stack's output

In the consumer stack:

```hcl
data "terraform_remote_state" "network" {
  backend = "pg"
  config = {
    conn_str    = var.pg_conn
    schema_name = "network"
  }
}
```

and use `data.terraform_remote_state.network.outputs.network_name`. `terraform plan` in the consumer prints the output value known during plan; if the upstream stack has no such output you get `Unsupported attribute`. Notice that the consumer needs the connection string, hence read access to the whole upstream database schema.

### 7.6 S3 backend with a lock file (concept, not executed in the lab)

```hcl
terraform {
  backend "s3" {
    bucket       = "brewbase-tfstate-example"
    key          = "network/terraform.tfstate"
    region       = "eu-west-1"
    use_lockfile = true
    encrypt      = true
  }
}
```

`use_lockfile = true` makes the backend write a lock object beside the state; the older `dynamodb_table` lock is deprecated in current releases. The bucket should have versioning and public access blocked, and the identity running Terraform needs permission to read, write and delete objects under the key. Use an account with budget alerts if you try this; a bucket costs very little but is not free forever (C16-L24).

### 7.7 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Error: Backend initialization required` | Backend settings changed or `init` not run | Run `init` with the same `-backend-config` options |
| `Backend configuration changed` | Different settings than last time | `-reconfigure` (no copy) or `-migrate-state` (copy) |
| `Error acquiring the state lock` | Another run holds it | Wait or follow section 4.5 |
| `Error: Unsupported attribute ... outputs` | Upstream output missing | Apply upstream first or add the output |
| `pq: password authentication failed` | Wrong credentials in `conn_str` | Check the string; avoid putting secrets in Git |
| `Failed to save state ... errored.tfstate` | Upload failed mid-run | Keep the file; push after checking serial and lineage |

## 8. Hands-on lab

**Lab C13-LAB07: Share state between two engineers.** PostgreSQL in a container as the backend; migration, the lock error, a killed apply, and a second stack that reads the first one's output. Full instructions and `check.sh` are in [`labs/LAB07_Share_State_Between_Two_Engineers/`](../labs/LAB07_Share_State_Between_Two_Engineers/README.md).

- **Objective:** one state per stack in the database, consistent after an interrupted apply.
- **Environment and cost:** local Docker; free. The S3/Blob stretch needs an account and is not automated.
- **Tools:** Terraform 1.16.7 or OpenTofu 1.12.12, `postgres:17-alpine`, `jq`.
- **Validation:** `bash check.sh`.
- **Cleanup:** `bash cleanup.sh`; verify `docker ps -a --filter name=c13-lab07-` is empty.

## 9. Common mistakes and troubleshooting

- **Keeping the old local state after migrating.** Someone runs the old file and diverges. Delete it (after backup) and tell the team.
- **Credentials in the backend block.** Use partial configuration, environment variables or a credentials file outside Git.
- **`force-unlock` without checking.** It lets a second writer in.
- **`-lock=false` as a habit.** It removes the protection that the backend gives you.
- **One state for everything.** Slow plans and a large blast radius.
- **Not versioning the state bucket.** A bad write cannot be rolled back.
- **Relying on `terraform_remote_state` without thinking about access.** It requires reading the whole state, including secrets.
- **Treating upstream output names as private.** Renaming one breaks every consumer.
- **Forgetting that the state storage is infrastructure.** Who can delete the bucket or database?

**Debugging procedure for lock problems.** (1) Read the lock information: who, when, which operation. (2) Check whether that job or person is still running (CI, terminals). (3) If it is running, wait; use `-lock-timeout` in pipelines. (4) If it is certainly dead, `force-unlock ID`. (5) Run `plan` to see what the interrupted run left behind. (6) Record the incident and why it happened (runner pre-emption, timeout).

## 10. Best practices

- **Use a remote backend with locking from the first day of a shared project.**
- **Encrypt, version and restrict** the state storage; treat read access as access to secrets.
- **Keep backend settings out of the code** (partial configuration), identical across environments except for the key or schema.
- **Set `-lock-timeout`** in pipelines (for example 5 minutes) so that short collisions resolve themselves.
- **Split state by component and lifecycle,** with an explicit apply order.
- **Prefer data sources over `terraform_remote_state`** across ownership boundaries; document the outputs that others consume.
- **Automate bootstrap** of the state storage and protect it from deletion.
- **Run applies from a pipeline,** not laptops, so that one identity owns the state.
- **Back up state,** and test the restore.

## 11. Knowledge check

Answers and explanations are in [`exercises/L07_answers.md`](../exercises/L07_answers.md).

1. (Multiple choice) What does `terraform init -migrate-state` do? a) Deletes local state; b) Copies existing state to the new backend; c) Ignores the previous backend without copying; d) Upgrades providers.
2. (Multiple choice) What does `-reconfigure` do? a) Copies state; b) Re-reads the configuration without migrating state; c) Unlocks state; d) Reformats code.
3. (Scenario) Two engineers apply at once and one gets `Error acquiring the state lock`. List three pieces of information in the message and what you do first.
4. (Conceptual) Why does killing an apply release the lock with the `pg` backend but not with an S3 lock file? What does this mean for runbooks?
5. (Scenario) A pipeline runner was destroyed mid-apply and the lock remains. List the checks you make before `force-unlock` and the command afterwards that tells you what the apply left behind.
6. (Conceptual) Compare `terraform_remote_state` and a data source for sharing a network ID. Give one advantage of each and the main security concern with remote state.
7. (Multiple choice) Which statement about the S3 backend is correct today? a) Locking requires DynamoDB; b) `use_lockfile = true` writes a lock object beside the state; c) It cannot be encrypted; d) It cannot be versioned.
8. (Practical) Write the `init` command that configures the `pg` backend with a connection string from `$CONN` and schema `app`, without putting the string in the code. Where is the value stored afterwards?
9. (Scenario) A state with 4,000 resources takes 20 minutes to plan. Name two benefits and one cost of splitting it.
10. (Conceptual) Name two differences between choosing HCP Terraform and choosing a bucket backend plus CI for a team that uses OpenTofu.

## 12. Practical assignment

**Context.** The Brewbase platform team wants a shared state for the local lab stack, and a short operating guide for lock incidents.

**Requirements.**

1. Start the PostgreSQL backend as in LAB07. Create a new stack `inventory` (a network and an nginx container) with local state, then migrate it into schema `inventory` using partial configuration. Provide the `init` command in a `Makefile`, `justfile` or `README`.
2. Make `inventory` read a published value (for example the network name) from the LAB07 `network` stack with `terraform_remote_state`, and then replace that with a data source on a Docker network name. Write two paragraphs on the coupling and access differences.
3. Reproduce a lock collision and record the error. Write `LOCK_RUNBOOK.md` of at most one page: how to read the lock information, how to decide whether `force-unlock` is safe, what to run afterwards, and how the `pg` backend differs from an object-store backend.
4. Add a section to the runbook listing what must be true of a production state bucket (encryption, versioning, access control, deletion protection, backup).

**Acceptance criteria (testable).**

- `docker exec <pg> psql ... 'select count(*) from inventory.states'` returns at least 1, and `inventory/.terraform/terraform.tfstate` records backend type `pg`.
- No connection string or password appears in committed `.tf` files (`grep -r lab-only-password *.tf` finds none in `inventory`).
- A captured lock error is included, with the ID and operation visible.
- The runbook contains the decision checks before `force-unlock` and the follow-up `plan`.
- `terraform plan` is clean for the `inventory` stack both before and after replacing remote state with a data source.

Hints are in [`exercises/L07_hints.md`](../exercises/L07_hints.md); the reference solution and marking notes are in [`exercises/L07_solution.md`](../exercises/L07_solution.md).

## 13. Lesson summary

- A backend stores state; remote backends give a shared, lockable, often versioned state.
- Use partial configuration (`-backend-config`, environment variables) to keep settings and credentials out of code.
- `init -migrate-state` copies state to a new backend; `-reconfigure` does not; plan afterwards.
- Locks serialise writers; `-lock-timeout` waits, `-lock=false` removes protection; `force-unlock` is safe only when the holder is certainly gone.
- The `pg` backend uses advisory locks that disappear with the connection; S3 lock files, Azure and GCS keep a lock record that may need `force-unlock`.
- `terraform_remote_state` reads another configuration's outputs but requires access to its whole state; data sources and published outputs couple less.
- Compare backends on bootstrap, access control, versioning, cost and tool support; HCP Terraform has a free tier with a resource cap and is not available to OpenTofu.
- Split state by component for smaller plans and blast radius, and treat output names as an interface.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - backends, state locking and HCP Terraform.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - backend configuration including the `pg` and `s3` backends.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - remote state and HCP Terraform tutorials.
- **Terraform Best Practices** (Anton Babenko): https://www.terraform-best-practices.com/ - state layout.
