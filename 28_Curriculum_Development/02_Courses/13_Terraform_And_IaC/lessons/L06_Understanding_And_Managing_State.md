---
id: C13-L06
course: C13
module: C13-M3
title: Understanding and managing state
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C13-L04]
environment: local-containers
cost: "Free. Docker Engine and a public PostgreSQL image; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.7 and OpenTofu 1.12.12", "provider kreuzwerker/docker ~> 4.0", "jq"]
diagrams: [C13-D04]
labs: [C13-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Understanding and managing state

## 1. Lesson introduction

Every engineer who uses Terraform or OpenTofu long enough has the same bad afternoon. Someone deletes `terraform.tfstate` "to clean up", or renames a resource and watches the plan propose to destroy the production database, or commits a state file to Git and discovers that it contains the database password. All three have the same root: not knowing what the state file is.

**State** is the tool's memory. It is a file (or a record in a backend) that says "the resource block `docker_container.db` is the real container with this ID, and it had these attributes the last time I looked". Without it the tool cannot tell which real objects it owns, cannot tell what changed, and cannot safely delete anything. This lesson opens the file, explains every part you need to know, and teaches the few commands that edit it, when each is appropriate, and why each is risky. It also covers the fact that state holds secrets, and what you can do about that, including OpenTofu's client-side state encryption, which Terraform does not offer.

**The problem this lesson solves:** treating state as an understood, protected artefact instead of a mysterious file that you hope nobody touches.

## 2. Prerequisites

- [C13-L04](L04_Variables_Outputs_Locals_And_Expressions.md): variables, sensitive values and outputs.
- [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md): resource addresses and instances.
- [C13-L05](L05_Diagnosing_Failed_Plans_And_Applies.md): what state holds after a partial apply (recommended).
- Reading JSON with `jq` ([C06-L15](../../06_Bash/lessons/L15_Querying_And_Transforming_JSON_With_Jq.md)).

**Self-check:**

1. What is a resource address? (The name of an instance such as `docker_container.svc["db"]`.)
2. Does `sensitive = true` encrypt a value in state? (No; it only hides it in output.)
3. What does `jq '.resources[].type'` print for a state file? (The type of each resource.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain what the state file records and why plans need it.
2. Inspect and modify state with `state list`, `show`, `mv` and `rm`, and explain when each is appropriate.
3. Identify sensitive data in state and protect it, including OpenTofu's client-side state encryption.
4. Use refresh-only plans and `-replace`, and explain how they differ from a normal plan.

## 4. Conceptual explanation

### 4.1 What state contains

The state file is JSON. The top level holds bookkeeping, and a list of resources:

| Field | Meaning |
|---|---|
| `version` | Format version of the state file (4 for current releases of both tools) |
| `terraform_version` | Version of the tool that last wrote it |
| `serial` | A counter that increases with every change to the state |
| `lineage` | A UUID created when the state was first made; identifies "this history" |
| `outputs` | The values of root outputs |
| `resources` | One entry per resource block (or data source), with its instances |

Each instance records the provider, the **attributes** the provider returned (everything the platform reported, including computed values like IDs), its `dependencies` and a `schema_version`. A real file for one container is hundreds of lines.

**Serial and lineage** guard against mistakes. When you push or upload state, a higher `serial` replaces a lower one; a different `lineage` means "this is a different history" and the tool refuses to overwrite without force. That is how it notices that you are about to replace the production state with a development file.

### 4.2 Why state exists

1. **Mapping.** The configuration says `docker_container.db`; the platform knows an ID like `4f3a...`. Only state connects the two. A resource in code with no state entry is "to be created"; an entry with no code is "to be destroyed".
2. **Metadata.** The tool records dependencies between objects so that it can destroy them in the right order even after you delete the code that expressed the dependency.
3. **Performance.** In very large infrastructures the tool can use recorded attributes instead of asking the platform about everything (refresh can be skipped with `-refresh=false`, at the cost of not noticing drift).
4. **Diffing.** A plan compares three things: the desired configuration, the prior state and the refreshed reality. Without the prior state it could not tell "someone added this by hand" from "I should create this".

### 4.3 The three views

At any moment there are three descriptions of your infrastructure: the **configuration** (what you want), the **state** (what the tool last knew) and the **real infrastructure** (what exists). Most state problems are two of those disagreeing. A plan first **refreshes** (updates the state view from reality), then compares configuration with the refreshed state and proposes the actions that close the gap.

### 4.4 Inspecting state

| Command | What it does | Risk |
|---|---|---|
| `terraform state list` | Lists addresses of everything tracked | None |
| `terraform state show ADDR` | Prints one resource's attributes | May print secrets |
| `terraform state pull` | Prints the whole state as JSON | May print secrets |
| `terraform show` | Human-readable state (or a saved plan) | May print secrets |
| `terraform output` | Values of outputs | Sensitive ones are hidden unless `-raw`/`-json` |

OpenTofu has the same commands. `terraform show -json` and `state pull` are the inputs for `jq` scripts and policy checks.

### 4.5 Changing state: `mv`, `rm` and friends

| Command | What it does | When it is appropriate |
|---|---|---|
| `state mv OLD NEW` | Moves a state entry to a new address | After renaming a resource in code, or moving it into a module, when you cannot use a `moved` block |
| `state rm ADDR` | Removes an entry from state **without** touching the real object ("forget") | When something else should own the object from now on |
| `state push FILE` | Overwrites the remote state with a local file | Almost never; recovery only |
| `import` / `import` block | Adds an existing real object to state | Adopting objects (C13-L08) |

Every state-changing command writes a backup (`terraform.tfstate.backup` locally), and takes the state lock where the backend supports it. They are **imperative edits to the tool's memory**: they are not reviewed in a pull request and not recorded in Git. That is why the modern alternatives, `moved`, `removed` and `import` **blocks** in code (C13-L08), are preferred wherever available: they are reviewable, repeatable on every environment, and plan-visible. Use the CLI commands for one-off recovery and always run a plan afterwards; the plan should say `No changes`.

### 4.6 Secrets in state

State contains every attribute the provider returned, including passwords, private keys and tokens that you passed as arguments, and in most cases values marked `sensitive`. The following are all true: the state file is plain text JSON; `sensitive = true` hides values from the console but not from the file; `terraform state pull`, `show` and `output -json` print them; anyone who can read the state can read the secrets. Therefore:

- **Never commit state** to Git, and add `*.tfstate*` to `.gitignore`.
- Store state in a **backend with access control, encryption at rest and versioning** (C13-L07).
- Give people the **least access** to the state they need; reading state is nearly as powerful as reading the secrets.
- **Avoid putting secrets in configuration** where possible: generate them in the platform, read them from a secret manager, and use **ephemeral values** and write-only arguments where your tool and provider support them (C13-L04).
- In transit, backends use TLS; make sure it is not disabled.

### 4.7 OpenTofu state and plan encryption

OpenTofu (since version 1.7) can **encrypt the state and plan files client-side**, before they are written or uploaded, so that even an unprotected backend only ever holds ciphertext. **Terraform has no equivalent**; its protection relies on the backend (for example an encrypted S3 bucket) and access control. The configuration lives in an `encryption` block inside `terraform {}`:

```hcl
terraform {
  encryption {
    key_provider "pbkdf2" "lab" {
      passphrase = "a passphrase of at least sixteen characters"
    }

    method "aes_gcm" "lab" {
      keys = key_provider.pbkdf2.lab
    }

    state {
      method   = method.aes_gcm.lab
      enforced = true
    }
  }
}
```

- A **key provider** produces the encryption key: `pbkdf2` derives it from a passphrase; others fetch keys from cloud key-management services or a secrets store.
- A **method** uses the key (AES-GCM).
- `state {}` and `plan {}` blocks say which files use which method. `enforced = true` refuses to read or write unencrypted data.
- To migrate an existing state, add `method "unencrypted" "migrate" {}` and a `fallback { method = method.unencrypted.migrate }` inside `state {}`, apply so that the state is rewritten encrypted, then remove the fallback.

The block cannot take input variables; supply the configuration (including secrets) from the environment variable `TF_ENCRYPTION`, or from a file that is not committed. Because Terraform rejects an `encryption` block, a repository that supports both tools can put it in a file ending `.tofu`, which only OpenTofu reads. Remember that **losing the key means losing the state**: keep the key in a managed secret store with backup. A passphrase written into a committed file protects nothing; the lab uses one only because it is throwaway.

### 4.8 Refresh-only plans

A normal plan refreshes and then proposes changes to make reality match the *code*. A **refresh-only** plan (`terraform plan -refresh-only`) refreshes and then shows only how the *state* would be updated to match reality, proposing no changes to infrastructure. `terraform apply -refresh-only` writes those updates into state after you approve them. Use it to see and record drift (someone changed a thing by hand) without reverting it. The old command `terraform refresh` does the same without showing a plan first and is deprecated for that reason.

### 4.9 `-replace` versus the deprecated `taint`

`terraform apply -replace=ADDR` (and `plan -replace=ADDR`) forces the replacement of one resource instance in the next run, and the plan shows it as `-/+`. `terraform taint ADDR` achieved the same by marking state before the plan, which hid the effect until later and could not be reviewed; it is deprecated. `terraform untaint` removes a taint. Prefer `-replace`; the plan documents the intention, and a saved plan can be reviewed first.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| State | The tool's record mapping resources to real objects | The configuration; a backup |
| Serial / lineage | Change counter / identity of a state history | Version of the tool |
| Backend | Where state is stored (local file, remote service) | A provider |
| Refresh | Updating the state view from real infrastructure | Apply |
| Refresh-only plan | A plan that only updates state to match reality | A normal plan |
| `state rm` | Forget an object without destroying it | `destroy` |
| `-replace` | Force replacement of one instance next run | `taint` (deprecated) |
| Client-side encryption | Encrypting state before it leaves the machine (OpenTofu) | Encryption at rest in a bucket |

## 5. Architecture and working principles

```mermaid
%% C13-D04 Configuration, state and real infrastructure
flowchart LR
    cfg["Configuration: .tf files in Git"]
    st[("State: addresses, real IDs, attributes, serial, lineage")]
    real["Real infrastructure: containers, networks, volumes"]
    plan{"plan"}
    cfg -->|"desired"| plan
    st -->|"last known"| plan
    real -->|"refresh: ask the provider"| plan
    plan -->|"actions: create, update, replace, destroy"| apply["apply"]
    apply -->|"API calls"| real
    apply -->|"record results"| st
    real -.->|"changed by hand: drift"| real
```

*Figure 4. Three descriptions of one system. A plan compares them; apply changes the real world and then records the result in state.*

1. The configuration says what you want.
2. State says what the tool last knew about each object.
3. Refresh asks the provider what the real objects look like now and updates the in-memory view.
4. The plan compares desired with refreshed and lists actions.
5. Apply calls the provider's APIs and, after each success, writes the result into state.
6. If someone changes the real world outside the tool, the next refresh sees it as **drift**.

**Alt text:** Configuration, state and real infrastructure feed into a plan node; the plan leads to apply, which changes the real infrastructure and records the outcome in state. A dashed arrow shows hand changes to real infrastructure that the next refresh will notice.

### 5.1 The state file is written throughout an apply

The tool does not wait until the end to write state. After each resource operation it updates the in-memory state and persists it (remote backends may batch writes, but the principle holds). That is why a crashed apply leaves useful state. It is also why a lock is essential: two writers would interleave their updates (C13-L07).

### 5.2 State is the base of every plan

A plan is computed from the state you point at. If you run a plan with the wrong state file or the wrong backend, the tool will faithfully propose to destroy everything the wrong state does not know about. Many "Terraform deleted my environment" stories are "the state was empty or pointed elsewhere". Before any large apply, check what state you are using: `terraform state list | head` and the backend line printed by `init`.

### 5.3 Backups and versions

Local state creates `terraform.tfstate.backup` on each write. Remote backends can keep versions (object-store versioning). Treat a state backup like any backup: stored separately, access controlled, and tested by restoring. State push of an old backup is a recovery tool that can lose recent changes; use it with the serial and lineage in mind.

### 5.4 Where the encryption fits

Backend encryption at rest protects against loss of the storage medium. Client-side encryption (OpenTofu) protects against a compromised or over-shared backend: the stored object is ciphertext, and the key never leaves the client or its key manager. Neither replaces access control; reading state through the tool still decrypts it for the user who holds the key.

## 6. Real-world engineering examples

**Example 1: the deleted state file.** An engineer removes `terraform.tfstate` from a shared folder to "reset the lab". The real containers keep running. The next plan wants to create them again, and the apply fails with name conflicts. The recovery is to re-import each object or destroy them by hand. The lesson: the state file is the only link between code and objects, so deleting it does not delete infrastructure, it deletes the knowledge of it.

**Example 2: the rename that looked like a replacement.** A cleanup pull request renames `docker_container.db` to `docker_container.database`. The plan shows `1 to add, 1 to destroy`: to the tool these are two different addresses. The reviewer asks for a `moved` block (C13-L08) or, in a one-off, a `terraform state mv`, after which the plan reads `No changes`. The review caught a database replacement that a green test run would not.

**Example 3: the password in the repository.** A small team commits `terraform.tfstate` "so everyone has the same state". Months later a security review greps the repository history and finds the production database password. The team rotates the secret, removes the file from history, moves state to an access-controlled remote backend, and adds a pre-commit rule that rejects `*.tfstate`. (Illustrative scenarios.)

## 7. Technical demonstration

The lab stack (LAB06) is a network, a volume and a PostgreSQL container with a throwaway password. Commands for Ubuntu 24.04.

### 7.1 Read the file

```bash
cd ~/c13-lab06/stack && terraform init && terraform apply -auto-approve
jq '{version, terraform_version, serial, lineage}' terraform.tfstate
jq -r '.resources[] | "\(.mode) \(.type) \(.name)"' terraform.tfstate
```

```text
{
  "version": 4,
  "terraform_version": "1.16.7",
  "serial": 7,
  "lineage": "3f1c6e0e-..."
}
managed docker_container db
managed docker_image db
managed docker_network net
managed docker_volume data
```

(Serial and lineage differ per run.) Then find the secret:

```bash
jq -r '.resources[] | select(.type=="docker_container") | .instances[0].attributes.env[]' terraform.tfstate
```

```text
POSTGRES_PASSWORD=lab-only-password
```

The password the code passed as an argument is stored verbatim. No `sensitive` marking could have prevented that.

### 7.2 `state list` and `state show`

```bash
terraform state list
terraform state show docker_volume.data
```

```text
docker_container.db
docker_image.db
docker_network.net
docker_volume.data
# docker_volume.data:
resource "docker_volume" "data" {
    driver     = "local"
    id         = "c13-lab06-data"
    mountpoint = "/var/lib/docker/volumes/c13-lab06-data/_data"
    name       = "c13-lab06-data"
}
```

`state show` prints in configuration-like form. Exact attributes vary by provider version.

### 7.3 Rename with `state mv`

Edit `main.tf`: change `resource "docker_container" "db"` to `"database"`. Plan:

```bash
terraform plan
```

```text
  # docker_container.database will be created
  # docker_container.db will be destroyed
Plan: 1 to add, 0 to change, 1 to destroy.
```

Do not apply. Move the state entry instead:

```bash
terraform state mv docker_container.db docker_container.database
terraform plan
```

```text
Move "docker_container.db" to "docker_container.database"
Successfully moved 1 object(s).
...
No changes. Your infrastructure matches the configuration.
```

The real container was never touched. A `moved` block would have achieved the same in code (C13-L08).

### 7.4 Forget and re-import

```bash
terraform state rm docker_volume.data
terraform plan
```

```text
  # docker_volume.data will be created
Plan: 1 to add, 0 to change, 0 to destroy.
```

The volume still exists in Docker, but the tool forgot it. Adopt it again:

```bash
terraform import docker_volume.data c13-lab06-data
terraform plan
```

```text
docker_volume.data: Import prepared!
Import successful!
No changes. Your infrastructure matches the configuration.
```

The import ID for this resource type is the volume name (taken from the provider's documentation; other resource types use other IDs, so always check the import section of the resource's page).

### 7.5 Refresh-only and `-replace`

```bash
docker stop c13-lab06-db
terraform plan -refresh-only
```

```text
Note: Objects have changed outside of Terraform
  # docker_container.database has changed
  ~ resource "docker_container" "database" { ... }
This is a refresh-only plan, so Terraform will not take any actions to undo these.
```

The plan reports the drift and proposes no infrastructure change. `apply -refresh-only` would record it into state. A normal `terraform plan` would instead propose to start the container again to match the code (the provider's `must_run` default is true). Now preview a forced replacement:

```bash
terraform plan -replace=docker_volume.data
```

```text
  # docker_volume.data will be replaced, as requested
-/+ resource "docker_volume" "data" { ... }
Plan: 1 to add, 0 to change, 1 to destroy.
```

(Replacing a volume would delete its data; the lab does not apply it.)

### 7.6 Encrypt a second stack's state with OpenTofu

```bash
cd ~/c13-lab06/enc && tofu init && tofu apply -auto-approve
grep -c top-secret-lab-value terraform.tfstate
```

```text
1
```

The secret is in the state in clear text. Add `encryption.tofu` with the `fallback` block, run `tofu apply -auto-approve -replace=local_sensitive_file.secret`, replace the file with the final version (no fallback, `enforced = true`), and check:

```bash
tofu plan
grep -c encrypted_data terraform.tfstate
grep -c top-secret-lab-value terraform.tfstate
mv encryption.tofu encryption.tofu.off && tofu plan
```

```text
No changes. Your infrastructure matches the configuration.
1
0
Error: encountered an unencrypted payload without a fallback specified ...
```

Without the key configuration OpenTofu cannot make sense of the file. (The last message is paraphrased; the wording differs by version.) Restore the file afterwards.

### 7.7 Common errors

| Message | Cause | Fix |
|---|---|---|
| `Error: Invalid target address` on `state mv` | Typo or wrong quoting of an address with a key | Quote: `'docker_container.svc["db"]'` |
| `Cannot import non-existent remote object` | Wrong import ID or the object is not there | Check the resource's import documentation and `docker inspect` |
| `Error acquiring the state lock` | Another run holds the lock | See C13-L07 |
| `Error: Failed to load state: state snapshot was created by Terraform vX, which is newer than current` | State written by a newer tool version | Use the newer version; do not downgrade state by hand |
| `Resource instance managed by newer provider version` | Provider schema newer than the one installed | Run `init -upgrade` |

## 8. Hands-on lab

**Lab C13-LAB06: Look inside the state.** Inspect state with `jq`, find the password, rename with `state mv`, forget and re-import a volume, preview `-replace`, and encrypt a second state with OpenTofu. Full instructions and `check.sh` are in [`labs/LAB06_Look_Inside_The_State/`](../labs/LAB06_Look_Inside_The_State/README.md).

- **Objective:** `plan` reports no changes after each state operation, and the encrypted state is unreadable without the key.
- **Environment and cost:** local Docker and files; free.
- **Tools:** Terraform 1.16.7 and/or OpenTofu 1.12.12, `jq`.
- **Validation:** `bash check.sh` (the encryption checks print `SKIP` if OpenTofu is not installed).
- **Cleanup:** `bash cleanup.sh`; verify with `docker ps -a --filter name=c13-lab06-` (empty).

## 9. Common mistakes and troubleshooting

- **Deleting or editing the state file by hand.** It breaks the link to real objects. Use the commands, with backups.
- **Committing state, or sharing it by chat or email.** It holds secrets.
- **Renaming resources in code without telling state.** The plan shows destroy and create. Use `moved` blocks (preferred) or `state mv`.
- **Using `state rm` thinking it destroys.** It only forgets; the object keeps running and costing money.
- **Running `state push` to "fix" things.** A wrong push can overwrite newer state; compare serial and lineage first.
- **Believing `sensitive` protects state.** It does not.
- **Skipping `plan` after a state command.** Always plan; the expected result is `No changes`.
- **Losing the OpenTofu encryption key.** Without it, the state cannot be read.
- **Using one state for unrelated stacks.** A mistake in one affects all; split state by component (C13-L07).

**Debugging procedure for "plan wants to destroy things it should not".** (1) Confirm which state is in use (`init` output, `terraform state list | wc -l`). (2) Compare the addresses in `state list` with the resource blocks; a rename shows as one destroyed and one created address. (3) For each mismatch decide: rename (`moved` or `state mv`), adopt (`import`), or forget (`state rm`). (4) Run `plan` until it reports no unintended changes. (5) Record what you did in the pull request.

## 10. Best practices

- **Treat state as sensitive data:** remote backend, access control, encryption, versioning, no Git.
- **Prefer declarative state changes** (`moved`, `removed`, `import` blocks) over CLI edits so that reviewers see them and every environment replays them.
- **Always plan before and after** any state operation and keep the output.
- **Take a backup first:** `terraform state pull > backup.json` before manual surgery.
- **Keep state small and scoped** (per component or environment) so that a mistake has limited blast radius.
- **Use refresh-only plans** to see drift without changing anything, then decide.
- **Prefer `-replace` to `taint`.**
- **Back up encryption keys** in a managed secret store; test recovery.
- **Limit who can read state** as strictly as who can read the secrets inside it.

## 11. Knowledge check

Answers and explanations are in [`exercises/L06_answers.md`](../exercises/L06_answers.md).

1. (Multiple choice) What does the `serial` in a state file do? a) Identifies the provider; b) Increases with each change to the state; c) Is the tool's licence number; d) Counts resources.
2. (Multiple choice) You rename `docker_container.web` to `docker_container.frontend` in code only. What does the plan show? a) No changes; b) Update in place; c) One resource to destroy and one to create; d) An error.
3. (Conceptual) State the three things a plan compares, and explain why a plan with no state would try to create resources that already exist.
4. (Scenario) A teammate ran `terraform state rm aws_db_instance.main` "to get rid of the database". What actually happened to the database, to the next plan and to the bill?
5. (Practical) Write the two commands that move `docker_container.db` to `module.stack.docker_container.db` and then confirm the plan is clean. What is the declarative alternative?
6. (Scenario) A security reviewer finds the string `lab-only-password` in a committed `terraform.tfstate` although the variable was marked sensitive. Explain why and list three controls.
7. (Conceptual) How does `plan -refresh-only` differ from `plan`? When would you choose it?
8. (Multiple choice) Which statement about OpenTofu state encryption is true? a) Terraform has it too; b) It encrypts before storing and the key never needs to leave the client; c) It replaces access control; d) It needs a plugin from the registry for each backend.
9. (Practical) Which command forces the replacement of `docker_volume.data` on the next apply without editing state beforehand, and what is deprecated in its favour?
10. (Scenario) After `terraform state push old.tfstate` the plan wants to recreate things that were applied yesterday. What went wrong and what should you have checked first?

## 12. Practical assignment

**Context.** The Brewbase platform team inherited a local Docker stack and a state file. They need a short written assessment and a safe rename.

**Requirements.**

1. Apply the LAB06 stack. Write `STATE_REPORT.md` listing: the state format `version`, `serial` and `lineage`; every resource address; which attributes in state contain secrets (with the `jq` commands that found them); and what a person with read access to the state could do with them.
2. Rename the container resource to `docker_container.database` using a `terraform state mv`, then repeat the whole exercise in a fresh copy using a `moved` block instead (see the next lessons or the documentation) and compare: which approach would a pull request reviewer see?
3. Demonstrate `plan -refresh-only` after stopping the container and explain in two sentences why it proposed no change to infrastructure.
4. With OpenTofu, encrypt the state of the small `enc` stack and add to the report a short threat statement: what the encryption protects against, what it does not, and where the key must live in a team.

**Acceptance criteria (testable).**

- `STATE_REPORT.md` contains the version, serial, lineage and at least one working `jq` command that prints the password.
- After each rename approach, `terraform plan -detailed-exitcode` exits 0 and the container ID before and after is identical (`docker inspect -f '{{.Id}}' c13-lab06-db`).
- The refresh-only plan output is included and states that no actions are taken.
- `grep -c <secret> terraform.tfstate` is `0` for the encrypted stack and `encrypted_data` is present.

Hints are in [`exercises/L06_hints.md`](../exercises/L06_hints.md); the reference solution and marking notes are in [`exercises/L06_solution.md`](../exercises/L06_solution.md).

## 13. Lesson summary

- State maps resource addresses to real objects and records attributes, dependencies, `serial` and `lineage`.
- A plan compares the configuration, the state and refreshed reality.
- `state list`, `show` and `pull` inspect; `state mv` renames, `state rm` forgets without destroying, `state push` is for recovery only.
- Declarative `moved`, `removed` and `import` blocks are preferred to imperative state edits.
- State holds secrets in plain text; `sensitive` does not change that. Protect state with access control, encryption and no Git.
- OpenTofu can encrypt state and plans client-side (key provider, method, `state {}` block, `enforced`); Terraform cannot.
- `plan -refresh-only` and `apply -refresh-only` record drift without changing infrastructure; `terraform refresh` is deprecated.
- `-replace` supersedes `taint`; always run a plan after any state operation.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - the state section and the `terraform state` CLI pages.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - the state and plan encryption guide.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - state management tutorials.
