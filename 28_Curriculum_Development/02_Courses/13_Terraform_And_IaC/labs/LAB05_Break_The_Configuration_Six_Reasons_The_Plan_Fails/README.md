# C13-LAB05 Break the configuration: six reasons the plan fails

> Lesson: [C13-L05 Diagnosing failed plans and applies](../../lessons/L05_Diagnosing_Failed_Plans_And_Applies.md) · Tier: `local-containers` (no Docker is actually needed) · Cost: free · About 60 to 90 minutes · Status: draft, not yet run end to end · Broken-start lab

## Objective

A repository has six jobs that fail. You get only the CI log. Find the cause of each failure, fix it, and write a short note per fault. Success: every job initialises, applies and then plans with no changes, with Terraform and with OpenTofu.

## Environment and cost

Ubuntu 24.04 with Terraform 1.16.x and/or OpenTofu 1.12.x and internet access to the provider registries (`hashicorp/random`, `hashicorp/local`). No Docker, no accounts, free.

## Prerequisites

C13-L02 to C13-L04 and sections 1 to 8 of C13-L05.

## Tools and versions

Terraform 1.16.7 and OpenTofu 1.12.12 are the pinned versions. Record yours. `TOOL=tofu` selects OpenTofu as the primary tool when both are installed.

## What you will build

```text
~/c13-lab05/
  ci.log                  the only evidence you start with
  f1_cycle/  f2_foreach/  f3_constraints/  f4_lockfile/  f5_types/  f6_partial/
  notes.md                YOU WRITE: sections "## F1" ... "## F6"
```

## Steps

1. `bash setup.sh` creates the folders, runs each job once and writes `ci.log`. Read `ci.log` first and, for each job, write down the error summary, the file and line, and your hypothesis before you open any `.tf` file.
2. Fix the faults one at a time. Expected causes (do not look at the solution before trying):
   - **F1** the error is `Cycle:` followed by resource addresses. Find which reference is unnecessary.
   - **F2** `for_each` keys cannot be determined until apply. Which value is unknown at plan time?
   - **F3** `init` reports no provider release matching two constraints. Who asks for what?
   - **F4** `init` reports that the downloaded package does not match the lock file. Why would a lock file differ between machines, and how do you record several platforms?
   - **F5** an input variable value has the wrong type. Which element?
   - **F6** an apply stopped half way. Read `terraform state list` and `terraform plan`: what is tainted, and what was never created?
3. Use the debugging tools where they help. For example in F6: `terraform state list`, `terraform show`, then `TF_LOG=DEBUG TF_LOG_PATH=./tf.log terraform plan` and look at the end of `tf.log`.
4. For F4, after fixing run `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=windows_amd64` and look at the number of `h1:` lines.
5. Write `notes.md` with one section per fault: symptom, cause, fix, why the fix is safe (about 25 words each is enough).
6. Run `bash check.sh`.

## Validation

```bash
bash check.sh
```

Right after `setup.sh` it fails (that proves the faults exist). After your fixes (or `bash solution.sh`) it passes: every folder initialises, applies and plans clean with the primary tool; the lock file in F4 has checksums for several platforms; nothing is tainted in F6; the other installed tool passes on fresh copies; `notes.md` has six sections. Output is `PASS ...` / `FAIL ...`, with a non-zero exit code on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| F6 plan says the resource "is tainted, so must be replaced" | A failed provisioner marks the resource tainted | Fix the command, then a normal apply replaces it; `-replace=ADDR` does the same on demand |
| After fixing F3 `init` still complains | Stale module or provider cache | Delete `.terraform/` in that folder and run `init` again |
| `check.sh` says a fresh copy fails with the other tool | A construct that only one tool accepts, or a lock file written by the other tool | Keep configurations portable; do not copy the other tool's `.terraform` or lock file |
| `Error: Failed to query available provider packages` | No network | Check connectivity or proxy |

## Cleanup

```bash
bash cleanup.sh
```

Destroys what was applied and deletes `~/c13-lab05`.

## Stretch goals

- Reproduce F2 on purpose with `-target` as a temporary workaround: `terraform apply -target=random_id.suffix` then a normal apply. Write why this is a workaround, not a fix.
- Add a seventh fault of your own for a classmate.
