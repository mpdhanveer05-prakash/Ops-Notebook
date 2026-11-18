# C15-LAB16: Brewbase in three environments with Kustomize

## Objective

Convert flat Brewbase manifests into a Kustomize base plus `dev`, `staging` and `prod` overlays (different replicas, image tags, resources, and a prod-only PodDisruptionBudget component), render them, deploy dev and prod to separate namespaces, and show that `kubectl diff -k` is empty after apply and that the overlays differ only where intended.

## Environment and cost

Free. Linux with Docker Engine and internet access; about 2 GB free RAM. Time: 75-90 minutes. Single-node kind cluster `c15-lab16`.

## Prerequisites

C15-L16 and C15-L08.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2 with its built-in Kustomize, `hashicorp/http-echo` 0.2.3 (base) and 1.0 (overlays).

> Authoring note: written without Docker or kubectl; **not run**. Only `bash -n` and YAML parsing were run; Kustomize rendering was not executed.

## What you will build

```text
kustomize/
  base/  components/pdb/  overlays/{dev,staging,prod}
dev -> brewbase-dev (1/1/1)   prod -> brewbase-prod (3/3/2 + PDB + LOG_LEVEL=warn)
```

## Steps

1. `chmod +x *.sh && ./setup.sh`; read `~/c15-lab16/plain/brewbase.yaml` (ConfigMap, three Deployments and Services).
2. Create `kustomize/base/` with one file per service and a `kustomization.yaml` (resources, `labels` with `includeSelectors: false`, a `configMapGenerator` named `brewbase-config` with `LOG_LEVEL=info`, `MENU_SIZE=small`). Render: `kubectl kustomize kustomize/base`.
3. Create `components/pdb/` (a `Component` with one PodDisruptionBudget selecting `app.kubernetes.io/part-of: brewbase`).
4. Create the three overlays as specified in the lesson assignment. Render each and read the output.
5. `diff <(kubectl kustomize kustomize/overlays/dev) <(kubectl kustomize kustomize/overlays/prod) > differences.txt`.
6. Create the namespaces `brewbase-dev` and `brewbase-prod`; run `kubectl diff -k` (expect exit 1), `kubectl apply -k`, then `kubectl diff -k` again (expect exit 0).
7. Change `LOG_LEVEL` in the prod generator, run `kubectl diff -k` and note the new ConfigMap name and the changed Deployments; apply and watch the rollout.
8. `./check.sh`. (`./solution.sh` builds the reference tree and does steps 4-6.)

## Validation

`./check.sh` checks: all three overlays render; replicas dev 1/1/1 and prod 3/3/2; prod image `hashicorp/http-echo:1.0`, dev on the base tag; Deployments Available in both namespaces; PDB in prod only; `LOG_LEVEL` warn in prod and info in dev; `kubectl diff -k` exits 0 for dev and prod; `differences.txt` exists.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `must build at directory: not a valid directory` | Wrong path or missing `kustomization.yaml` | Check the path and file name |
| `no matches for Id Deployment.v1.apps/orders-api` | Patch target does not exist in the set | Render the base and compare names |
| `field is immutable` on apply | Labels added to selectors | `includeSelectors: false` |
| `namespaces "brewbase-prod" not found` | `namespace:` does not create it | `kubectl create namespace` |
| `kubectl diff -k` non-empty after apply | A controller or webhook changes objects, or the apply failed | Read the diff lines |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Add an HPA component and enable it only in staging and prod.
2. Add a `debug` component that injects a sidecar into every Deployment by a patch with a `labelSelector` target.
3. Pipe `kubectl kustomize` into `kubeconform` (if installed) in a pre-commit script.
