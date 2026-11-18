---
id: C13-L08
course: C13
module: C13-M3
title: Import, refactoring and drift
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C13-L07]
environment: local-containers
cost: "Free. Docker Engine and a public nginx image; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7 and OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "jq"]
diagrams: []
labs: [C13-LAB08]
deprecations: [DEP-11b]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Import, refactoring and drift

## 1. Lesson introduction

Real estates are never clean. A teammate fixes an outage by changing a setting on the host. Another creates a cache "just for now" outside the code. A cleanup pull request renames three resources and the plan proposes to destroy the database. A network that your team created three years ago is now operated by another team, but it is still in your state. Nothing here is a mistake in the tool; it is the normal difference between a description and a living system.

This lesson teaches the four moves that reconcile them. **Import** brings objects that already exist under management. **Refactoring** with `moved` blocks changes addresses without touching real objects. **`removed` blocks** stop managing something without destroying it. **Drift detection** finds the changes made outside the tool so that you can decide, for each one, whether to revert it or adopt it. The decisions matter more than the commands: every difference needs a classification and a recorded reason.

**The problem this lesson solves:** bringing a codebase, its state and the real infrastructure back into agreement without destroying anything by accident, and keeping them in agreement.

## 2. Prerequisites

- [C13-L07](L07_Remote_State_Locking_And_Team_Workflows.md): shared state, locks and recovery.
- [C13-L06](L06_Understanding_And_Managing_State.md): addresses, `state mv`, `state rm`, refresh-only plans.
- [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md): `count`, `for_each` and `lifecycle`.

**Self-check:**

1. What does a plan say when you rename a resource block in code only? (One address to destroy and one to create.)
2. What does `state rm` do to the real object? (Nothing; it forgets it.)
3. What exit codes does `plan -detailed-exitcode` return? (0 no changes, 1 error, 2 changes.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Bring existing resources under management with `import` blocks and generated configuration.
2. Refactor addresses safely with `moved` blocks and stop managing resources with `removed` blocks.
3. Detect drift with refresh-only plans and a scheduled `-detailed-exitcode` check, and decide whether to revert or adopt each change.
4. Reconcile a codebase whose state, configuration and real infrastructure disagree.

## 4. Conceptual explanation

### 4.1 Four kinds of disagreement

| Kind | What happened | Typical symptom in a plan | Usual tool |
|---|---|---|---|
| **Unmanaged object** | A real object exists that no state entry owns | Nothing (the tool does not know it); or a create that clashes with it | `import` |
| **Refactor** | The code's address for an object changed | Destroy of the old address, create of the new | `moved` |
| **Ownership change** | The object stays but this configuration must stop managing it | Destroy of an object you want to keep | `removed` (`destroy = false`) |
| **Drift** | The real object was changed outside the tool | `~` update or `-/+` replace to undo it | revert (apply) or adopt (change the code) |

A fifth situation, a **stale or lost state**, is handled by C13-L06 and C13-L07.

### 4.2 Import: the older command and the block

The CLI command `terraform import ADDRESS ID` adds one object to state. It has two drawbacks: it is an imperative action that nobody reviews, and it writes only state, leaving you to write the matching resource block by hand and guess its arguments.

An **`import` block** (Terraform 1.5 and later; OpenTofu supports it too) puts the intention in code:

```hcl
import {
  to = docker_volume.cache
  id = "c13-lab08-cache"
}

resource "docker_volume" "cache" {
  name = "c13-lab08-cache"
}
```

`to` is the address in your configuration and `id` is the **import ID**: the provider-specific string that identifies the real object (a volume name, a cloud resource ID, a path). Every resource's documentation has an "Import" section stating the format. When you run `plan`, the tool shows `# docker_volume.cache will be imported`; on `apply` the object is added to state. Afterwards the block is no longer needed and can be deleted, though many teams keep it for a release so that every environment replays it. Newer versions also let an import block use `for_each` to import many similar objects, and in Terraform an `identity` map instead of `id`.

**A plan after import must be clean.** If it shows changes, your resource block does not match reality. Decide each difference: change the code to match (adopt), or let the apply change the object (revert).

### 4.3 Generated configuration

Writing a resource block for a complex object is tedious. With an import block and **no** resource block, you can ask the tool to write one:

```bash
terraform plan -generate-config-out=generated.tf
```

The tool reads the real object through the provider and writes a `resource` block with every attribute it found. OpenTofu also has the option. The output is a **draft**, not a solution: it is verbose, contains computed values that should not be set, and may need edits before it plans cleanly. Review it, delete what is read-only, replace literal values with variables or references, and move it into your files. The file must not exist beforehand.

### 4.4 `moved` blocks

A **`moved` block** records that an address changed. The tool then renames the state entry during the next plan instead of destroying and creating:

```hcl
moved {
  from = docker_container.app
  to   = docker_container.web
}
```

Cases it handles:

- **Rename a resource:** as above.
- **Move into a module:** `from = docker_container.web`, `to = module.stack.docker_container.web`.
- **Move out of a module** or between modules: the same, with both addresses.
- **`count` to `for_each`:** `from = docker_container.svc[0]`, `to = docker_container.svc["db"]`, one block per instance (this is how you leave the index-shift problem of C13-L03).
- **Single resource to `count`/`for_each`:** `from = x.y`, `to = x.y[0]` or `x.y["a"]`.

A `moved` block is **declarative**: it is in the pull request, it works for every state (dev, staging, prod) the first time each is planned, and the plan shows `# x has moved to y`. Keep moved blocks in the code until every environment has applied them (and, for a published module, much longer, because consumers upgrade at their own pace). They never touch real objects.

### 4.5 `removed` blocks

Deleting a resource block normally makes the tool destroy the object. A **`removed` block** says "stop managing this; do not destroy it":

```hcl
removed {
  from = docker_network.legacy

  lifecycle {
    destroy = false
  }
}
```

The resource block must be deleted from the code, `from` cannot contain an instance key, and `lifecycle { destroy = false }` makes the plan say the object "will be removed from the state" instead of destroyed. It is available in Terraform 1.7 and later and in OpenTofu. Setting `destroy = true` (the default) keeps the destroy behaviour but records the removal in the code, which is useful as history. Use it for ownership changes: the object moves to another team or another state, and you must not delete it.

### 4.6 Where drift comes from

**Drift** is a difference between the state (or code) and reality caused by something outside the tool: a console or CLI change, another automation, an autoscaler, or **provider defaults** that change between provider versions and make an object look different. Some drift is acceptable by design (an autoscaling group's desired count) and should be ignored explicitly with `ignore_changes` rather than reverted every day.

### 4.7 Detecting drift

- **`terraform plan -refresh-only`** shows how reality differs from state, without proposing infrastructure changes.
- **`terraform plan`** shows what the tool would do to bring reality to the code, which includes undoing drift.
- **`terraform plan -detailed-exitcode`** returns **0** (no changes), **1** (error) or **2** (changes present). A **scheduled** job that runs this against each environment and alerts on 2 is the simplest drift detector. It reports drift *and* pending code changes; to isolate drift, run it against the default branch.

Other tools exist. **driftctl**, a tool that compared a cloud account with state, is in maintenance mode and not recommended for new work. **HCP Terraform** offers drift detection (health assessments) on some plans; check the current plan limits. For most teams a scheduled `plan -detailed-exitcode` in CI plus an alert is enough.

### 4.8 Revert or adopt

For every drift, decide:

- **Revert:** the code is right. Apply restores the real object. Use this by default; it keeps the repository the source of truth.
- **Adopt:** reality is right (an emergency fix that must stay). Change the code to match the real setting, review it, and plan until it is clean. Record the reason.
- **Ignore deliberately:** another system owns the attribute. Add `lifecycle { ignore_changes = [attribute] }` with a comment naming the owner.

Do not apply an unreviewed plan "to make the alert go away". Every drift item is information about a process problem: why was a manual change needed?

### 4.9 Reconciling a mixed estate

When code, state and reality all disagree, work in this order and re-plan after each step: (1) **back up state**; (2) classify every line of the plan using the table in 4.1; (3) fix **addresses** first (`moved`), since they explain most spurious destroy/create pairs; (4) handle **ownership** (`removed`); (5) **import** missing objects; (6) decide **drift** one item at a time; (7) confirm no `destroy` remains that you did not intend, and apply; (8) write down each decision. The rule for the whole exercise is: **a plan that destroys something you did not mean to destroy is a plan you do not apply.**

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Import | Add an existing object to state | Create |
| Import ID | Provider-specific identifier used to import | Resource address |
| `moved` block | Declares an address change | `state mv` (imperative equivalent) |
| `removed` block | Stop managing an object, optionally without destroying it | Deleting the resource block alone |
| Drift | Real object differs from state or code due to outside change | A pending code change |
| Refresh-only plan | Shows state-vs-reality differences without infrastructure changes | A normal plan |
| Revert / adopt | Make reality match code / make code match reality | Ignore |
| `-detailed-exitcode` | `plan` exit status 0, 1 or 2 | Success/failure only |

## 5. Architecture and working principles

### 5.1 How the tool processes the blocks

During `plan` the tool processes the special blocks in a fixed order before it computes ordinary changes:

1. **`moved` blocks** are applied to the in-memory state: matching entries are renamed. The plan lists each as `# x has moved to y`. If both addresses already exist in state, or the `from` entry does not exist, the block is ignored or reported depending on the case.
2. **`removed` blocks** mark the state entry for removal. With `destroy = false` the entry is dropped without a destroy call; the plan prints `will be removed from the state`.
3. **`import` blocks** are resolved: the provider reads the object by ID and the tool adds it to the planned state. The plan prints `will be imported`.
4. **Refresh** reads the real objects.
5. **Ordinary diff** compares configuration with the resulting state and lists creates, updates, replacements and destroys.

Because the special blocks are applied first, a single plan can contain a rename, an import and a removal and still be a normal reviewable plan. All of them take effect only on `apply`, and a saved plan carries them.

### 5.2 Why blocks beat commands

`state mv`, `state rm` and `import` (CLI) change state immediately and individually. In a team with several environments you must remember to run each command in each environment, in order, and nobody reviews them. Blocks are code: they are reviewed once, applied automatically in every environment at its next apply, and visible in the plan. The CLI commands remain useful for emergencies and for exploring (for example `state show`).

### 5.3 The drift loop

A mature team runs a continuous loop: a scheduled plan (`-detailed-exitcode`) per environment; on exit code 2 an alert with the plan attached; a person classifies each item (revert, adopt, ignore); the decision is made by code change or by an apply; the cause (why was a manual change needed?) is recorded. Over time the number of alerts falls because the *causes* are fixed, such as missing permissions that forced people to use the console.

### 5.4 Limits

Import does not discover objects; you must know the IDs. Import adds an object to *one* state; importing the same object into two states creates two owners who will fight. Not every resource type supports import (check its documentation). A provider update can change how attributes are read, so an import that planned clean last year may show a difference today; read the diff, it usually says why.

## 6. Real-world engineering examples

**Example 1: the rename that was safe.** A pull request renames fifteen resources to follow a naming convention. The plan shows fifteen destroys and fifteen creates, including a database. The reviewer asks for `moved` blocks; the author adds fifteen small blocks; the plan now shows fifteen `has moved` lines and nothing else. The same pull request is applied to staging and production on their own schedules, and neither needs a manual command.

**Example 2: adopting a click-ops estate.** A team inherits a cloud account built by hand. They write `import` blocks for the network, the subnets and the database, generate draft configuration, clean it up and plan until it is empty. They do this one component at a time, starting with the pieces that are easy to recreate, so that a mistake costs little. After three weeks the account is under management and the console is read-only for most people.

**Example 3: the alert at 02:00.** The scheduled drift check exits 2 for production: a security group allows a port that the code closes. The on-call engineer reads the plan, finds in the cloud's audit log that a contractor opened it during a debugging session, and reverts it by applying. The follow-up task is not "tell the contractor off" but "give contractors a safe way to debug". (Illustrative scenarios.)

## 7. Technical demonstration

The LAB08 estate: a network, a legacy network and an nginx container, built with version 1 of the code and then damaged. Commands for Ubuntu 24.04.

### 7.1 Read the broken plan

```bash
cd ~/c13-lab08/env && terraform plan
```

```text
  # docker_container.app will be destroyed
  # (because docker_container.app is not in configuration)
  # docker_container.web will be created
  # docker_network.legacy will be destroyed
  # (because docker_network.legacy is not in configuration)

Plan: 1 to add, 0 to change, 2 to destroy.
```

Two lines are the same object seen from two addresses (the container); one is an ownership problem (the legacy network); and the manual restart-policy change is not even visible, because the resource that holds it, `docker_container.app`, is about to be destroyed. This is why you fix addresses first.

### 7.2 Fix the rename with `moved`

Add to the code:

```hcl
moved {
  from = docker_container.app
  to   = docker_container.web
}
```

```bash
terraform plan
```

```text
  # docker_container.app has moved to docker_container.web
  ~ resource "docker_container" "web" {
      ~ restart = "always" -> "no"
    }
  # docker_network.legacy will be destroyed
Plan: 0 to add, 1 to change, 1 to destroy.
```

With the address problem solved, the drift appears: reality has `restart = "always"`, the code (by default) says `"no"`. The container is updated in place, not replaced. The line you must still solve is the legacy network.

### 7.3 Keep the legacy network with `removed`

```hcl
removed {
  from = docker_network.legacy

  lifecycle {
    destroy = false
  }
}
```

```text
  # docker_network.legacy will no longer be managed by Terraform, but will not be destroyed
Plan: 0 to add, 1 to change, 0 to destroy.
```

(Wording varies by tool and version: look for "removed from the state" or "will not be destroyed".) No destroy remains. The network keeps running, owned by the other team.

### 7.4 Adopt the hand-made volume

```hcl
import {
  to = docker_volume.cache
  id = "c13-lab08-cache"
}

resource "docker_volume" "cache" {
  name = "c13-lab08-cache"
}
```

```text
  # docker_volume.cache will be imported
Plan: 1 to import, 1 to change, 0 to destroy.
```

(Recent versions print an `import` count in the summary; older ones omit it.) A plan that imports and changes nothing else about the volume is a clean adoption. If it shows a change, compare the block with the real volume (`docker volume inspect`).

To write the resource block from reality instead, delete the resource block and run:

```bash
terraform plan -generate-config-out=generated.tf
```

```text
Terraform will perform the following actions:
  # docker_volume.cache will be imported
  # (config will be generated)
```

Then open `generated.tf`, tidy it and move it into `main.tf`.

### 7.5 Decide the drift: revert

The restart policy is set to `"always"` by a person. The code decision here is to revert: set `restart = "no"` explicitly in the container block so that the code states the policy and apply restores it. After `terraform apply` check:

```bash
docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' c13-lab08-web
terraform plan -detailed-exitcode; echo "exit=$?"
```

```text
no
No changes. Your infrastructure matches the configuration.
exit=0
```

If you had decided to adopt, you would write `restart = "always"` in the code and review it; `ignore_changes = [restart]` would tell the tool another system owns it.

### 7.6 Refresh-only to see drift on its own

Change it again by hand and look at drift without reverting it:

```bash
docker update --restart=unless-stopped c13-lab08-web
terraform plan -refresh-only
```

```text
Note: Objects have changed outside of Terraform
  # docker_container.web has changed
  ~ resource "docker_container" "web" {
      ~ restart = "no" -> "unless-stopped"
    }
This is a refresh-only plan, so Terraform will not take any actions to undo these.
```

`terraform apply -refresh-only` would accept the change into state; the next normal plan would then show the code reverting it. That is the order for adoption: record, then change the code.

### 7.7 The scheduled drift check

```bash
terraform plan -detailed-exitcode -input=false >/dev/null 2>&1; echo $?
```

```text
2
```

A CI job runs the same command on a schedule against every environment and alerts on exit code 2 (and on 1, a failed plan, which deserves an alert too). The lab's `drift_check.sh` wraps this. Use a read-only credential for scheduled checks where the backend and provider allow it.

### 7.8 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Cannot import non-existent remote object` | Wrong import ID or object absent | Check the resource's import documentation and the real object |
| `Configuration for import target does not exist` | `to` refers to a resource block that is not in the code (and no generation requested) | Add the block or use `-generate-config-out` |
| `Moved object still exists` | Both old and new addresses are in state or code | Remove one; a `moved` target must be new |
| `Invalid removed block` / unknown block | Tool too old or `from` has an instance key | Upgrade; use the resource address without an index |
| A plan after `moved` still destroys | Arguments changed as well as the address | Read `forces replacement` in the plan |
| `Resource already managed by Terraform` on import | The object is already in this or another state | Find the owner; one object, one state |

## 8. Hands-on lab

**Lab C13-LAB08: Break the estate, someone fixed it by hand.** A broken-start lab: a restart-policy change made by hand, a hand-made volume, a rename without `moved`, and a legacy network deleted from code. Decide, implement with blocks, document. Full instructions and the `check.sh` validator (fails after setup, passes after the fix) are in [`labs/LAB08_Break_The_Estate_Someone_Fixed_It_By_Hand/`](../labs/LAB08_Break_The_Estate_Someone_Fixed_It_By_Hand/README.md).

- **Objective:** a clean plan with nothing destroyed, and a decision log.
- **Environment and cost:** local Docker; free.
- **Tools:** Terraform 1.16.7 or OpenTofu 1.12.12, `jq`.
- **Validation:** `bash check.sh`.
- **Cleanup:** `bash cleanup.sh`; verify with `docker ps -a --filter name=c13-lab08-` (empty).

## 9. Common mistakes and troubleshooting

- **Applying a plan that contains an unexpected destroy.** Stop; classify it first.
- **Using `state rm` where a `removed` block fits,** and forgetting to repeat it in other environments.
- **Deleting a resource block to "stop managing" it.** That destroys the object. Use `removed` with `destroy = false`.
- **Removing `moved` blocks too early.** An environment that has not applied them will plan a destroy and create. Keep them until every state has moved, and longer in shared modules.
- **Importing the same object into two states.** Two owners will fight.
- **Trusting generated configuration blindly.** It may set read-only attributes or embed secrets.
- **Reverting drift automatically.** An automatic apply can undo an emergency fix. Alert and decide.
- **Silencing drift with `ignore_changes` everywhere.** List specific attributes and name the owning system.
- **Ignoring exit code 1 in a scheduled check.** A plan that cannot run (expired credentials, locked state) is also a failure of detection.

**Debugging procedure for a mixed estate.** (1) Back up state. (2) Run `plan` and list every destroy, create and change. (3) Pair destroys with creates that look like renames: write `moved` blocks. (4) For destroys of objects you must keep: `removed` with `destroy = false`. (5) For unmanaged objects: `import`. (6) Re-plan; the remaining changes are drift or genuine changes: classify each as revert, adopt or ignore. (7) Apply only when no destroy is unintended; confirm with `plan -detailed-exitcode` equal to 0. (8) Write the decision log.

## 10. Best practices

- **Prefer `moved`, `removed` and `import` blocks** to CLI state commands: reviewable, repeatable, plan-visible.
- **Import in small steps,** easy-to-recreate things first, and plan after each.
- **Treat generated configuration as a draft;** review and simplify it.
- **Back up state before reconciliation** and keep plan outputs as evidence.
- **Keep `moved` blocks until all states have applied them,** and for published modules, for several releases.
- **Run scheduled drift checks** with `-detailed-exitcode`, alert on 1 and 2, and review each alert.
- **Decide drift deliberately:** revert by default, adopt with review, ignore with a named owner.
- **Reduce the causes:** if people change things by hand, give them the access, tooling or speed that makes the pull request path easier.
- **One object, one state.** Record ownership of every shared object.

## 11. Knowledge check

Answers and explanations are in [`exercises/L08_answers.md`](../exercises/L08_answers.md).

1. (Multiple choice) You rename `docker_container.app` to `docker_container.web` in code. What stops the destroy-and-create? a) `terraform fmt`; b) A `moved` block; c) `-target`; d) `ignore_changes`.
2. (Multiple choice) What does `removed { from = docker_network.legacy  lifecycle { destroy = false } }` do? a) Destroys the network; b) Stops managing it and keeps the real network; c) Imports it; d) Locks it.
3. (Scenario) A plan shows `docker_volume.cache will be imported` and, under it, `~ driver = "local" -> "other"`. What does the change tell you and what do you do?
4. (Practical) Write the `moved` blocks that migrate `docker_container.svc[0]` and `docker_container.svc[1]` to a `for_each` resource with keys `"db"` and `"cache"`.
5. (Conceptual) Explain the difference between revert and adopt for a drifted setting, and give one situation where `ignore_changes` is right instead.
6. (Scenario) The scheduled drift job exits with 2 every night for an autoscaled group's `desired_capacity`. What should the team do, and what should it not do?
7. (Conceptual) Why are `import` blocks preferred to `terraform import` in a team with three environments?
8. (Practical) What does `plan -detailed-exitcode` return for no changes, an error, and changes? Write a shell `case` statement that prints a message for each.
9. (Scenario) After adding `moved` blocks a plan still shows a destroy and create for one resource. Give two possible reasons.
10. (Conceptual) Why must generated configuration be reviewed, and give two things to look for.

## 12. Practical assignment

**Context.** A Brewbase environment has been modified by several people. You must reconcile it and prove that you did not destroy anything.

**Requirements.**

1. Run LAB08 setup (or equivalent): the estate is deliberately inconsistent. Do not look at the solution first.
2. Produce a **classification table** (difference, class, decision, reason) before you change any file.
3. Implement every decision with `moved`, `removed` and `import` blocks and ordinary code changes (no `state mv`, `state rm` or CLI `import`).
4. Add the drift-check script to a CI-style file (a shell script or a workflow draft) that fails on exit 1 and alerts on exit 2, and run it once against the repaired estate and once after a new manual change.
5. Write a five-line post-incident note: the cause of each manual change and one process change that would prevent it.

**Acceptance criteria (testable).**

- `terraform plan -detailed-exitcode` exits 0; `bash check.sh` passes.
- The container ID and the legacy network ID are identical to those recorded by setup, and the volume exists.
- The classification table covers every difference and names a decision for each.
- The drift script prints OK before and DRIFT (exit 2) after a new manual `docker update`, and exits 1 when the configuration is broken on purpose.
- The code contains `moved`, `removed` and `import` blocks and none of the CLI state commands appear in the shell history of the solution (state this in the note).

Hints are in [`exercises/L08_hints.md`](../exercises/L08_hints.md); the reference solution and marking notes are in [`exercises/L08_solution.md`](../exercises/L08_solution.md).

## 13. Lesson summary

- Differences between code, state and reality fall into four kinds: unmanaged object, refactor, ownership change and drift.
- `import` blocks (with `-generate-config-out` for a draft) adopt objects; the plan after import must be clean.
- `moved` blocks rename or relocate addresses without touching real objects, including `count` to `for_each`.
- `removed` blocks with `lifecycle { destroy = false }` stop management without destroying.
- Declarative blocks are reviewable and replay in every environment; CLI state commands are for emergencies.
- Detect drift with `plan -refresh-only` and scheduled `plan -detailed-exitcode` (0, 1, 2); driftctl is in maintenance mode.
- For each drift decide: revert, adopt, or ignore deliberately with a named owner.
- Reconcile in order: back up, classify, fix addresses, handle ownership, import, decide drift, verify no unintended destroy, document.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - the `import`, `moved` and `removed` block references and the refactoring guide.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - the same blocks with OpenTofu's behaviour.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - tutorials on importing infrastructure and refactoring.
