# C15-LAB20 Team access for Brewbase

> Lesson: C15-L20 Authentication, ServiceAccounts and RBAC · Tier: `local-k8s` · Cost: free · About 60 to 75 minutes · Status: draft

## Objective

Give four kinds of people and programs exactly the access they need to the Brewbase namespaces, and prove every boundary with `kubectl auth can-i` and with real requests made using the real credentials: a developer (certificate), an on-call engineer (certificate), a CI deployer (ServiceAccount token) and a read-only auditor (aggregated ClusterRole).

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and internet access. The scripts install `kind` and `kubectl` into `~/.local/bin` if missing. Public image only: `docker.io/library/busybox:1.36`. No accounts, no paid services, no secrets (the Secret in the cluster holds a made-up value). About 1.5 GB of RAM and 1 GB of downloads for one single-node kind cluster.

## Prerequisites

C15-L20 read (sections 4 and 7), C15-L03 (kubectl and kubeconfig), `openssl` and `base64` available.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (pinned by digest in `files/lib.sh`), kubectl v1.37.0, Bash, openssl. **Status of this lab:** the manifests were parsed offline and the scripts syntax-checked with `bash -n`. They have **not** been run against a real Docker daemon or in CI.

## What you will build

```text
~/c15-lab20/            dana.{key,csr,crt,kubeconfig}, omar.{...}
cluster c15-lab20       namespaces brewbase-dev, brewbase-staging, brewbase-ci
                        Secret db-credentials (dev), CRD brewrecipes.brewbase.dev
RBAC                    Role dev-operator (dev), ClusterRoles brewbase-oncall, brewbase-deployer,
                        brewbase-auditor (aggregated), bindings, ServiceAccount ci-deployer
```

## Steps

1. **Create the cluster and stand-ins.**

   ```bash
   bash setup.sh
   ```

   Expected: a kind cluster `c15-lab20`, three namespaces, `deployment "orders-api" successfully rolled out` twice, and `Setup complete. Cluster context: kind-c15-lab20`.

2. **See that nothing is configured yet.** `bash check.sh` fails on most lines. Read each `FAIL` as a requirement.

3. **Issue Dana's identity.** Follow lesson section 7.2: key, CSR with `CN=dana`, `O=brewbase-devs`, approve, extract the certificate, build `~/c15-lab20/dana.kubeconfig`. Verify with `KUBECONFIG=~/c15-lab20/dana.kubeconfig kubectl auth whoami`, then show that she is forbidden to list Pods (she has no role yet). Repeat for Omar with group `brewbase-oncall`.

4. **Developer role.** Create a Role `dev-operator` in `brewbase-dev` that allows `get, list, watch` on `pods` and `pods/log`, `delete` on `pods`, and `get, list, watch, patch` on `deployments`, and bind it to the group `brewbase-devs`.

5. **On-call role.** Create a ClusterRole `brewbase-oncall` (Pods read and delete, `pods/exec` create, Deployments and `deployments/scale` read and patch, Services, ConfigMaps and Events read) and bind it with RoleBindings in `brewbase-dev` and `brewbase-staging`; add node read access with a small ClusterRole and ClusterRoleBinding. Note that neither role contains `secrets`.

6. **CI deployer.** Create ServiceAccount `ci-deployer` in `brewbase-ci` and a ClusterRole `brewbase-deployer` (Deployments, Services, ConfigMaps: `get, list, watch, create, update, patch`) and bind it with RoleBindings in the two Brewbase namespaces only. Mint a token with `kubectl create token ci-deployer -n brewbase-ci --duration=10m` and use it in a token-only kubeconfig.

7. **Auditor with aggregation.** Create `brewbase-auditor` with an `aggregationRule` selecting label `brewbase.dev/aggregate-to-auditor=true`, and two labelled feeder ClusterRoles (workload reads, and reads of the `brewrecipes` custom resource). Bind it to the group `brewbase-auditors` with a ClusterRoleBinding. Check that `kubectl get clusterrole brewbase-auditor -o yaml` now lists rules you never wrote there.

8. **Prove it.**

   ```bash
   bash check.sh
   ```

   Expected: 20 `can-i` lines, then real-request lines, ending in `RESULT: all checks passed`.

To skip the typing, `bash solution.sh` performs steps 3 to 7 (all files are in `files/rbac.yaml`).

## Validation

`check.sh` makes 20 `can-i` assertions (yes and no) across the four identities, then uses Dana's own kubeconfig and a minted ServiceAccount token for four real requests, and checks that Dana's certificate carries `brewbase-devs`. It prints `PASS`/`FAIL` lines and exits non-zero on any failure. `can-i` output is compared exactly with `yes` or `no`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kind create cluster` fails: cannot connect to the Docker daemon | Docker not running or no permission | Start Docker; add your user to the `docker` group and log in again |
| `FAIL ... ci-deployer ServiceAccount missing` | RBAC step not applied | Create the ServiceAccount (step 6) |
| Dana's `can-i` passes but the real request is forbidden | Certificate has no `O=brewbase-devs` | Re-issue the certificate; check `openssl x509 -noout -subject -in dana.crt` |
| CSR stays `Pending` | Not approved | `kubectl certificate approve dana` |
| Aggregated role shows empty rules | Label typo | Compare the label in the selector and in both feeder roles |
| `Unauthorized` | Certificate expired or wrong cluster CA in the kubeconfig | Recreate the kubeconfig after recreating the cluster |

## Cleanup

```bash
bash cleanup.sh
```

Deletes the `c15-lab20` kind cluster and `~/c15-lab20`.

## Stretch goals

- Add `metrics-reader` from the lesson assignment and prove that a Pod with `automountServiceAccountToken: false` has no token.
- Make `check.sh` fail if any role in the Brewbase namespaces contains a wildcard.
- Replace Dana's certificate with OIDC using a local Keycloak container and `--oidc-*` API server flags in `kubeadmConfigPatches` (read the Kubernetes OIDC documentation first).
