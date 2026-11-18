# C15-L09 assignment: reference solution and marking notes

## Overview

The lab deploys Services for each Brewbase tier in the `brewbase` namespace, exposes the web tier via a cloud-provider-kind LoadBalancer, and validates routing through EndpointSlices and CoreDNS.

## Reference Service manifests

### ClusterIP Service for orders-api

```yaml
apiVersion: v1
kind: Service
metadata:
  name: orders-api
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: orders-api
  ports:
  - port: 3000
    targetPort: 3000
    protocol: TCP
  type: ClusterIP
```

### Headless Service for PostgreSQL

```yaml
apiVersion: v1
kind: Service
metadata:
  name: postgres-headless
  namespace: brewbase
spec:
  clusterIP: None
  selector:
    app.kubernetes.io/name: postgres
  ports:
  - port: 5432
    targetPort: 5432
    protocol: TCP
```

### LoadBalancer Service for the web frontend

```yaml
apiVersion: v1
kind: Service
metadata:
  name: brewbase-web
  namespace: brewbase
spec:
  selector:
    app.kubernetes.io/name: react-frontend
  ports:
  - port: 80
    targetPort: 3000
    protocol: TCP
  type: LoadBalancer
```

## Validation commands

```bash
# Confirm EndpointSlice membership
kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=orders-api

# Confirm headless Service returns pod IPs
kubectl run -it --rm debug --image=nicolaka/netshoot -n brewbase -- dig postgres-headless.brewbase.svc.cluster.local +short

# Confirm LoadBalancer external IP is assigned
kubectl get svc brewbase-web -n brewbase

# Inspect nftables rules for the orders-api ClusterIP
ORDERS_IP=$(kubectl get svc orders-api -n brewbase -o jsonpath='{.spec.clusterIP}')
docker exec c15-lab09-worker nft list table ip kube-proxy | grep "$ORDERS_IP"

# Scale to 0 and confirm empty EndpointSlice
kubectl scale deployment orders-api --replicas=0 -n brewbase
kubectl get endpointslices -n brewbase -l kubernetes.io/service-name=orders-api
```

## Marking table (10 points)

| Criterion | Evidence | Points |
|---|---|---|
| Services exist for all Brewbase tiers with correct selectors | `kubectl get svc -n brewbase`; `kubectl get endpointslices -n brewbase` | 3 |
| Headless Service for postgres returns pod IPs | `dig postgres-headless.brewbase.svc.cluster.local` from netshoot | 2 |
| LoadBalancer Service has an external IP; curl returns 200 | `kubectl get svc brewbase-web`; `curl http://<ip>` | 2 |
| nftables map entry for one ClusterIP is found and interpreted | `nft list table ip kube-proxy` output with annotation | 2 |
| Short explanation of what happens to in-flight connections after Service deletion | Written paragraph in notes.md | 1 |

## Common errors

- Selector label key/value mismatch: use `kubectl get pods -n brewbase --show-labels` to verify.
- Using `port` for `targetPort` or vice versa: `targetPort` must match the container's `containerPort`.
- Headless Service missing `clusterIP: None`: without it, a ClusterIP is assigned and the headless behaviour does not activate.
- Not installing cloud-provider-kind before creating the LoadBalancer Service: the external IP remains `<pending>`.

## In-flight connections after Service deletion

When a Service is deleted, the ClusterIP is immediately released and the kube-proxy rules are removed. Any new connection attempt to the old ClusterIP will fail with a connection refused or no-route error. In-flight TCP connections that were already established (tracked by conntrack) may continue until the application-level timeout fires or the socket is closed, but new connections cannot be established. DNS caches in pods hold the old ClusterIP for the CoreDNS TTL (default 30 seconds), after which queries for the Service name will fail with NXDOMAIN. The ClusterIP cannot be reused once it has been released.
