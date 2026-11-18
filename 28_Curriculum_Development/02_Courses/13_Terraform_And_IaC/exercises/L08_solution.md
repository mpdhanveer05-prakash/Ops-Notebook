# C13-L08 Import, refactoring and drift: reference solution and marking notes

The reference code is `labs/LAB08_Break_The_Estate_Someone_Fixed_It_By_Hand/files/main_fixed.tf`; `solution.sh` installs it, applies and writes `decisions.md`. Authoring note: written without Terraform, OpenTofu or Docker available; not executed. The `docker_volume` import ID and the restart-policy drift behaviour are unverified here.

## Reference classification

| Difference | Class | Decision |
|---|---|---|
| Restart policy changed to always by hand | drift | revert (code states `restart = "no"`; apply restores it) |
| Container renamed from `app` to `web` | refactor | `moved` block |
| Legacy network block deleted from code | ownership change | `removed` block, `destroy = false` |
| Cache volume created by hand | unmanaged object | `import` block and matching resource |
| Stale lock (syllabus scenario) | process | not reproducible with the local backend; on a shared backend follow the C13-L07 runbook |

## Expected plan sequence

1. Broken: `Plan: 1 to add, 0 to change, 2 to destroy.` (container pair and legacy network).
2. After `moved`: container updated in place for the restart policy, legacy network still destroyed.
3. After `removed`: no destroy.
4. After `import` and resource block: `1 to import`, the restart-policy update, no destroy.
5. After apply: `No changes`, exit code 0.

## Drift script evidence

- Clean estate: prints `OK no drift`, exit 0.
- After `docker update --restart=always c13-lab08-web`: prints `DRIFT ...`, exit 2.
- With a deliberate syntax error in `main.tf`: prints `ERROR ...`, exit 1.

## Marking notes

| Criterion | Evidence |
|---|---|
| Classification before changes | table written first, every difference covered |
| Blocks, not CLI state commands | `moved`, `removed`, `import` in code; none of `state mv`, `state rm`, `terraform import` used |
| Nothing destroyed | same container and legacy network IDs; volume present |
| Clean plan | `plan -detailed-exitcode` exits 0 |
| Drift script | three exit codes demonstrated |
| Post-incident note | causes and one preventive process change for each manual change |

Common errors: deleting the legacy network resource without a `removed` block (destroys it); removing the `moved` block immediately after the first apply in a team setting; importing with the right ID but an incomplete resource block and applying the resulting update without reading it; automatic apply on drift.
