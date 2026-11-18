# C15-LAB29: Brewbase from Git with Argo CD

## Objective

Run Argo CD on a local kind cluster and deliver Brewbase from a Git repository: install Argo CD, bootstrap with an app-of-apps root, generate dev and staging Applications with an ApplicationSet, watch self-heal revert a manual change, and roll a change back with `git revert`.

## Environment and cost

Free. Linux with Docker Engine (Ubuntu 24.04 tested as the target; WSL2 with Docker Engine also works). About 4 GB of free RAM and 5 GB of disk. Needs internet access for images and the Argo CD manifests. Time: 60 to 90 minutes.

## Prerequisites

Lesson C15-L29 sections 4 and 5; kind, kubectl, Docker and git installed. This lab does not need a GitHub account: a tiny Git server runs inside the cluster.

## Tools and versions

| Tool | Version used by the scripts |
|---|---|
| kind | v0.33.0 (node image `kindest/node:v1.37.0`) |
| Argo CD | v3.6.1 (`manifests/install.yaml`) |
| Git server | `files/gitserver.py` in a `python:3.12-alpine` Pod |
| Web stand-in | `nginxinc/nginx-unprivileged:1.27-alpine` |

Record your own `kind version`, `kubectl version` and `git --version` in your lab notes.

## What you will build

```text
laptop: .work/fleet (git clone) --push--> localhost:8080 --NodePort--> gitserver Pod (namespace gitops)
cluster: argocd namespace --pulls--> http://gitserver.gitops.svc.cluster.local:8080/fleet.git
         root -> platform-addons, ApplicationSet brewbase -> brewbase-dev, brewbase-staging
```

## Steps

Run everything from the lab folder. `./setup.sh` has already been run for you if your instructor used CI; otherwise run it first.

1. **Prepare the environment.**
   ```bash
   ./setup.sh
   kubectl config use-context kind-c15-gitops
   kubectl -n gitops get pods
   ```
   Expected: pod `gitserver-...` is `1/1 Running`. The local clone is `.work/fleet`. Explore it: `find .work/fleet -type f -not -path '*/.git/*'`.

2. **Render an overlay locally** to see what Argo CD will see.
   ```bash
   kubectl kustomize .work/fleet/apps/brewbase/overlays/staging | head -40
   ```
   Why: Argo CD runs the same Kustomize build; if it fails here it fails there.

3. **Push the repository** to the in-cluster server.
   ```bash
   git -C .work/fleet push -u origin main
   ```

4. **Install Argo CD** (server-side apply).
   ```bash
   kubectl create namespace argocd
   kubectl apply -n argocd --server-side --force-conflicts \
     -f https://raw.githubusercontent.com/argoproj/argo-cd/v3.6.1/manifests/install.yaml
   kubectl -n argocd rollout status deployment/argocd-server --timeout=300s
   kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s
   ```
   Expected: all `argocd-*` pods Running. Why `--server-side`: some CRDs are too large for client-side apply's annotation.

5. **Bootstrap** with the root Application.
   ```bash
   kubectl apply -f files/root-app.yaml
   kubectl -n argocd get applications -w
   ```
   Expected within a few minutes: `root`, `platform-addons`, `brewbase-dev` and `brewbase-staging`, all `Synced` and `Healthy`. Press Ctrl+C to stop watching. Questions: which object created `brewbase-dev`? (`kubectl -n argocd get application brewbase-dev -o jsonpath='{.metadata.ownerReferences[0].kind}'`)

6. **Read the ordering.** In `platform/platform.yaml` find the wave annotations and the PostSync hook. Then:
   ```bash
   kubectl get ns brewbase-platform
   kubectl -n brewbase-platform get configmap platform-info
   kubectl -n brewbase-platform get jobs      # the hook Job is deleted after it succeeds
   ```

7. **Self-heal.**
   ```bash
   kubectl -n brewbase-dev scale deployment web --replicas=5
   kubectl -n brewbase-dev get deployment web -w
   ```
   Expected: it returns to `1/1` without you doing anything. Now switch self-heal off for the experiment only to compare: `kubectl -n argocd patch application brewbase-dev --type merge -p '{"spec":{"syncPolicy":{"automated":{"selfHeal":false}}}}'`, scale again, observe `OutOfSync`, then **switch it back** with `"selfHeal":true`. (The root Application will also restore it, since it owns the ApplicationSet.)

8. **Change through Git, then revert.**
   ```bash
   cd .work/fleet
   sed -i 's/count: 1/count: 3/' apps/brewbase/overlays/dev/kustomization.yaml
   git commit -am "Scale dev web to 3" && git push
   kubectl -n argocd annotate application brewbase-dev argocd.argoproj.io/refresh=hard --overwrite
   kubectl -n brewbase-dev get deployment web     # wait for 3/3
   git revert --no-edit HEAD && git push
   kubectl -n argocd annotate application brewbase-dev argocd.argoproj.io/refresh=hard --overwrite
   kubectl -n brewbase-dev get deployment web     # back to 1/1
   cd ../..
   ```

9. **Observe the failure signals** (optional but recommended). Break the staging overlay path in the ApplicationSet (`overlays/stagin`), push, refresh `root`, and read the `ComparisonError` in `brewbase-staging`'s conditions; fix and push again.

## Validation

```bash
./check.sh
```

It prints `PASS`/`FAIL` lines and exits non-zero on any failure. It checks that Argo CD's deployments are available, that the four Applications are Synced and Healthy, replica counts per environment, that selfHeal is on, that resources carry the Argo CD tracking annotation, that the platform namespace exists, and that a revert commit exists in the working copy's history.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh`: `Git server not reachable on http://localhost:8080` | Port 8080 already in use on the host, or the Pod is still installing git | `ss -ltnp | grep 8080`; free the port; `kubectl -n gitops logs deploy/gitserver` |
| Applications stay `Unknown` | repo-server cannot reach `gitserver.gitops.svc.cluster.local:8080` | `kubectl -n argocd logs deploy/argocd-repo-server`; check the gitserver Service and Pod |
| `The CustomResourceDefinition ... is invalid: metadata.annotations: Too long` | Client-side apply of Argo CD CRDs | Use `--server-side` |
| Applications not created after applying root | Root not yet synced | `kubectl -n argocd get application root -o yaml` and read `status.conditions` |
| Change in Git not visible | Polling interval (about 3 minutes) | Hard-refresh with the annotation shown above |
| `kind create cluster` fails on a machine with cgroup v1 | Kubernetes 1.35+ refuses cgroup v1 | Use a cgroup v2 host (`stat -fc %T /sys/fs/cgroup` prints `cgroup2fs`) |

## Cleanup

```bash
./cleanup.sh
./check.sh --cleaned
```

This deletes the kind cluster `c15-gitops` and the `.work` directory.

## Stretch goals

1. Replace the list generator with a Git directories generator over `apps/brewbase/overlays/*` and add a `production` folder.
2. Add an `ignoreDifferences` rule and an HPA for `web`, and show that selfHeal no longer fights it.
3. Create an AppProject `brewbase-team` that allows only the `brewbase-*` namespaces and move the ApplicationSet's template into it.
4. Add a custom health check for a CRD of your choice in `argocd-cm`.
