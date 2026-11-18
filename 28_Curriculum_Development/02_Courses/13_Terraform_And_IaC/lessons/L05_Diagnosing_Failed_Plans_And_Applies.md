---
id: C13-L05
course: C13
module: C13-M2
title: Diagnosing failed plans and applies
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C13-L04]
environment: local-containers
cost: "Free. Only provider downloads; no Docker or accounts needed for the lab."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Terraform 1.16.7 or OpenTofu 1.12.12", "provider hashicorp/random ~> 3.5", "provider hashicorp/local ~> 2.5"]
diagrams: []
labs: [C13-LAB05]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Diagnosing failed plans and applies

## 1. Lesson introduction

The Friday pipeline is red. The log has forty lines of red text and the engineer on call has never seen this repository. The skill that separates people who "use Terraform" from people who can be trusted with it is not writing configurations; it is reading what the tool says when it refuses to continue, working out *which layer* failed, and fixing that layer without making things worse.

This lesson is organised around failure. You learn to read an error message as a structure (summary, file, line, address, detail), and the six families of failure you will meet most: dependency cycles, values unknown until apply, conflicting version constraints, lock-file checksum problems, type errors, and applies that stopped half way. You also learn to turn up the logging to separate your configuration's mistakes from the provider's and the platform's, and how to recover when an apply was interrupted.

**The problem this lesson solves:** shortening the time from a red pipeline to a correct fix, and avoiding the panic moves (deleting state, `-target` everywhere, forcing) that turn a failed run into an incident.

## 2. Prerequisites

- [C13-L04](L04_Variables_Outputs_Locals_And_Expressions.md): variables, types, `for_each` and unknown values.
- [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md): the dependency graph.
- [C13-L02](L02_First_Configuration_With_Terraform_And_OpenTofu.md): lock file and provider constraints.

**Self-check:**

1. What does `(known after apply)` mean? (The value does not exist until the real object is created.)
2. What does `~> 3.5` allow? (3.5 and later 3.x, never 4.0.)
3. Which file records the exact provider versions and checksums? (`.terraform.lock.hcl`.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose dependency cycles, unknown values in `for_each` and `count`, and type errors from error messages and the graph.
2. Resolve provider version-constraint conflicts and lock-file platform mismatches.
3. Use `TF_LOG` and provider debug logs to separate configuration errors from provider or API errors.
4. Recover from a partially applied run and explain what the state then contains.

## 4. Conceptual explanation

### 4.1 Anatomy of an error message

Terraform and OpenTofu errors have the same parts:

```text
Error: Invalid for_each argument

  on main.tf line 19, in resource "local_file" "cfg":
  19:   for_each = toset(["orders-${random_id.suffix.hex}", ...])
    ├────────────────
    │ random_id.suffix.hex is a string, known only after apply

The "for_each" map includes keys derived from resource attributes that
cannot be determined until apply...
```

- **Summary** (`Invalid for_each argument`): the category.
- **Location**: file, line and the address of the block (`resource "local_file" "cfg"`).
- **Code excerpt and values**: the offending line, and often the values involved.
- **Detail**: an explanation and usually a hint.

Read from the top and fix the **first** error; later errors are often consequences. A warning is not an error, but a warning that repeats in every run is a defect report.

### 4.2 Which layer failed?

Ask the same question in order. (1) **Language layer**: syntax, types, references, validation; fails at `validate` or very early in `plan`, before any API call. (2) **Graph layer**: cycles, unknown `for_each` keys; fails at `plan`. (3) **Provider installation layer**: constraints, lock file, network; fails at `init`. (4) **Provider/API layer**: the platform rejects a request, quota, rate limit, permission; fails at `plan` (during refresh) or `apply`. (5) **State layer**: lock held, state mismatch (C13-L06, C13-L07). The location and the first words of the message usually tell you the layer.

### 4.3 Dependency cycles

A **cycle** means A needs B and B needs A, directly or through others, so there is no valid order. The message begins `Error: Cycle:` and lists the addresses involved. Fix by finding the reference that is not truly needed. Common causes: two resources that each read the other's attribute (security groups that list each other as the source); an output or a local that refers back; a `depends_on` that closes a loop. Solutions: remove one direction, move the shared value into a third resource or a variable, or split a resource so that the rule that points back is separate (a security group *rule* resource instead of an inline rule). `terraform graph` can draw the loop.

### 4.4 Values unknown until apply in `for_each` and `count`

`for_each` and `count` decide *how many* instances exist, so their input must be known at plan time (see C13-L04, section 5.1). The error is `Invalid for_each argument` or `Invalid count argument`, with a sentence saying the value "cannot be determined until apply". Typical causes: a key built from a generated ID or random value; a list produced by a data source that depends on a resource not yet created; a resource attribute used as a key.

Fixes, best first: (1) use keys from variables or literals and move the unknown part into values; (2) restructure so the unknown resource is created in a separate configuration or earlier run and read back as a data source; (3) as a **temporary workaround**, create the dependency first with `-target`: `terraform apply -target=random_id.suffix`, then a normal apply. `-target` bypasses the graph and is documented as for exceptional situations; do not leave it in a pipeline.

### 4.5 Type errors

`Invalid value for input variable` names the variable, the declaration site and the element that does not fit (for example `element 1: a number is required`). The language converts where it can (`"8080"` to 8080) and fails where it cannot (`"http"`). Also common: `Inconsistent conditional result types` (the two branches of `? :` have different types), `Unsupported attribute` (object has no such attribute) and `Invalid index`. Read the declared type, then the supplied value; the console (`terraform console -var-file=...`) shows what the tool actually received.

### 4.6 Provider version constraints and conflicts

Every module, including the root, may state constraints for each provider. `init` must find **one** version that satisfies **all** of them. If the root says `~> 3.5` and a module says `< 3.0`, no version qualifies and `init` fails with a message that no available releases match the given constraints and lists both. The remedy is rarely to lower the root; it is to update or fork the old module, or to relax its constraint after checking that it works. Constraint operators: `=`, `!=`, `>`, `>=`, `<`, `<=`, `~>`. Reusable modules should state minimum versions (`>= 3.0`) and leave upper bounds to the root configuration, which owns the lock file. Constraints on the tool itself use `required_version`.

### 4.7 Lock-file platform mismatches

The lock file records, for each provider, checksums of the provider package. Hashes come in two kinds: **`h1:`** hashes of the *contents* of a package for a specific platform, and **`zh:`** hashes of the *zip archive* as published. If a lock file is generated on a Mac (`darwin_arm64`) it contains the `h1:` for that platform and the `zh:` list for the published archives. On a Linux CI runner (`linux_amd64`) the tool downloads the Linux package and may find no matching `h1:`; depending on the tool's checks it either accepts it through the `zh:` archive hashes or fails with a message that the package does not match the checksums previously recorded in the dependency lock file. The fix for teams that use more than one OS is to record all platforms once:

```bash
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64
```

OpenTofu has the same command (`tofu providers lock`). Commit the result. Never "fix" the error by deleting the lock file in CI: that defeats its purpose. If a checksum mismatch appears for a platform you already recorded, treat it as a possible supply-chain problem and investigate before accepting new hashes. Recent OpenTofu versions also add checksums for global plugin caches and local mirrors to the lock file on `init`, so `providers lock` is needed less often (check your version's release notes).

### 4.8 Logging: TF_LOG and friends

Set `TF_LOG` to `TRACE`, `DEBUG`, `INFO`, `WARN` or `ERROR` to log the tool's internal activity to standard error, and `TF_LOG_PATH` to write it to a file. `TF_LOG_CORE` and `TF_LOG_PROVIDER` set the level separately for the engine and the providers. For example `TF_LOG_PROVIDER=DEBUG TF_LOG_PATH=./tf.log terraform apply` records the provider's activity without flooding you with engine detail. Logs are large and may contain secrets (tokens, request bodies); never post one without reading and redacting it. Use them to answer a single question: **did the request leave my machine, and what did the platform answer?** If the log shows an HTTP 4xx or 5xx response, the problem is permission, quota or the platform. If no request was made, the problem is in your configuration or the provider's own validation.

### 4.9 API errors versus configuration errors; rate limits and timeouts

Configuration errors are deterministic: they fail the same way every time, at the same line. API errors depend on the world: `AccessDenied`, `QuotaExceeded`, `AlreadyExists`, `ResourceInUse`, `429 Too Many Requests`. Rate limits are best treated by lowering `-parallelism` and, when the provider supports it, its retry settings. Many resources accept a `timeouts` block for create and delete times; a timeout does not necessarily mean the object failed, only that the tool stopped waiting, so check the platform before re-running.

### 4.10 Partial applies, tainted resources and `-replace`

An **apply** is not atomic. If the tool creates resource A and then resource B fails, A exists and is saved in state, B does not, and everything that depends on B was never started. State is written as the run progresses, so after a failure it contains the successfully created objects. The next `plan` proposes only the missing work.

A resource whose create-time provisioner fails is created but **tainted**: marked as "must be replaced on the next apply". The plan then reads `# terraform_data.bootstrap is tainted, so must be replaced`. To force the replacement of any healthy resource, use `-replace`: `terraform apply -replace='docker_container.svc["db"]'`. The old `terraform taint` command does the same by editing state and is deprecated in favour of `-replace`, which shows its effect in the plan before anything changes (C13-L06).

If the process itself was killed (Ctrl-C twice, a crashed runner), a state lock may remain (C13-L07) and objects may exist that the state does not know about. Check the real platform; import what exists (C13-L08) or delete it, then plan again.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Cycle | Resources that depend on each other; no valid order | A long dependency chain |
| Unknown value | A value not available until apply, shown as `(known after apply)` | `null` |
| Constraint | A rule for acceptable versions | The installed version |
| `h1:` / `zh:` hash | Package-contents hash for one platform / archive hash | Each other |
| `TF_LOG` | Environment variable that turns on debug logging | Application logs |
| Partial apply | An apply that stopped after some changes were made | A rolled-back apply (there is no rollback) |
| Tainted | Marked for replacement on the next apply | Failed |
| `-target` | Restricts a run to some resources | A fix |

## 5. Architecture and working principles

A run passes through ordered phases, and each phase can fail in its own way. Knowing the phase tells you where to look.

1. **init**: read `required_providers` and module sources, pick provider versions that satisfy every constraint, download, verify against the lock file. Failures: constraints, network, checksums, module sources.
2. **Configuration load and validate**: parse all `.tf` files, check syntax, types, references, variable validation. Failures: syntax, type, `Unsupported argument`, validation messages. No API calls yet.
3. **Graph build and plan**: expand `count`/`for_each`, build the dependency graph, refresh real objects through the providers, compute differences. Failures: cycles, unknown `for_each` keys, preconditions, provider errors during refresh (credentials, permissions).
4. **Apply**: walk the graph in order, parallel where possible, calling the provider's create, update and delete operations and saving state as it goes. Failures: API errors, quota, provisioners, timeouts. A failure here leaves a partially applied world.

When a run stops, the tool prints the first error and then lets in-flight operations finish; independent branches may continue to completion, which is why a failed apply can create several things before stopping.

### 5.1 What state contains after a partial apply

State records each resource instance that the provider reported as created, with its attributes. For a resource whose creation *partly* succeeded (the object exists but a provisioner failed), the state records it with a `tainted` status. For a resource whose creation failed before the object existed, state has no entry. For resources never started because a dependency failed, state has nothing. Therefore `terraform state list` after a failure shows exactly what the tool believes it owns, and the next plan is "the difference between the configuration and that".

### 5.2 Why `-target` is dangerous

`-target=ADDR` restricts the run to a resource and what it depends on. It skips everything else, including resources whose configuration changed, so state and code drift. Both tools print a warning when you use it. Use it to get past an "unknown at plan time" error once, or to repair one broken object in an emergency; follow it at once with a normal full `plan` and `apply`.

### 5.3 How the log levels help

At `INFO` the log shows the phases; at `DEBUG` it shows provider requests and responses in readable form; at `TRACE` it shows everything including large payloads. A practical routine is to start with `TF_LOG_PROVIDER=DEBUG`, redirect to a file with `TF_LOG_PATH`, reproduce, then search the file for `ERROR`, for HTTP status codes and for the last request before the failure.

## 6. Real-world engineering examples

**Example 1: the checksum error that only the Linux runner saw.** Every developer on a team uses macOS; the pipeline runs on Linux. The lock file committed by the first developer contains hashes for the Mac package. In CI `init` fails on a checksum mismatch. A new engineer "fixes" it by deleting the lock file in the pipeline script, and the pipeline goes green with unpinned providers. A senior engineer reverts that, runs `providers lock` for the three platforms the team uses, commits the result and adds a CI check that the lock file contains `linux_amd64`.

**Example 2: the 429 that looked like a bug.** A configuration that creates sixty similar resources fails on some runs with `429 Too Many Requests`. Debug logs show the platform throttling a burst of create calls. The team lowers `-parallelism` to 5 in the pipeline and the failures stop; the code was never wrong.

**Example 3: the half-built environment.** An apply that creates a network, a VM and a DNS record dies at the VM because of a quota. The network exists and is in state. The engineer does not delete state or re-run blindly: they request the quota increase, run `plan` (which shows the VM and DNS record to be added and nothing else) and apply. The incident takes minutes because the tool kept honest records. (Illustrative scenarios.)

## 7. Technical demonstration

The six faults of LAB05 each have a typical message. Reproduce them in a scratch folder with the lab files, or read them here as a field guide. Shapes are abridged; exact text varies by version and tool.

### 7.1 Cycle

```text
Error: Cycle: terraform_data.api, terraform_data.db
```

Open both blocks: `api.input` reads `db.output` and `db.input` reads `api.output`. Decide which dependency is real (the API needs the database address) and remove the other.

### 7.2 Unknown `for_each` keys

```text
Error: Invalid for_each argument

  on main.tf line 19, in resource "local_file" "cfg":
  19:   for_each = toset(["orders-${random_id.suffix.hex}", "inventory-${random_id.suffix.hex}"])

The "for_each" set includes values derived from resource attributes that
cannot be determined until apply, and so Terraform cannot determine the full
set of keys that will identify the instances of this resource.
```

The `random_id` attribute exists only after apply. Move it to a value: `for_each = toset(["orders", "inventory"])` and `filename = ".../${each.key}-${random_id.suffix.hex}.conf"`.

### 7.3 Provider constraint conflict

```text
Error: Failed to query available provider packages

Could not retrieve the list of available versions for provider hashicorp/random:
no available releases match the given constraints < 3.0, ~> 3.5
```

Two constraints, one in `main.tf` and one in `modules/legacy`. The version printed for a single provider helps; `terraform providers` prints the tree of which module requires what:

```bash
terraform providers
```

```text
Providers required by configuration:
.
├── provider[registry.terraform.io/hashicorp/random] ~> 3.5
└── module.legacy
    └── provider[registry.terraform.io/hashicorp/random] < 3.0
```

### 7.4 Lock-file mismatch

```text
Error: Failed to install provider

Error while installing hashicorp/random v3.9.1: the local package for
registry.terraform.io/hashicorp/random 3.9.1 doesn't match any of the
checksums previously recorded in the dependency lock file...
```

Check which platform the lock file lists: `grep -c 'h1:' .terraform.lock.hcl`. Fix: `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64`. In the lab the file holds invented checksums, so you first delete it and run `init` again.

### 7.5 Type error

```text
Error: Invalid value for input variable

  on terraform.tfvars line 1:
   1: ports = [8080, "http"]

The given value is not suitable for var.ports declared at main.tf:1,1-17:
element 1: a number is required.
```

Fix the value (`8443`), not the type: the type documents the contract.

### 7.6 The half-applied run

```text
local_file.marker: Creation complete after 0s
terraform_data.bootstrap: Provisioning with 'local-exec'...
Error: local-exec provisioner error ... exit status 1
```

```bash
terraform state list
terraform plan
```

```text
local_file.marker
terraform_data.bootstrap (tainted)

  # terraform_data.bootstrap is tainted, so must be replaced
-/+ resource "terraform_data" "bootstrap" { ... }
  # local_file.after will be created
Plan: 2 to add, 0 to change, 1 to destroy.
```

(`state list` marks the tainted resource in some versions; `terraform show` always does.) The state holds what exists; `local_file.after` never started. Fix the command so that it can succeed, then a normal `apply` replaces the tainted resource and creates the rest. Using `-replace` on a healthy resource looks the same in the plan but starts from a clean state.

### 7.7 Turning on the provider log

```bash
TF_LOG_PROVIDER=DEBUG TF_LOG_PATH=./tf.log terraform plan
grep -n -i 'error\|status' tf.log | tail -20
```

For local providers there is no HTTP, so the log shows provider-side validation; with a cloud provider you would see request and response lines. Delete `tf.log` afterwards: it can contain sensitive values.

## 8. Hands-on lab

**Lab C13-LAB05: Break the configuration, six reasons the plan fails.** You get only the CI log. Fix six jobs and write a note per fault. Full instructions and the `check.sh` validator (which fails after setup and passes after your fixes) are in [`labs/LAB05_Break_The_Configuration_Six_Reasons_The_Plan_Fails/`](../labs/LAB05_Break_The_Configuration_Six_Reasons_The_Plan_Fails/README.md).

- **Objective:** diagnose and fix a cycle, unknown `for_each` keys, a constraint conflict, a lock-file checksum problem, a type error and a half-applied run.
- **Environment and cost:** local files and provider downloads only; free.
- **Tools:** Terraform 1.16.7 and/or OpenTofu 1.12.12.
- **Validation:** `bash check.sh`: every folder applies and plans clean; other tool passes on fresh copies; notes present.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

- **Fixing the last error first.** Start at the top; later errors are often consequences.
- **Deleting the lock file or `.terraform` as a first reaction.** `.terraform` is a cache and is safe to delete; the lock file is a record and should be corrected deliberately.
- **Deleting state to "start again".** The real objects remain, and the next apply tries to create them again. See C13-L06 and C13-L08 for what to do instead.
- **Using `-target` as a habit.** It hides drift (section 5.2).
- **Re-running an apply that timed out without checking the platform.** The object may exist.
- **Reading a log without redacting it before sharing.** Tokens and passwords may be in it.
- **Treating a 4xx from the platform as a Terraform bug.** It means the platform refused; read the error body for the reason.
- **Fixing a type error by loosening the type to `any`.** That moves the failure to apply time.

**Debugging procedure (the order to use).** (1) Copy the first error and its location. (2) Name the phase and layer (section 5). (3) Reproduce with the smallest command: `init`, then `validate`, then `plan`. (4) For API or provider errors, set `TF_LOG_PROVIDER=DEBUG TF_LOG_PATH=...` and find the last request and response. (5) Make the smallest change; re-run. (6) Record the cause and fix in the pull request: the next engineer will meet it again.

## 10. Best practices

- **Commit the lock file with all platforms** the team and CI use (`providers lock -platform=...`) and add a CI check.
- **Keep module provider constraints as minimums** (`>= x`); let the root pin an upper bound.
- **Run `terraform fmt -check`, `validate` and `plan` on every pull request** so faults surface before merge.
- **Give each error a home in a runbook:** cycle, unknown keys, constraint conflict, checksum mismatch, API rate limit, stale lock.
- **Lower `-parallelism`** for rate-limited platforms instead of adding sleeps.
- **Do not use `-target` in pipelines,** and never leave workarounds undocumented.
- **After a failed apply, run a plan** before any manual step; the plan is the honest list of what is left.
- **Save logs from failed pipeline runs** (with secrets redacted) so that a second engineer can read them.

## 11. Knowledge check

Answers and explanations are in [`exercises/L05_answers.md`](../exercises/L05_answers.md).

1. (Multiple choice) Which message points to a dependency cycle? a) `Error: Cycle: a.x, b.y`; b) `Error: Invalid count argument`; c) `Error: Failed to query available provider packages`; d) `Error: Saved plan is stale`.
2. (Multiple choice) Why does `for_each = toset([random_id.s.hex])` fail at plan time? a) `toset` is not allowed; b) the key is unknown until apply, so the number of instances cannot be decided; c) `random_id` has no `hex`; d) sets cannot hold strings.
3. (Scenario) The root requires `hashicorp/aws ~> 5.0` and a vendored module requires `aws < 4.0`. Describe the error and give two ways forward, saying which you prefer.
4. (Conceptual) Explain `h1:` and `zh:` hashes and why a lock file made on macOS can fail on a Linux runner. What command and what flags fix it?
5. (Scenario) `terraform apply` creates a network and then fails on a VM because of a quota. What does state contain, what will the next plan show, and why must you not delete state?
6. (Practical) Write the command that enables provider-level debug logging to a file called `apply.log`, and name two things you would search for.
7. (Multiple choice) A resource shows `is tainted, so must be replaced`. What most likely happened? a) A create-time provisioner failed; b) The resource was deleted by hand; c) The lock file is stale; d) The variable type was wrong.
8. (Scenario) A pipeline fails with `429 Too Many Requests` once in four runs. Is this a configuration error? What do you change first?
9. (Conceptual) Give two reasons `-target` should not appear in a pipeline, and one situation where it is a reasonable emergency tool.
10. (Practical) Which command replaces the container instance with key `db` in a `for_each` resource `docker_container.svc` on the next apply, and why is it preferred to `taint`?

## 12. Practical assignment

**Context.** The platform team keeps a "known failures" runbook. You will add three entries by reproducing faults on your own.

**Requirements.**

1. Reproduce a fresh instance of three of the six fault types from this lesson in a new folder using different resources from the lab (for example a cycle between `local_file` resources, an unknown-key `for_each` built from `random_pet`, and a type error in a `map(number)` variable).
2. For each, record: the exact first error message, the phase it came from, the minimal fix, and the evidence that the fix works (the plan or apply output).
3. For one of them, capture a provider debug log with `TF_LOG_PROVIDER=DEBUG` and quote two relevant lines (redact anything sensitive).
4. Write a one-page `RUNBOOK.md` with a table of symptom, phase, cause and fix for all six fault types.

**Acceptance criteria (testable).**

- Three folders each fail in `init`, `validate` or `plan` as described before the fix, and pass `init`, `apply` and a clean `plan -detailed-exitcode` after it.
- `RUNBOOK.md` has six rows and correctly names the phase (init, validate, plan or apply) for each fault.
- The log excerpt comes from a real run and contains no secrets.
- Neither `-target` nor deleting the lock file or state is used as a fix.

Hints are in [`exercises/L05_hints.md`](../exercises/L05_hints.md); the reference solution and marking notes are in [`exercises/L05_solution.md`](../exercises/L05_solution.md).

## 13. Lesson summary

- Read errors as summary, location, excerpt and detail; fix the first error first.
- Identify the layer: language, graph, provider installation, provider/API, state.
- A cycle means no valid order; remove or relocate one reference.
- `for_each` and `count` need plan-time-known input; move unknown parts into values or split the work, and use `-target` only as a one-off workaround.
- `init` needs one provider version satisfying all constraints; modules should state minimums.
- Lock files hold `h1:` (per platform) and `zh:` (archive) hashes; use `providers lock -platform=...` for multi-OS teams and commit the result.
- `TF_LOG`, `TF_LOG_PROVIDER` and `TF_LOG_PATH` show what the provider did; logs may contain secrets.
- Applies are not atomic: state holds what was created; tainted resources are replaced on the next apply; `-replace` replaces on demand and has superseded `taint`.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs - debugging, dependency lock file and CLI reference.
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/ - CLI reference including `providers lock` and the lock-file behaviour of your version.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials - includes a troubleshooting track.
