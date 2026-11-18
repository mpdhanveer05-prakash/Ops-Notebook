# C15-LAB03: Drive the API like an operator

> Tier: `local-k8s` · Cost: free · Time: about 75 minutes · Lesson: [C15-L03](../../lessons/L03_Working_With_The_API_Objects_Manifests_And_Kubectl.md)
> **Status:** draft; scripts not run end to end (authored without Docker).

## Objective

Generate manifests with `--dry-run=client -o yaml`, refine them with `kubectl explain`, apply with server-side apply, provoke and resolve a field-ownership conflict, and answer ten query tasks with labels, JSONPath and custom columns. Install a UI (Headlamp or k9s).

## Environment and cost

Ubuntu 24.04 with Docker, 4 GB free RAM, internet. Free.

## Prerequisites

C15-L01 and C15-L02; the lesson C15-L03; YAML basics (C06-L14).

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0 (pinned in `files/lib.sh`), `python3` (used only by `check.sh`). Headlamp and k9s are optional, installed from their official instructions.

## What you will build

A cluster `c15-lab03` with a seeded namespace `lab03`: three Deployments (`shop-web`, `shop-api`, `shop-api-test`), two Services, a ConfigMap; plus your own Deployment `brew-web`.

## Steps

`bash setup.sh` creates the cluster and seed objects and an answer sheet `~/c15-lab03/answers.txt`.

### Part A: a manifest, field by field

1. Generate a starting point without creating anything:

   ```bash
   kubectl -n lab03 create deployment brew-web --image=nginx:1.30.6-alpine --replicas=2 --dry-run=client -o yaml > ~/c15-lab03/brew-web.yaml
   ```

2. Use `kubectl explain deployment.spec.strategy.rollingUpdate --recursive` and `kubectl explain deployment.spec.template.spec.containers.readinessProbe` to find the fields. Add a readiness probe on `/` port 80 to the file.
3. Preview what would change: `kubectl -n lab03 diff --server-side -f ~/c15-lab03/brew-web.yaml` (before the first apply this shows the object as new).
4. Apply with server-side apply under your own field manager:

   ```bash
   kubectl -n lab03 apply --server-side --field-manager=student -f ~/c15-lab03/brew-web.yaml
   kubectl -n lab03 get deploy brew-web --show-managed-fields -o yaml | grep -n 'manager:'
   ```

### Part B: a field-ownership conflict

5. Change replicas from outside your file: `kubectl -n lab03 scale deployment brew-web --replicas=3`.
6. Apply your file again and save the output:

   ```bash
   kubectl -n lab03 apply --server-side --field-manager=student -f ~/c15-lab03/brew-web.yaml 2>&1 | tee ~/c15-lab03/conflict.txt
   ```

   Expected: an error that names the conflicting manager and the field `.spec.replicas`:

   ```text
   error: Apply failed with 1 conflict: conflict with "kubectl" with subresource "scale": .spec.replicas
   ```

7. Decide who should own the field. Your file declares 2, so take it back: add `--force-conflicts` and append that output to `conflict.txt`. Check `replicas` is 2 again.

### Part C: ten queries

Make `lab03` the default namespace of your context first: `kubectl config set-context --current --namespace=lab03`. Then write each answer to `answers.txt` as `Qn=value` (no spaces):

| # | Task | Hint of the technique |
|---|---|---|
| Q1 | How many pods in `lab03` have the label `env=prod`? | label selector, `--no-headers`, `wc -l` |
| Q2 | Which image does the Deployment `shop-api` run? | JSONPath `{.spec.template.spec.containers[0].image}` |
| Q3 | What is the ClusterIP of Service `shop-web`? | JSONPath on a Service |
| Q4 | Which Deployment has the annotation `team=orders`? | custom columns on annotations |
| Q5 | Names of the Deployments labelled `tier=backend`, comma-separated, sorted by name | `--sort-by`, JSONPath range |
| Q6 | How many containers are defined across all pods in `lab03`? | JSONPath nested range |
| Q7 | What `apiVersion` does a Deployment use? | `kubectl api-resources`, `kubectl explain` |
| Q8 | What type does `kubectl explain` show for `deployment.spec.strategy.rollingUpdate.maxSurge`? | `kubectl explain` |
| Q9 | On which node does the pod of `shop-api-test` run? | `-o wide` or JSONPath `spec.nodeName` |
| Q10 | What namespace does your current context use by default? | `kubectl config view --minify` |

### Part D: a UI (not machine-checked)

Install **Headlamp** (the Kubernetes SIG UI project; the Kubernetes Dashboard is archived, DEP-07) following its current installation page, or install **k9s** from its releases. Find the `shop-web` pods and view their logs in the UI. Write one sentence in `notes.md` about what the UI showed that `kubectl get` did not.

## Validation

```bash
bash check.sh
```

It recomputes the expected answers from the live cluster, and checks that `brew-web` exists with replicas 2, that field manager `student` owns `spec.replicas` through an Apply operation, that `conflict.txt` records a conflict, and that the context namespace is `lab03`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error from server (NotFound)` for a namespaced object | wrong namespace | add `-n lab03` or set the context namespace |
| No conflict appears | you used client-side `kubectl apply` for one of the steps | use `--server-side` and the same `--field-manager` each time |
| JSONPath prints nothing | wrong path or array index | start with `-o json`, find the path, then write the expression |
| `error: unable to parse ... jsonpath` | unquoted braces in the shell | wrap the expression in single quotes |
| `check.sh` says Q1 wrong after you changed the seed | Pod count changed | `bash cleanup.sh` and `bash setup.sh` for a fresh start |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab03
bash cleanup.sh --cleaned
```

## Stretch goals

- Write the same ten answers with `-o custom-columns` and with `--field-selector` where possible.
- Create a second kubeconfig context for a second kind cluster and switch between them with `kubectl config use-context`; add the current namespace to your shell prompt.
- Run `kubectl api-resources --api-group=apps -o wide` and list the verbs for each resource.

## Honest status

Authored without Docker. Verified offline: YAML parses, the seed manifests validate against the Kubernetes 1.37 schema, scripts pass `bash -n`. Not run: all kubectl behaviour, including the exact conflict message and the managed-fields structure that `check.sh` parses with `python3`.
