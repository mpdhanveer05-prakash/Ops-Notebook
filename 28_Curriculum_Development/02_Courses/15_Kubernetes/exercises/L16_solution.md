# C15-L16 Brewbase in three environments: reference solution and marking notes

`labs/LAB16_Brewbase_In_Three_Environments_With_Kustomize/solution.sh` copies the reference tree from `files/solution/kustomize/`, renders every overlay, deploys dev and prod and records the differences. The scripts passed `bash -n` and the YAML parses, but Kustomize rendering was **not run** during authoring.

## Reference structure

```text
kustomize/base/{web,orders-api,inventory-api}.yaml + kustomization.yaml (labels, configMapGenerator)
kustomize/components/pdb/{kustomization.yaml (Component), pdb.yaml}
kustomize/overlays/dev      namespace brewbase-dev
kustomize/overlays/staging  namespace brewbase-staging, replicas 2, image tag 1.0
kustomize/overlays/prod     namespace brewbase-prod, replicas 3/3/2, tag 1.0, generator merge LOG_LEVEL=warn,
                            strategic merge (requests/limits on orders-api), JSON 6902 (arg 1), component pdb
```

## Marking guide

| Criterion | Evidence |
|---|---|
| Base valid alone | `kubectl apply -k base --dry-run=server` works; no environment-specific values in it |
| Transformers used | `namespace`, `images`, `replicas`, `labels` with `includeSelectors: false` |
| Generators | `configMapGenerator` in the base and `behavior: merge` in prod; the hashed name visible in the render |
| Both patch kinds | A strategic merge by container name and a JSON 6902 with a `target`, each justified |
| Component | PDB only in prod, listed under `components:` |
| Verification | `kubectl diff -k` exit 1 before apply and 0 after; `differences.txt` lists only intended differences with a note for each |

Mark down: copied manifests per environment, `commonLabels`, real secrets in a `secretGenerator`, JSON 6902 patches where strategic merge suffices, overlays that include other overlays without justification, and "diff is empty" claims without the command output.
