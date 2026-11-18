# C15-LAB32: A BrewbaseShop custom resource and its controller

## Objective

Define a `BrewbaseShop` CRD with CEL validation, a status subresource and printer columns, then build a Kubebuilder controller that turns each shop into a ConfigMap, Deployment and Service, reports status, and cleans up through garbage collection.

## Environment and cost

Free. Linux with Docker Engine, `kind`, `kubectl`, `make` and **Go** (current stable; Ubuntu 24.04 CI runners include it). About 4 GB RAM; internet access for Go modules. Time: 90 to 120 minutes. **Without Go:** do steps 1 to 4 only (CRD, validation, explain) and read the controller code (step 9).

## Prerequisites

Lesson C15-L32; Go basics help ([C08-L13](../../../08_Go/lessons/)).

## Tools and versions

kind v0.33.0 with `kindest/node:v1.37.0`; Kubebuilder v4.16.0 (downloaded by `setup.sh` into `.work/bin`); `nginxinc/nginx-unprivileged:1.27-alpine` for the shop pods. The scaffold's Makefile downloads controller-gen and kustomize at versions it pins itself; record them in your notes.

## What you will build

```text
files/crd/brewbaseshop-handwritten.yaml   the CRD you write first
files/go/*.go                             the types and the controller you will place into the scaffold
files/samples/*.yaml                      one valid shop and three invalid ones
.work/operator                            the Kubebuilder project created by the steps
```

## Steps

1. `./setup.sh` and `kubectl config use-context kind-c15-operator`.
2. **Read and apply the CRD.** Study `files/crd/brewbaseshop-handwritten.yaml`: group, scope, versions, schema, two CEL rules, printer columns. `kubectl apply -f files/crd/brewbaseshop-handwritten.yaml`, then `kubectl explain brewbaseshop.spec`.
3. **Test validation** with server-side dry runs:
   ```bash
   for f in valid-shop invalid-name invalid-menu invalid-replicas; do echo "== $f"; kubectl apply --dry-run=server -f files/samples/$f.yaml; done
   ```
   Expected: only `valid-shop` succeeds; read each error message and say which rule produced it.
4. **Add one rule yourself:** make `shopName` immutable with a transition rule (`self.shopName == oldSelf.shopName`) and test it by creating a shop and then trying to change its name.
5. **Scaffold.**
   ```bash
   export PATH="$PWD/.work/bin:$PATH"; mkdir -p .work/operator && cd .work/operator
   kubebuilder init --domain brewbase.example.com --repo example.com/brewbase-operator
   kubebuilder create api --group shops --version v1 --kind BrewbaseShop --resource --controller
   ```
   Browse the layout (`find . -maxdepth 3 -not -path './bin/*'`).
6. **Install the types and controller.**
   ```bash
   cp ../../files/go/brewbaseshop_types.go api/v1/
   cp ../../files/go/brewbaseshop_controller.go internal/controller/
   rm -f internal/controller/brewbaseshop_controller_test.go
   make manifests generate install
   ```
   Compare `config/crd/bases/*.yaml` with your hand-written CRD: the markers produced the same schema and rules.
7. **Run the controller** in a second terminal: `make run`. Wait for `Starting workers`.
8. **Use it.** Apply the valid sample; watch `kubectl get bshop -w`, `kubectl get deploy,svc,cm`; patch `replicas` to 3 and edit the menu; delete the shop and confirm the children disappear. Stop the controller, scale the shop, start it again and watch it catch up.
9. **Read `internal/controller/brewbaseshop_controller.go`** against lesson section 5.1: where is idempotency, where is the owner reference, where is the status write?

## Validation

`./check.sh` confirms the CRD is installed, the three invalid samples are rejected and the valid one accepted, the controller process is running (from `.work/controller.pid`, created by `solution.sh`; if you ran `make run` yourself, write its PID there), and that a temporary shop is created, reaches Ready, is scaled and is garbage-collected. Without Go, expect the controller checks to fail.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `make manifests` fails to download tools | No internet or proxy | Allow `proxy.golang.org` and GitHub; retry |
| Compile error `undefined: shopsv1` | Module path mismatch | Use `--repo example.com/brewbase-operator` exactly, or edit the import |
| `forbidden` in the controller log | RBAC marker missing (when deployed in-cluster) | Add marker, `make manifests`, redeploy; with `make run` it uses your admin kubeconfig |
| Dry-run succeeds for an invalid sample | An older CRD is installed | `kubectl get crd brewbaseshops... -o yaml`; re-apply |
| Shop stays `Progressing` | Image pull or probe failure | `kubectl describe pod`; the web pods need to pull `nginx-unprivileged` |
| Scaffold test fails to compile | The generated `_test.go` expects the old controller | Delete it (step 6) |

## Cleanup

`./cleanup.sh`, then `./check.sh --cleaned`. This stops the controller, deletes the kind cluster and `.work`.

## Stretch goals

1. Add a finalizer that logs a goodbye message before deletion.
2. Add a `Ready` condition (`metav1.Condition`) instead of the phase string.
3. Run the controller in the cluster with `make docker-build deploy` and a kind-loaded image.
4. Add an envtest test for the reconciler.
