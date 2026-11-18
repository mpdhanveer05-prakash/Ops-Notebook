# C15-LAB01: Your first multi-node cluster

> Tier: `local-k8s` · Cost: free · Time: 60 to 90 minutes · Lesson: [C15-L01](../../lessons/L01_From_Containers_To_Orchestration.md)
> **Status:** draft. The scripts were written on a machine without Docker and have not been run end to end; see "Honest status" at the bottom.

## Objective

Create a three-node kind cluster from a configuration file, deploy NGINX with three replicas, then disrupt the cluster twice (delete a pod, stop a whole worker "machine") and watch Kubernetes restore the desired state each time.

## Environment and cost

An Ubuntu 24.04 machine (VM, WSL2 or native) with Docker Engine, 2 vCPU and 4 GB of free RAM, and internet access to `kind.sigs.k8s.io`, `dl.k8s.io` and Docker Hub. No accounts, no cost.

## Prerequisites

[C15-L01](../../lessons/L01_From_Containers_To_Orchestration.md) sections 1 to 7, and [C12-L20](../../../12_Docker/lessons/) (where Compose stops being enough).

## Tools and versions

| Tool | Version | Why this version |
|---|---|---|
| kind | v0.33.0 (2026-08-26) | current release when the lab was written |
| Node image | `kindest/node:v1.37.0` with its sha256 digest | the default image of kind v0.33.0; Kubernetes 1.37 was supported on 2026-09-15 |
| kubectl | v1.37.0 | same minor as the cluster (skew policy allows one minor either way) |
| NGINX | `nginx:1.30.6-alpine` | stable branch image; pinned so results repeat |

`setup.sh` installs kind and kubectl into `~/.local/bin` if the pinned versions are not already on the `PATH`.

## What you will build

```text
laptop / CI runner
  Docker
   |- c15-lab01-control-plane  (container = a "machine")  host port 18080 -> node port 30080
   |- c15-lab01-worker
   |- c15-lab01-worker2
```

## Steps

Run the commands from your lab folder (`~/c15-lab01`) after `bash setup.sh`.

### 1. Read the starter config

```bash
cat ~/c15-lab01/kind-config.yaml
```

Find: the three nodes and their roles, the `extraPortMappings` entry, and the `kubeadmConfigPatches` entry. Why is the port mapping on the control-plane node, and what will it let your browser do? (Answer in the lesson, section 7.3.)

### 2. Create the cluster

```bash
kind create cluster --config ~/c15-lab01/kind-config.yaml
```

Expected output (abridged; timings differ):

```text
Creating cluster "c15-lab01" ...
 ✓ Ensuring node image (kindest/node:v1.37.0) 🖼
 ✓ Preparing nodes 📦 📦 📦
 ✓ Writing configuration 📜
 ✓ Starting control-plane 🕹️
 ✓ Installing CNI 🔌
 ✓ Installing StorageClass 💾
 ✓ Joining worker nodes 🚜
Set kubectl context to "kind-c15-lab01"
```

```bash
kubectl get nodes -o wide
docker ps --format 'table {{.Names}}\t{{.Image}}'
```

You should see three nodes in `Ready` state and three Docker containers named `c15-lab01-control-plane`, `c15-lab01-worker` and `c15-lab01-worker2`.

### 3. Deploy and scale

```bash
kubectl apply -f ~/c15-lab01/web.yaml
kubectl rollout status deploy/web
kubectl get pods -o wide
kubectl scale deploy/web --replicas=5
kubectl get pods -o wide
kubectl scale deploy/web --replicas=3
```

Record which node each pod runs on. The control-plane node carries a taint, so none of them should be there.

### 4. Disruption 1: delete a pod

In a second terminal run `kubectl get pods -w`. In the first:

```bash
kubectl delete "$(kubectl get pods -l app.kubernetes.io/name=web -o name | head -n 1)" --wait=false
```

This deletes exactly one pod. Observe a new pod appear within a second or two. Write down which controller did this and why (lesson section 4.3).

### 5. Disruption 2: stop a worker machine

```bash
docker stop c15-lab01-worker
kubectl get nodes -w      # wait for NotReady (under a minute)
kubectl get pods -o wide -w
```

The Deployment in `web.yaml` tolerates a lost node for only 15 seconds so that this lab is short; the Kubernetes default is 300 seconds. When the pods have been rescheduled, all three must be `Running` and `READY 1/1` on the remaining worker. Then:

```bash
docker start c15-lab01-worker
kubectl wait --for=condition=Ready node --all --timeout=180s
```

### 6. Reach it from outside

```bash
curl -I http://localhost:18080/
```

```text
HTTP/1.1 200 OK
Server: nginx/1.30.6
```

## Validation

```bash
bash check.sh
```

It checks: three nodes, all Ready, two workers, every node reports a pod capacity of 60 (proves the `kubeadmConfigPatches` entry was applied), three ready replicas of `web`, all three on worker nodes, and a `200` on `http://localhost:18080/`. Also write a four-line `notes.md` in your lab folder answering: which component deleted-and-replaced the pod, which one noticed the dead node, and what "desired state" was in each case (not machine-checked).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `could not find a Docker/Podman daemon` or permission denied on `/var/run/docker.sock` | Docker not running or user not in the `docker` group | start Docker; `sudo usermod -aG docker $USER` then log in again |
| `node(s) already exist for a cluster with the name "c15-lab01"` | an earlier run left a cluster | `bash cleanup.sh` |
| `bind: address already in use` for port 18080 | another program uses that host port | stop it, or change `hostPort` in `kind-config.yaml` and the `curl` |
| Pods stay `Pending` after stopping the worker | only one worker left and resources too small, or the node image pull fails | `kubectl describe pod`, read Events |
| Pods take five minutes to move | you used your own manifest without the short `tolerationSeconds` | default is 300 s; add the tolerations from `web.yaml` or wait |
| `ErrImagePull` | no access to Docker Hub | check network or proxy; `docker pull nginx:1.30.6-alpine` on the host |

## Cleanup

```bash
bash cleanup.sh            # deletes the kind cluster and ~/c15-lab01
bash cleanup.sh --cleaned  # also verifies that the cluster is gone
```

## Stretch goals

- Add a fourth node (a third worker) to the config, recreate the cluster, and observe how the default scheduler spreads five replicas.
- Repeat the exercise with `k3d` or `minikube` and compare the commands and start-up time (note the differences in your `notes.md`).
- Change the tolerations to the default and measure how long recovery takes after `docker stop`.

## Honest status

Authored without Docker. Verified offline: `kind-config.yaml` and `web.yaml` parse as YAML and `web.yaml` validates against the Kubernetes 1.37 schemas; every script passes `bash -n`. **Not run:** kind creation, the pod and node disruptions, the `maxPods` patch effect on all nodes, and the NodePort mapping. The expected outputs above are typical, not captured.
