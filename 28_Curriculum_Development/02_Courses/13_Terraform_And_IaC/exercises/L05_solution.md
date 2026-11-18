# C13-L05 Diagnosing failed plans and applies: reference solution and marking notes

The lab's reference fixes are in `labs/LAB05_Break_The_Configuration_Six_Reasons_The_Plan_Fails/files/fixed/`, and `solution.sh` writes a model `notes.md`. Authoring note: written without Terraform or OpenTofu available; the faults and fixes are reasoned from the documentation and were not executed, and the exact error text of the lock-file fault may differ by version.

## Reference runbook

| Fault | Phase | Symptom (first words) | Cause | Fix |
|---|---|---|---|---|
| Cycle | plan (graph) | `Error: Cycle:` | each resource reads the other | remove the unnecessary reference |
| Unknown `for_each` keys | plan | `Invalid for_each argument ... cannot be determined until apply` | key derived from a generated value | literal keys, move unknown part into the value |
| Constraint conflict | init | `no available releases match the given constraints` | root and module constraints do not overlap | relax or update the module |
| Lock-file mismatch | init | `doesn't match any of the checksums previously recorded` | lock file from another platform | `providers lock -platform=...` for each platform, commit |
| Type error | validate / plan | `Invalid value for input variable ... a number is required` | value of the wrong type | correct the value |
| Half-applied run | apply | provisioner error; later plan `is tainted, so must be replaced` | failed create-time provisioner | fix the cause; apply replaces the tainted resource |

## Marking notes

| Criterion | Evidence |
|---|---|
| Faults reproduced | message before the fix, copied exactly |
| Phase named correctly | init / validate / plan / apply per table |
| Minimal fixes | no `-target`, no deleted state, lock file only regenerated for the lock-file fault |
| Evidence | clean `plan -detailed-exitcode` (exit 0) after the fix |
| Debug log | two real lines, no secrets, interpreted correctly (request made or not, status) |
| Runbook | six rows, one phase each |

Common errors: placing a cycle under validate without checking; loosening types to `any`; deleting `.terraform.lock.hcl` in the fix for every fault; claiming that `-target` fixed an unknown-key error permanently.
