# C13-LAB08 Break the estate: someone fixed it by hand

> Lesson: [C13-L08 Import, refactoring and drift](../../lessons/L08_Import_Refactoring_And_Drift.md) · Tier: `local-containers` · Cost: free · About 90 to 120 minutes · Status: draft, not yet run end to end · Broken-start lab

## Objective

A teammate "tidied up" and "fixed things by hand". Detect and classify every difference between the code, the state and the real estate, then import, move, remove or revert as appropriate, and document each decision. Success: the plan shows no changes, **nothing was destroyed**, and the decisions are written down.

## Environment and cost

Ubuntu 24.04 with Docker Engine, `jq` and Terraform 1.16.x or OpenTofu 1.12.x. Free; the public image `nginx:1.27-alpine` only.

## Prerequisites

C13-L06, C13-L07 and sections 1 to 8 of C13-L08.

## Tools and versions

Terraform 1.16.7 or OpenTofu 1.12.12, `kreuzwerker/docker ~> 4.0`, `jq`. Record versions. `TOOL=tofu` selects OpenTofu.

## The situation

`bash setup.sh` builds a small estate with version 1 of the code (a network, a legacy network, an nginx container), then injects four faults:

1. The container's restart policy was changed on the host (`docker update`).
2. A cache volume was created by hand and is not in the code.
3. The container resource was renamed in the code without a `moved` block.
4. The legacy network block was deleted from the code, but the network is still in state and in use by another team.

You are **not told which is which**. The rules: no resource may be destroyed; the web container and the legacy network must keep their IDs.

## Steps

1. `cd ~/c13-lab08/env && terraform plan`. Read it as a diagnostic, not a to-do list. Write down every line that says `will be destroyed`, `will be created` or `has changed outside of Terraform`.
2. See the drift on its own: `terraform plan -refresh-only`. Which objects changed outside the tool?
3. Classify each difference as **drift**, **refactor**, **ownership change** or **unmanaged object**, and choose an action: revert, adopt (update the code), move, remove from management, or import.
4. Implement with code blocks rather than state commands where possible:
   - `moved { from = ... to = ... }` for the rename;
   - `removed { from = ... lifecycle { destroy = false } }` for the legacy network;
   - an `import { to = ... id = ... }` block plus a `resource` block (or `terraform plan -generate-config-out=generated.tf` and tidy the result) for the volume (the import ID of a Docker volume is its name);
   - for the restart policy decide: revert (state `restart = "no"` in code and let apply restore it) or adopt (set `restart = "always"`).
5. Plan again until it shows only the changes you intend, then apply. Then `terraform plan -detailed-exitcode; echo $?` must print `0`.
6. Run the scheduled drift check: `TOOL_BIN=terraform ~/c13-lab08/drift_check.sh`. It exits 0 when clean, 2 on drift, 1 on error.
7. Write `~/c13-lab08/decisions.md`: a table of difference, class, decision and reason, plus one sentence on how a stale lock would be handled on a shared backend (C13-L07).

## Validation

```bash
bash check.sh
```

Right after `setup.sh` it fails. After your fixes (or `bash solution.sh`) it passes: clean plan; `docker_container.web` tracked and `docker_container.app` gone from state; the volume adopted; the legacy network no longer managed but still present with the same ID; the web container not recreated; the restart policy back to its declared value; `drift_check.sh` exits 0; `decisions.md` mentions both revert and adopt/import. Output is `PASS ...` / `FAIL ...`; non-zero exit on failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Error: Cannot import non-existent remote object` | Wrong import ID | For `docker_volume` use the volume name |
| Plan still wants to replace the container after `moved` | The resource arguments differ, not only the address | Compare the plan's `forces replacement` line with the real container |
| `removed` block error about a resource still present | The resource block still exists in code | Delete the resource block, keep only the `removed` block |
| Plan after import shows an update to the volume | Imported attributes differ from the code | Adjust the code (adopt) or accept the update (revert) deliberately |
| `import` / `moved` blocks not recognised | Tool too old | Use Terraform 1.5+ for import, 1.7+ for removed, or a current OpenTofu |

## Cleanup

```bash
bash cleanup.sh
```

Destroys what is managed, removes the unmanaged legacy network and cache volume and deletes `~/c13-lab08`. Verify with `docker ps -a --filter name=c13-lab08-` and `docker network ls | grep c13-lab08` (both empty).

## Stretch goals

- Instead of reverting the restart policy, adopt it with `lifecycle { ignore_changes = [restart] }` and explain when that is the right choice.
- Rewrite the volume import with `-generate-config-out` and compare the generated block with your hand-written one.
- Turn `drift_check.sh` into a scheduled GitHub Actions job (C13-L16 shows the pattern).
