# C15-LAB28 Break the cluster: a bad Monday on the platform

> Lesson: C15-L28 Troubleshooting the platform · Tier: `local-k8s` · Cost: free · About 120 to 150 minutes · Status: draft · **Broken start**

## Objective

A game day on a shared kind cluster. Five platform faults are injected at once: CoreDNS misconfigured and scaled to zero, an admission webhook with `failurePolicy: Fail` pointing at a deleted Service, a kubelet stopped on a worker, a CI ServiceAccount that lost its RoleBinding, and a `restricted` Pod Security label on a namespace with a privileged agent. Restore the platform in a sensible priority order, keep a timeline, and write a postmortem draft.

## Environment and cost

Ubuntu 24.04 with Docker Engine and internet access. About 3 GB RAM for three kind nodes. Public image only (`docker.io/library/busybox:1.36`). No accounts, secrets or paid services.

## Prerequisites

C15-L28 read (sections 4 and 7), C15-L27, C15-L20 to C15-L22.

## Tools and versions

kind v0.33.0, node image `kindest/node:v1.37.0` (digest in `files/lib.sh`), kubectl v1.37.0, Bash, Docker CLI (for `docker exec` into node containers). **Status:** manifests parsed offline, scripts syntax-checked; **not run** against Docker or in CI.

## What you will build

```text
nodes: control-plane, worker (label lab28/anchor=true), worker2 (kubelet stopped)
brewbase: orders-api, client (probes orders-api by name), ServiceAccount ci-deployer (RoleBinding deleted)
agents:   node-agent DaemonSet (privileged) in a namespace labelled restricted
~/c15-lab28/postmortem.md  YOUR draft
```

## Steps

1. **Break it.** `bash setup.sh`. Expected: a healthy platform is created, then five faults are injected and the script ends with `Setup complete. It is Monday morning ...`.
2. **Scope** (commander): `kubectl get nodes`, `kubectl get pods -A`, `kubectl -n brewbase logs deploy/client`, `kubectl get events -A --sort-by=.lastTimestamp | tail -20`. Write down what is broken and what is *not*. Decide a priority order with reasons **before** changing anything.
3. **Operate**: diagnose and fix one fault at a time, verifying after each. Evidence sources: `kubectl -n kube-system get pods,deploy,cm`, `kubectl -n kube-system logs deploy/coredns`, `kubectl get validatingwebhookconfigurations -o yaml`, `kubectl describe node c15-lab28-worker2`, `docker exec c15-lab28-worker2 systemctl status kubelet`, `kubectl auth can-i ... --as=system:serviceaccount:brewbase:ci-deployer`, `kubectl -n agents describe ds node-agent`, `kubectl get ns agents --show-labels`. For the CoreDNS repair note that `files/coredns-good.yaml` is the standard Corefile, but try to repair it from the logs first.
4. **Keep the timeline** (time, observation, action, result) as you go.
5. **Write the postmortem** in `~/c15-lab28/postmortem.md` under the six headings already in the file (Summary, Impact, Timeline, Root causes, What went well and badly, Action items).
6. **Check.** `bash check.sh`. It fails right after setup. `bash solution.sh` applies the reference fixes in priority order and overwrites the postmortem (use it last).

## Validation

`check.sh` is the health script: all nodes Ready; CoreDNS has ready replicas and an in-cluster lookup works (it execs into the existing `orders-api` Pod because new Pods may be blocked); a server-side dry run of a Pod in `brewbase` is admitted; the `client` Deployment is available and logs `orders=ok`; `can-i patch deployments` is `yes` for `ci-deployer`; the `node-agent` DaemonSet has all desired Pods ready; and the postmortem has at least 120 words and the required headings. It prints `PASS`/`FAIL` and exits non-zero on failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `kubectl run` for tests is rejected | The webhook (fault 2) | Test through existing Pods with `exec`, or fix the webhook first |
| CoreDNS still crash-looping | Corefile still wrong | `kubectl -n kube-system logs deploy/coredns` names the bad directive |
| Node stays NotReady | Kubelet not started, or heartbeat delay | `docker exec c15-lab28-worker2 systemctl status kubelet`; wait 30 s |
| DaemonSet not recovering | No retry yet | `kubectl -n agents rollout restart ds/node-agent` |
| `client` Deployment stuck | New ReplicaSet Pods rejected earlier, backoff | Wait for the controller to retry, or delete the failing ReplicaSet's events by fixing the webhook first |
| Postmortem check fails | Sections or length | Keep the headings and write full sentences |

## Cleanup

`bash cleanup.sh` deletes the cluster and `~/c15-lab28`.

## Stretch goals

- Break the control plane on purpose: copy `/etc/kubernetes/manifests/kube-scheduler.yaml` out of the node, add a bad flag, and diagnose from `crictl` and `journalctl -u kubelet` (restore it afterwards).
- Add an alert (C15-L26) for CoreDNS replicas below 1 and for NotReady nodes.
- Rewrite the webhook configuration so it excludes `kube-system` and its own namespace and uses `failurePolicy: Ignore` during a trial period.
