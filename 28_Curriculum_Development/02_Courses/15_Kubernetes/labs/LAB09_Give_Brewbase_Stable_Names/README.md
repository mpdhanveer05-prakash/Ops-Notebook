# C15-LAB09: Give Brewbase stable names

> Tier: `local-k8s` · Cost: free · Time: 60 to 90 minutes · Lesson: [C15-L09](../../lessons/L09_Services_EndpointSlices_And_Cluster_DNS.md)
> **Status:** draft. The scripts were written on a machine without Docker and have not been run end to end; see "Honest status" at the bottom.

## Objective

Create Kubernetes Services for each Brewbase component (react-frontend, orders-api, inventory-api, python-worker, PostgreSQL, Valkey, RabbitMQ) in the `brewbase` namespace. Expose the web frontend via a LoadBalancer Service using cloud-provider-kind. Inspect EndpointSlice updates as pods scale and fail readiness. Inspect the nftables rules kube-proxy writes for a Service, and resolve all Service names with `dig` from a netshoot pod.

## Environment and cost

An Ubuntu 24.04 machine (VM, WSL2 or native) with Docker Engine, 4 vCPU and 8 GB of free RAM, and internet access to `kind.sigs.k8s.io`, `dl.k8s.io`, Docker Hub, and GitHub (for cloud-provider-kind). No accounts, no cost.

## Prerequisites

[C15-L09](../../lessons/L09_Services_EndpointSlices_And_Cluster_DNS.md) through section 7, [C15-L04](../../lessons/L04_Pods_The_Unit_Of_Scheduling.md) (pod readiness probes and labels), and basic TCP/IP (ports, DNS).

## Tools and versions

| Tool | Version | Why this version |
|---|---|---|
| kind | v0.33.0 (2026-08-26) | current release when the lab was written |
| Node image | `kindest/node:v1.37.0` with its sha256 digest | Kubernetes 1.37 |
| kubectl | v1.37.0 | same minor as the cluster |
| cloud-provider-kind | latest from GitHub | enables LoadBalancer Services in kind |
| netshoot | `nicolaka/netshoot:latest` | network diagnostic container |

## What you will build

```text
brewbase namespace
  react-frontend  Deployment → Service (LoadBalancer, cloud-provider-kind)
  orders-api      Deployment → Service (ClusterIP)
  inventory-api   Deployment → Service (ClusterIP)
  python-worker   Deployment (no Service — it consumes from RabbitMQ)
  postgres        StatefulSet → Service (headless)
  valkey          StatefulSet → Service (ClusterIP)
  rabbitmq        StatefulSet → Service (ClusterIP)
```

## Steps

Run the commands from your lab folder (`~/c15-lab09`) after `bash setup.sh`.

### 1. Create the cluster and install cloud-provider-kind

```bash
bash setup.sh
kind create cluster --config ~/c15-lab09/kind-config.yaml
# In a separate terminal (keep running throughout the lab):
cloud-provider-kind
```

### 2. Apply the Brewbase Deployment manifests

```bash
kubectl apply -f ~/c15-lab09/brewbase/
kubectl get pods -n brewbase
# Wait for all pods to be Running
kubectl rollout status deploy -n brewbase
```

### 3. Create ClusterIP Services

For each Deployment (orders-api, inventory-api, valkey, rabbitmq), create a ClusterIP Service with the correct port and selector.

```bash
kubectl expose deployment orders-api --port=3000 --target-port=3000 -n brewbase
kubectl expose deployment inventory-api --port=5000 --target-port=5000 -n brewbase
kubectl expose statefulset valkey --port=6379 --target-port=6379 -n brewbase
kubectl expose statefulset rabbitmq --port=5672 --target-port=5672 -n brewbase
```

Verify EndpointSlice membership:
```bash
kubectl get endpointslices -n brewbase
```

### 4. Create a headless Service for PostgreSQL

```bash
kubectl apply -f ~/c15-lab09/postgres-headless.yaml
kubectl get svc postgres-headless -n brewbase
# CLUSTER-IP should be None
```

### 5. Create a LoadBalancer Service for the web frontend

```bash
kubectl apply -f ~/c15-lab09/web-lb.yaml
kubectl get svc brewbase-web -n brewbase
# Wait for EXTERNAL-IP to be assigned by cloud-provider-kind
curl http://<EXTERNAL-IP>/
```

### 6. Watch EndpointSlice updates

```bash
kubectl scale deployment orders-api --replicas=0 -n brewbase
kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=orders-api -w
# Addresses should disappear
kubectl scale deployment orders-api --replicas=2 -n brewbase
# Addresses should reappear within seconds
```

### 7. Inspect nftables rules

```bash
ORDERS_IP=$(kubectl get svc orders-api -n brewbase -o jsonpath='{.spec.clusterIP}')
docker exec c15-lab09-worker nft list table ip kube-proxy | grep -A2 "$ORDERS_IP"
```

### 8. Resolve names with dig from a netshoot pod

```bash
kubectl run -it --rm debug --image=nicolaka/netshoot -n brewbase -- bash
# Inside the pod:
dig orders-api +short
dig orders-api.brewbase.svc.cluster.local +short
dig postgres-headless.brewbase.svc.cluster.local +short
cat /etc/resolv.conf
```

## Validation

```bash
bash check.sh
```

It checks: cluster exists and has nodes ready, the `brewbase` namespace exists, all required Services are present with the correct type, all Services have ready endpoints (except when scaled to zero), the headless Service returns pod IPs, the LoadBalancer Service has an external IP, and `curl` on the external IP returns 200.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Services show no endpoints | Selector mismatch | Compare `kubectl get svc -o yaml` selector with `kubectl get pods --show-labels` |
| LoadBalancer EXTERNAL-IP stays `<pending>` | cloud-provider-kind not running | Start `cloud-provider-kind` in a separate terminal |
| `dig` returns the ClusterIP but curl fails | kube-proxy not programming rules yet | Wait 10 seconds and retry; check `kubectl get pods -n kube-system -l k8s-app=kube-proxy` |
| `nft: command not found` on the node | nftables not installed | Use `iptables-save | grep <clusterIP>` as an alternative |
| Headless Service returns a ClusterIP | `clusterIP: None` missing from the manifest | Edit the Service manifest and re-apply |

## Cleanup

```bash
bash cleanup.sh            # deletes the kind cluster and ~/c15-lab09
bash cleanup.sh --cleaned  # also verifies that the cluster is gone
```

## Stretch goals

- Add a NetworkPolicy that allows only the orders-api to reach PostgreSQL on port 5432. Verify that the inventory-api is now blocked.
- Change the web LoadBalancer Service to a NodePort Service and reach it on a kind node's port.
- Use `sessionAffinity: ClientIP` on the orders-api Service and confirm that repeated requests from the same client always hit the same pod (use pod hostname in the response).

## Honest status

Authored without Docker on a Windows machine. Verified offline: all YAML manifests in `files/` parse as YAML and validate against the Kubernetes 1.37 schemas; all scripts pass `bash -n`. **Not run:** kind creation, cloud-provider-kind setup, EndpointSlice watch, nftables inspection, and the netshoot dig session. The expected outputs above are typical, not captured.
