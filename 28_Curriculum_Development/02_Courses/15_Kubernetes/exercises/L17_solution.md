# C15-L17 Install platform add-ons with Helm: reference solution and marking notes

`labs/LAB17_Install_Platform_Add_Ons_With_Helm/solution.sh` performs the lab. The scripts passed `bash -n` but were **not run** against Docker or Helm during authoring.

## Reference answers

| Combination | Effective replicas | Reason |
|---|---|---|
| `-f a.yaml -f b.yaml` | 3 | later file wins |
| `-f b.yaml -f a.yaml` | 2 | later file wins |
| `-f a.yaml --set replicas=4` | 4 | `--set` is applied after files |

History after install, upgrade (with `values-prod.yaml`) and `rollback 1`: revision 1 superseded, 2 superseded, 3 deployed ("Rollback to 1"). `helm get values` after the rollback no longer shows the resource requests.

## Marking guide

| Criterion | Evidence |
|---|---|
| Pinned versions | `--version 3.14.0` and `--version v1.10.0` in the notes and commands |
| Layered values | upgrade passes both files; learner can explain why the base file is repeated |
| Predictions | Written before running; misses explained |
| Rollback understanding | revision 3 explained as new revision with revision 1's content; at least two things rollback cannot undo |
| OCI vs classic | difference stated (no repo add; version as tag; digest pinning) |
| Evaluation of RabbitMQ options | maintainer, release source (manifest, no official chart verified), images, RBAC, decision; Bitnami rejected with DEP-27 reason |

Mark down: unpinned installs, `--reuse-values` as the answer to lost values, deleting release Secrets, copying `-k`/insecure flags into non-lab contexts.
