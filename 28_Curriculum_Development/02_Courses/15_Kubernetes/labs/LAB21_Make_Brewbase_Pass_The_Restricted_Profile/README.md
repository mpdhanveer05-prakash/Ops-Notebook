# C15-LAB21 Make Brewbase pass the restricted profile

> Lesson: C15-L21 Pod security · Tier: `local-k8s` · Cost: free · About 60 minutes · Status: draft

## Objective

Take three stand-in Brewbase workloads that run as root with default privileges, find every Pod Security `restricted` violation using `warn`, fix each Deployment's securityContext, switch the namespace to `enforce=restricted`, and add a ValidatingAdmissionPolicy that rejects images outside the approved registry prefix.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and internet access. The scripts install `kind` and `kubectl` into `~/.local/bin` if missing. Public image: `docker.io/library/busybox:1.36`. No accounts, no secrets, no paid services. About 1.5 GB RAM for a single-node kind cluster.

## Prerequisites

C15-L21 read (sections 4 and 7), C15-L20, C12-L18.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest pinned in `files/lib.sh`), kubectl v1.37.0, Bash. **Status:** manifests parsed offline, scripts syntax-checked with `bash -n`; **not run** against a real Docker daemon or in CI.

## What you will build

```text
cluster c15-lab21, namespace brewbase
  Deployments orders-api (2), inventory-api (1), worker (1)    start: root, no securityContext
  labels pod-security.kubernetes.io/{warn,audit,enforce}=restricted
  ValidatingAdmissionPolicy approved-registries + binding approved-registries-brewbase
```

## Steps

1. **Start.**

   ```bash
   bash setup.sh
   ```

   Expected: kind cluster created, three rollouts complete, `Setup complete.`

2. **Collect warnings.**

   ```bash
   kubectl label namespace brewbase pod-security.kubernetes.io/warn=restricted pod-security.kubernetes.io/audit=restricted
   kubectl apply -f files/workloads.yaml
   ```

   Expected: `Warning: would violate PodSecurity "restricted:latest": ...` for each Deployment, listing the four classes of violation. Write them down.

3. **Harden the three Deployments** (edit a copy of `files/workloads.yaml`): Pod-level `runAsNonRoot`, numeric `runAsUser`, `seccompProfile: RuntimeDefault`; container-level `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`, `readOnlyRootFilesystem: true`; an `emptyDir` mounted at `/tmp` for the two APIs (they write `/tmp/www`). Re-apply and wait for the rollouts. The warnings should disappear.

4. **Preview and enforce.**

   ```bash
   kubectl label --dry-run=server --overwrite namespace brewbase pod-security.kubernetes.io/enforce=restricted
   kubectl label --overwrite namespace brewbase pod-security.kubernetes.io/enforce=restricted
   ```

   The dry run prints nothing about violations when you are ready.

5. **Prove enforcement.** Run `kubectl -n brewbase apply --dry-run=server -f files/test-root-pod.yaml`. Expected: `Error from server (Forbidden): ... violates PodSecurity "restricted:latest": ...`.

6. **Add the registry policy.** Write the policy and binding from lesson section 4.6 (or read `files/policy.yaml` after trying), apply them, then `kubectl -n brewbase apply --dry-run=server -f files/test-hub-pod.yaml`. Expected: a rejection containing `image not from an approved registry`. The policy needs a few seconds to become active.

7. **Check.**

   ```bash
   bash check.sh
   ```

   Expected: all `PASS`, ending in `RESULT: all checks passed`. `bash solution.sh` performs steps 2 to 6.

## Validation

`check.sh` verifies: `enforce=restricted` on the namespace; all three Deployments fully available; a server-side `enforce` dry run produces no violation warnings; the policy and binding exist; the Docker Hub test Pod is rejected with the policy's message; and the root test Pod is rejected by PodSecurity. It prints `PASS`/`FAIL` and exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Deployment `0/2` after enforce | A Pod template field still violates the level | `kubectl -n brewbase describe rs`, read the `FailedCreate` message |
| Pods `CrashLoopBackOff` with "Read-only file system" | A writable path has no `emptyDir` | Mount an `emptyDir` at that path |
| `Error: container has runAsNonRoot and image will run as root` | No numeric `runAsUser` | Set `runAsUser` |
| Hub test pod not rejected | Policy not yet active, binding missing or namespace label mismatch | Wait 10 seconds; `kubectl get validatingadmissionpolicybinding -o yaml` |
| `no matches for kind "ValidatingAdmissionPolicy"` | Cluster older than v1.30 | Use the pinned node image |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Change the binding to `validationActions: ["Warn", "Audit"]` and observe the warning instead of a denial.
- Make the allowed prefix a parameter (`paramKind` ConfigMap) so staging and production can differ.
- Add `hostUsers: false` to one Deployment and see whether the node (kernel, runtime) supports it.
