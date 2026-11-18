# C15-LAB18: Write the Brewbase Helm chart

## Objective

Build a Helm chart for Brewbase (web, two APIs, worker, ConfigMap, Secret reference, optional HPA and Gateway route) with a values schema, a pre-upgrade migration hook and a `helm test`; lint it; publish it to a local OCI registry; install it in two namespaces with different values.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 3 GB free RAM. Time: 120-150 minutes. Single-node kind cluster `c15-lab18` and a registry container on `127.0.0.1:5001` (plain HTTP, lab only).

## Prerequisites

C15-L18, C15-L17.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2, `registry:2`, `hashicorp/http-echo:1.0`, `busybox:1.37`. Optional: chart-testing (`ct`, v3.15.0, needs `yamllint` and `yamale`) and `kubeconform` v0.8.0.

> Authoring note: written without Docker or Helm; **not run**. The Go templates were checked by reading only: `helm lint` and `helm template` were not executed. Expect to fix small template errors on first run and tell the maintainers.

## What you will build

```text
brewbase/ (chart 0.1.0) -> helm package -> oci://localhost:5001/charts/brewbase -> release in brewbase-dev (values-dev) and brewbase-prod (values-prod)
```

## Steps

1. `chmod +x *.sh && ./setup.sh` creates the cluster, registry, namespaces with a `brewbase-db` Secret and `values-dev.yaml`/`values-prod.yaml`.
2. Create `~/c15-lab18/brewbase/`: `Chart.yaml` (v2, 0.1.0), `values.yaml`, `templates/_helpers.tpl` (name, fullname, labels, **separate selector labels**).
3. Add templates: ConfigMap; a `range` over `.Values.services` for Deployments and Services; HPA and HTTPRoute guarded by `enabled`; the migration hook Job; `templates/tests/test-connection.yaml`; `NOTES.txt`.
4. Add `values.schema.json` with `additionalProperties: false`.
5. `helm lint --strict` with each values file; `helm template` and read the output; try the two failing `--set` examples from the lesson.
6. `helm package brewbase` then `helm push brewbase-0.1.0.tgz oci://localhost:5001/charts --plain-http`.
7. Install from OCI into `brewbase-dev` and `brewbase-prod` with the matching values; `helm test` in both.
8. Write `CHANGELOG.md` and run `./check.sh`. (`./solution.sh` installs the reference chart and does steps 4-7.)

## Validation

`./check.sh`: `helm lint --strict` passes with both values files (and `ct lint` if installed, otherwise it prints SKIP); the schema rejects a wrong type and an unknown key; selectors contain no version or chart label; the registry lists `0.1.0`; both releases deployed; `helm test` passes in both; prod has more orders-api replicas than dev; `CHANGELOG.md` exists.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `helm push` fails with HTTPS error | Missing `--plain-http` | Add it (local registry only) |
| `CreateContainerConfigError` | Secret `brewbase-db` missing in the namespace | `setup.sh` creates it; check `kubectl -n <ns> get secret` |
| `field is immutable` on upgrade | Selector labels changed | Keep selector helper constant |
| `nil pointer evaluating interface {}` | Missing value key | Add to `values.yaml` or guard with `with` |
| `values don't meet the specifications of the schema` | Schema violation | Read the property path |
| Registry connection refused | Container not running | `docker start c15-lab18-registry` |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned` (also removes the registry container).

## Stretch goals

1. Add a `valkey` dependency with a `condition` and a `valkey.enabled` value.
2. Write a small library chart that provides the labels helper and use it from Brewbase.
3. Run `ct install` against a kind cluster in CI with a `ci/test-values.yaml`.
