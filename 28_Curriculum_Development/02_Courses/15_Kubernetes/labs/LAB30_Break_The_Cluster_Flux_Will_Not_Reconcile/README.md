# C15-LAB30: Break the cluster: Flux will not reconcile

## Objective

Restore a GitOps cluster whose Flux reconciliation is broken four ways, using only `flux` CLI and `kubectl` evidence, and fix it through Git wherever the fault lives in Git.

## Environment and cost

Free. **Native Linux with Docker Engine** (Ubuntu 24.04 target; WSL2 with Docker Engine works). Docker Desktop is not supported because the host must reach the kind node's container IP. About 4 GB RAM, 6 GB disk, internet access. Time: 75 to 100 minutes. Setup alone takes 5 to 10 minutes.

## Prerequisites

Lesson C15-L30 (sections 4 and 5), the C15-L29 lab (for Git-server and GitOps vocabulary), kind, kubectl, Docker, git, curl.

## Tools and versions

| Tool | Version | Source |
|---|---|---|
| kind | v0.33.0 (node `kindest/node:v1.37.0`) | installed by you |
| Flux CLI and controllers | 2.10.0 | downloaded into `.work/bin` by `setup.sh` |
| SOPS | v3.13.3 | downloaded into `.work/bin` |
| age | v1.3.2 | downloaded into `.work/bin` |
| Git server | `files/gitserver.py` in a `python:3.12-alpine` Pod | in the repo |

The downloads are for Linux amd64; on arm64 install the tools yourself first and the script will use them (`command -v` is checked before downloading).

## What you will build (and break)

```text
clusters/lab/   infrastructure.yaml (infra-crds -> infra-config), apps.yaml (apps-dev, apps-staging)
infrastructure/ crds/ (ShopBanner CRD)   config/ (a ShopBanner object)
apps/dev        HelmRelease web + SOPS-encrypted Secret orders-db
apps/staging    HelmRelease web (2 replicas)
charts/web      small chart with a values.schema.json
```

`setup.sh` builds all of it and proves it is healthy, then breaks it.

## Steps

1. **Start the broken environment.**
   ```bash
   ./setup.sh
   export PATH="$PWD/.work/bin:$PATH"
   kubectl config use-context kind-c15-flux
   ```
   Expected last line: "Setup complete. The Flux cluster is now broken". `./check.sh` should print several `FAIL` lines.

2. **Survey.** Do not read `setup.sh` (it contains the answers). Use the evidence:
   ```bash
   flux get sources git
   flux get kustomizations
   flux get helmreleases -A
   ```
   Write down every object that is not Ready and the message next to it.

3. **Part A: reproduce Flux's evidence for each failure.** For each failing Kustomization use `flux events --for Kustomization/<name>` and `flux logs --kind=Kustomization --name=<name> --since=10m`. For a HelmRelease use `kubectl -n <ns> describe helmrelease web`. Complete this table in your notes before fixing anything:

   | Object | Owner controller | Message (copy it) | Hypothesis |
   |---|---|---|---|
   | | | | |

   There are four independent causes. Some are hidden behind others (a Kustomization that waits for a dependency never shows its own problem). Fix in the order the evidence reveals.

4. **Part B: fix.** Work in `.work/fleet` (your clone). For faults that live in Git: edit, `git commit`, `git push`, then `flux reconcile source git flux-system` and `flux reconcile kustomization <name> --with-source`. For the fault that lives only in the cluster, think about what is **deliberately not in Git** and where you can recover it (the key file is under `.work/`).

5. **Part C: promote by pull request (after everything is Ready).** On a branch, change the staging image tag in `apps/staging/release.yaml` from `1.26-alpine` to `1.27-alpine`; merge to `main` and push. Watch `flux get helmreleases -A` and confirm with
   ```bash
   kubectl -n staging get deployment web -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
   ```

6. **Part D: prove the secret is decrypted in-cluster only.**
   ```bash
   kubectl -n dev get secret orders-db -o jsonpath='{.data.password}' | base64 -d; echo
   git -C .work/fleet grep -n "lab-only" || echo "no plain-text value in Git"
   ```

7. **Write the incident note** (five lines): symptoms, the four causes, how each was found, what you changed, and one guard you would add (for example an alert on `Ready=False` for 5 minutes).

## Validation

```bash
./check.sh
```

Checks that the five Kustomizations are Ready, both HelmReleases are Ready, the CRD and ShopBanner exist, `dev/orders-db` is decrypted (not an `ENC[` value) and staging runs 2 replicas. After `setup.sh` it must fail; after your fixes (or `./solution.sh`) it must pass.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh`: missing `flux` download | No internet, or unsupported architecture | Install flux, sops and age yourself and re-run |
| `Git server not reachable at http://172.x.x.x:30080` | Host cannot reach the node IP (Docker Desktop) | Use native Linux Docker or WSL2 with Docker Engine |
| `flux bootstrap` fails with a connection error | Git server Pod not ready or URL differs | `kubectl -n gitops get pods`; `cat .work/git-url` |
| After fixing, `apps-dev` still failing decryption | Secret created with a wrong key name | The key inside the Secret must be `age.agekey` |
| Changes not picked up | Interval is 30 s | `flux reconcile source git flux-system` |
| `kind create cluster` fails | cgroup v1 host or no Docker access | cgroup v2 host (`stat -fc %T /sys/fs/cgroup` = `cgroup2fs`); user in `docker` group |

## Cleanup

```bash
./cleanup.sh
./check.sh --cleaned
```

Deletes the kind cluster `c15-flux` and `.work` (clone, age key, tools). Nothing outside the lab folder and Docker is changed.

## Stretch goals

1. Add `apps-production` with 3 replicas and a second encrypted secret using two age recipients.
2. Add a notification-controller `Provider` (generic webhook) and an `Alert` for `Ready=False`.
3. Convert the staging HelmRelease to an `OCIRepository` chart source (publish the chart to a local registry).
4. Use `flux diff kustomization apps-dev --path ./apps/dev` before pushing a change.
