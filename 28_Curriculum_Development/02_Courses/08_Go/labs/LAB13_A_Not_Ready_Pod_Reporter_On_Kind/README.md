# LAB13 — A not-ready pod reporter on kind

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L13 Talking to Kubernetes with client-go  
**Tier:** local-k8s | **Automation:** manual | **Duration:** ~90 min

## Scenario

The Brewbase orders-api has a readiness probe bug that fires under load. The on-call engineer wants a tool — `podwatch` — that lists pods not Ready or restarting and watches for new failures in real time.

## Setup

```bash
# Create the kind cluster (config provided)
kind create cluster --name brewbase --config kind-config.yaml

# Apply Brewbase service manifests
kubectl apply -f manifests/

# Verify pods are running
kubectl get pods -n brewbase
```

## Part 1: Run from your laptop with kubeconfig

```bash
go run ./cmd/podwatch --namespace brewbase
```

Expected output (all healthy):
```
NAMESPACE   POD                            READY   RESTARTS
brewbase    orders-api-7d9f4b8-xk2lm      true    0
brewbase    inventory-api-5c8b6f-9p3nq    true    0
```

## Part 2: Trigger a readiness failure

```bash
# Patch the deployment to set DROP_READINESS=1
kubectl set env deployment/orders-api -n brewbase DROP_READINESS=1

# Watch podwatch output — it should detect the failure within 10 seconds
go run ./cmd/podwatch --namespace brewbase --watch
```

Expected output:
```
NOT READY: orders-api-7d9f4b8-new-pod  (reason: ReadinessFailed)
```

## Part 3: Deploy in-cluster with a least-privilege ServiceAccount

```bash
# Apply RBAC
kubectl apply -f rbac/

# Build the in-cluster binary
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o ./bin/podwatch-linux ./cmd/podwatch

# Load the image into kind and deploy
kind load docker-image podwatch:latest --name brewbase
kubectl apply -f deployment/podwatch.yaml

# Check in-cluster output
kubectl logs -n brewbase deployment/podwatch -f
```

## Verification

```bash
# Confirm least privilege
kubectl auth can-i delete pods \
  --as=system:serviceaccount:brewbase:podwatch \
  -n brewbase
# Expected: no

kubectl auth can-i list pods \
  --as=system:serviceaccount:brewbase:podwatch \
  -n brewbase
# Expected: yes
```

## Success criteria

- [ ] `DROP_READINESS=1` on orders-api detected within 10 seconds in `--watch` mode
- [ ] In-cluster binary logs failures correctly
- [ ] `kubectl auth can-i delete pods` returns `no` for the ServiceAccount
- [ ] `go test -race ./...` passes

## Hints

See `exercises/L13_hints.md` in the lessons directory.
