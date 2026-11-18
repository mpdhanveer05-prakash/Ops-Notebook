# C15-LAB02: Look inside the control plane

> Tier: `local-k8s` · Cost: free · Time: about 60 minutes · Lesson: [C15-L02](../../lessons/L02_Cluster_Architecture_Control_Plane_And_Nodes.md)
> **Status:** draft; scripts not yet run end to end (authored without Docker). See "Honest status".

## Objective

Open a kind control-plane node, find the static pod manifests and the API server container, read a Deployment out of etcd, switch the scheduler off and see what that does, then write a trace table that maps each step of a pod's creation to a component.

## Environment and cost

Ubuntu 24.04 with Docker Engine, 4 GB free RAM, internet access. Free.

## Prerequisites

C15-L01 (a kind cluster and `kubectl`), and the lesson sections on the control plane and the creation sequence.

## Tools and versions

kind v0.33.0 · Kubernetes v1.37.0 node image (tag plus digest in `files/kind-config.yaml`) · kubectl v1.37.0 · `crictl` and `etcdctl` are used from inside the node and the etcd pod; nothing else to install.

## What you will build

A two-node cluster (`c15-lab02-control-plane`, `c15-lab02-worker`) with a Deployment `web`, and a file `~/c15-lab02/trace.md`.

## Steps

`bash setup.sh` creates the cluster and `web` (2 replicas).

1. **Static pods.** The control-plane components of a kubeadm cluster run as *static pods*: manifests that the kubelet reads from disk.

   ```bash
   docker exec c15-lab02-control-plane ls /etc/kubernetes/manifests
   ```

   ```text
   etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml
   ```

2. **The runtime's view.** `crictl` talks to containerd through the CRI, bypassing the Kubernetes API.

   ```bash
   docker exec c15-lab02-control-plane crictl ps --name kube-apiserver
   docker exec c15-lab02-control-plane crictl pods | head
   ```

   Compare with `kubectl -n kube-system get pods`: the API server appears there as a **mirror pod** named `kube-apiserver-c15-lab02-control-plane`.

3. **etcd.** Read the key that stores your Deployment (the keys-only flag avoids printing binary values).

   ```bash
   kubectl -n kube-system exec etcd-c15-lab02-control-plane -- etcdctl \
     --endpoints=https://127.0.0.1:2379 \
     --cacert=/etc/kubernetes/pki/etcd/ca.crt \
     --cert=/etc/kubernetes/pki/etcd/server.crt \
     --key=/etc/kubernetes/pki/etcd/server.key \
     get /registry/deployments/default/web --keys-only
   ```

   ```text
   /registry/deployments/default/web
   ```

   Also list a few other prefixes (`/registry/pods/default/ --prefix --keys-only`). Never write to etcd directly; the API server owns it.

4. **Stop the scheduler.**

   ```bash
   docker exec c15-lab02-control-plane mv /etc/kubernetes/manifests/kube-scheduler.yaml /etc/kubernetes/kube-scheduler.yaml.off
   kubectl -n kube-system get pods -l component=kube-scheduler      # empty after a few seconds
   kubectl scale deployment web --replicas=4
   kubectl get pods -o wide | tee ~/c15-lab02/pending.txt
   kubectl describe pod <one of the Pending pods>                  # Events: none
   ```

   The two new pods stay `Pending` with `NODE <none>` and **no** `FailedScheduling` event: nothing is trying to schedule them. The two old pods keep running; running containers do not need the scheduler.

5. **Restore it.**

   ```bash
   docker exec c15-lab02-control-plane mv /etc/kubernetes/kube-scheduler.yaml.off /etc/kubernetes/manifests/kube-scheduler.yaml
   kubectl -n kube-system wait --for=condition=Ready pod -l component=kube-scheduler --timeout=120s
   kubectl get pods -o wide
   ```

6. **The trace.** In `~/c15-lab02/trace.md` write one row per step from `kubectl apply` to a running container (at least eight), naming the component, the API object or file, and the command that proves it.

## Validation

```bash
bash check.sh
```

It checks: scheduler manifest back in place and the scheduler pod Ready, `web` fully available, no Pending pods, the etcd key readable, `pending.txt` showing Pending pods with `<none>` nodes, and `trace.md` with at least eight numbered rows naming kube-apiserver, etcd, kube-controller-manager, kube-scheduler, kubelet and containerd.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `etcdctl: executable file not found` | wrong pod or an image without etcdctl | the etcd pod from kubeadm includes `etcdctl`; check the pod name with `kubectl -n kube-system get pods` |
| `context deadline exceeded` from etcdctl | wrong endpoint or certificate paths | use the paths shown in the etcd pod's manifest (`docker exec ... cat /etc/kubernetes/manifests/etcd.yaml`) |
| The scheduler pod does not disappear | the kubelet needs up to a minute to notice the file change | wait; check `docker exec ... crictl ps --name kube-scheduler` |
| New pods are scheduled although the scheduler is "off" | the manifest was not moved, or the pod is not yet gone | confirm the pod list is empty before scaling |
| The scheduler never returns | manifest moved to the wrong path | the path must be exactly `/etc/kubernetes/manifests/kube-scheduler.yaml` |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab02
bash cleanup.sh --cleaned  # also verifies it is gone
```

## Stretch goals

- Stop `kube-controller-manager` the same way and scale `web`: what changes, and which objects are never created?
- Use `crictl logs` to read the API server's start-up log, and `crictl inspect` to find which mounts the etcd container uses.
- On the worker node, find the kubelet's configuration (`/var/lib/kubelet/config.yaml`) and confirm the cgroup driver is `systemd`.

## Honest status

Authored without Docker. Verified offline: config parses, every script passes `bash -n`. Not run: everything that touches kind. In particular the exact `etcdctl` invocation inside the etcd pod, the time the kubelet takes to remove the static pod, and the absence of events while the scheduler is down are expected behaviour from the Kubernetes design and have not been observed here.
