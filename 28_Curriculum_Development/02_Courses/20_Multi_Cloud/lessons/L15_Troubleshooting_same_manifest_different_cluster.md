---
id: C20-L15
title: "Troubleshooting: same manifest, different cluster"
course: C20
module: C20-M5
lesson_number: 15
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

A deployment that works in the development cluster and fails in production is one of the most common multi-cluster problems, and also one of the most frustrating, because the manifest is identical. The fault is in the cluster's configuration — a missing storage class, a stricter Pod Security Admission level, an unsupported node architecture, or a missing gateway class. This lesson starts from a Brewbase fleet with four injected faults and teaches the diagnostic method for each.

## 2. Prerequisites

- C20-L14: Multi-cluster management and federation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose workloads that run on one cluster and fail on another because of provider-specific differences
2. Fix the manifests or overlays so both clusters run the workload without forking
3. Add pre-deployment checks that catch these differences before deployment

## 4. Conceptual explanation

### Fault 1: Missing storage class

Symptom: `PersistentVolumeClaim` stays `Pending`. Pod stays `Pending` with `no volume plugin matched`.

Diagnosis:
```bash
kubectl --context cluster-b get pvc -n brewbase
# STATUS: Pending

kubectl --context cluster-b describe pvc orders-db-data -n brewbase
# Events: "no volume plugin matched" or "no matching provisioner"

kubectl --context cluster-b get storageclass
# Shows available storage classes — the requested class is missing
```

Fix: Add a Kustomize overlay patch that maps the app's requested storage class to the cluster's available one:
```yaml
# overlays/cluster-b/storage-patch.yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: orders-db-data
spec:
  storageClassName: standard-rwo  # the class that exists on cluster-b
```

### Fault 2: Missing gateway class

Symptom: `Gateway` resource stays in `Pending` state. `HTTPRoute` does not get an address.

Diagnosis:
```bash
kubectl --context cluster-b get gateway -n brewbase
# STATUS: Pending — "No matching GatewayClass"

kubectl --context cluster-b get gatewayclass
# Shows installed gateway classes — the one in the manifest is missing
```

Fix: Override the `gatewayClassName` in the overlay. Do not fork the base manifest.

### Fault 3: Single-architecture images on mixed-architecture nodes

Symptom: Pod stays `Pending` with `no nodes available to schedule pods` or CrashLoopBackOff with exec format error.

Diagnosis:
```bash
kubectl --context cluster-b get pod web-xxx -n brewbase -o jsonpath='{.status.conditions}'
# message: "0/2 nodes are available: 2 Insufficient cpu, 2 node(s) didn't match Pod's node affinity/selector"
# Or, after scheduling:
kubectl --context cluster-b logs web-xxx -n brewbase
# exec /usr/bin/server: exec format error

# Check node architectures
kubectl --context cluster-b get nodes -o jsonpath='{.items[*].status.nodeInfo.architecture}'
# "arm64" — but the image was built only for amd64
```

Fix: Build multi-arch images with `docker buildx`:
```bash
docker buildx build \
  --platform linux/amd64,linux/arm64 \
  --tag registry/brewbase/web:1.0 \
  --push .
```

If multi-arch is not an option: add a node selector overlay to schedule only on amd64 nodes.

### Fault 4: Stricter Pod Security Admission level

Symptom: Pod is rejected with `forbidden: violates PodSecurity "restricted:latest"`.

Diagnosis:
```bash
kubectl --context cluster-b describe pod web-xxx -n brewbase
# "violates PodSecurity "restricted:latest": allowPrivilegeEscalation != false"

# Check the namespace's Pod Security Admission labels
kubectl --context cluster-b get namespace brewbase \
  -o jsonpath='{.metadata.labels}' | jq .
# "pod-security.kubernetes.io/enforce": "restricted"
# Dev cluster may have "baseline" or no label
```

Fix: Update the manifest to comply with the `restricted` policy:
```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 1000
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  seccompProfile:
    type: RuntimeDefault
  capabilities:
    drop: ["ALL"]
```

This should be in the base manifest — it's a security best practice, not a cluster-specific hack. The dev cluster was just lenient.

## 5. Architecture and working principles

```mermaid
flowchart TD
    SYMPTOM["Pod Pending or\nCrashLoopBackOff\non cluster-b"]

    PVC{PVC\nPending?}
    PVC_YES[Missing StorageClass —\nkubectl get storageclass\nadd overlay patch]
    PVC_NO[PVC OK]

    GW{Gateway\nPending?}
    GW_YES[Missing GatewayClass —\nkubectl get gatewayclass\nadd overlay patch]
    GW_NO[Gateway OK]

    ARCH{exec format\nerror in logs?}
    ARCH_YES[Architecture mismatch —\ncheck node arch\nbuild multi-arch image]
    ARCH_NO[Architecture OK]

    PSA{forbidden:\nviolates PodSecurity?}
    PSA_YES[PSA level stricter —\nadd securityContext\nto base manifest]
    PSA_NO[All checks OK:\ncheck events and describe]

    SYMPTOM --> PVC
    PVC -- Yes --> PVC_YES
    PVC -- No --> PVC_NO
    PVC_NO --> GW
    GW -- Yes --> GW_YES
    GW -- No --> GW_NO
    GW_NO --> ARCH
    ARCH -- Yes --> ARCH_YES
    ARCH -- No --> ARCH_NO
    ARCH_NO --> PSA
    PSA -- Yes --> PSA_YES
    PSA -- No --> PSA_NO

    style SYMPTOM fill:#ea4335,color:#fff
    style PVC_YES fill:#fbbc04,color:#000
    style GW_YES fill:#fbbc04,color:#000
    style ARCH_YES fill:#fbbc04,color:#000
    style PSA_YES fill:#fbbc04,color:#000
    style PSA_NO fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The arm64 cluster that broke the pipeline:** A team deployed a new cost-optimised cluster with ARM64 nodes (AWS Graviton). Their CI pipeline built single-arch amd64 images. All pods on the new cluster crashed on startup with `exec format error`. The team had not checked node architectures before deploying. The fix — switching to multi-arch builds with `docker buildx` — took one day but required retesting all container images. Post-incident: the CI pipeline was updated to build multi-arch by default for all images, and the pre-deployment checklist now includes "verify image manifests include all cluster node architectures."

**The PSA level that only enforced in production:** A startup set `pod-security.kubernetes.io/enforce=baseline` in development and `restricted` in production. A new microservice was deployed and tested in development (passed baseline). On the first production deploy, the pod was rejected with PSA violations: missing `seccompProfile`, `allowPrivilegeEscalation` not false, and running as root. The engineer had to patch the Deployment, re-test in development (now tighter), and redeploy. Post-incident: all clusters, including development, enforce `restricted`. Security context is validated in CI before cluster deployment.

**The gateway class that nobody documented:** A platform team deployed two clusters: one with Nginx-based Ingress (using `ingressClassName: nginx`), one with the AWS Load Balancer Controller (using `gatewayClassName: aws`). A developer deployed a new service with `gatewayClassName: nginx`. It worked in cluster 1; in cluster 2, the Gateway stayed Pending. The developer did not know the clusters used different gateway classes. The fix was a Kustomize overlay, but the root cause was missing cluster capability documentation. Post-incident: a cluster capability manifest (storage classes, gateway classes, available node architectures) is published in the internal developer portal.

## 7. Technical demonstration

```bash
# This lab starts from a broken Karmada fleet
bash labs/LAB15_fleet_broken/setup_broken_state.sh

# --- Check all pod and PVC statuses ---
for ctx in kind-cluster-aws kind-cluster-gcp; do
  echo "=== $ctx ==="
  kubectl --context $ctx get pods,pvc -n brewbase -o wide
  echo ""
done

# --- FAULT 1: Missing storage class ---
kubectl --context kind-cluster-gcp describe pvc -n brewbase | grep -A5 "Events:"
kubectl --context kind-cluster-gcp get storageclass

# Fix: apply storage class overlay
cat > labs/LAB15_fleet_broken/overlays/cluster-gcp/storage-patch.yaml << 'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: orders-db-data
spec:
  storageClassName: standard-rwo
EOF

# --- FAULT 2: Missing gateway class ---
kubectl --context kind-cluster-gcp get gateway -n brewbase
kubectl --context kind-cluster-gcp get gatewayclass

# Fix: add gateway class overlay
cat > labs/LAB15_fleet_broken/overlays/cluster-gcp/gateway-patch.yaml << 'EOF'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: brewbase-gw
spec:
  gatewayClassName: nginx  # available on this cluster
EOF

# --- FAULT 3: Architecture mismatch ---
kubectl --context kind-cluster-gcp logs -n brewbase -l app=web --tail=5
# "exec format error"
kubectl --context kind-cluster-gcp get nodes -o jsonpath='{.items[*].status.nodeInfo.architecture}'

# Fix: add node selector overlay until multi-arch images are built
cat > labs/LAB15_fleet_broken/overlays/cluster-gcp/arch-patch.yaml << 'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
spec:
  template:
    spec:
      nodeSelector:
        kubernetes.io/arch: amd64
EOF

# --- FAULT 4: PSA violation ---
kubectl --context kind-cluster-gcp get namespace brewbase \
  -o jsonpath='{.metadata.labels}' | jq .

kubectl --context kind-cluster-gcp describe pod -n brewbase -l app=orders-api | grep -A5 "Warning"

# Fix: add security context to base manifest (this is a base fix, not overlay)
# Edit k8s/base/orders-api-deployment.yaml to add:
# securityContext:
#   runAsNonRoot: true
#   allowPrivilegeEscalation: false
#   readOnlyRootFilesystem: true

# --- Validate after fixes ---
kubectl --context karmada apply -k labs/LAB15_fleet_broken/overlays/cluster-gcp/

# Wait and check
sleep 30
for ctx in kind-cluster-aws kind-cluster-gcp; do
  echo "=== $ctx ==="
  kubectl --context $ctx get pods -n brewbase
done
```

## 8. Hands-on lab

See [labs/LAB15_fleet_broken/README.md](../labs/LAB15_fleet_broken/README.md).

**Setup:** A setup script deploys Brewbase to the federated fleet with four faults: missing storage class on cluster-gcp, wrong gateway class, arm64 node labels incompatible with amd64-only images, and a PSA `restricted` level on cluster-gcp's namespace.

**Goal:** Starting from "web is Pending on cluster-gcp and orders-api is rejected", diagnose all four faults, fix each using overlays (not by forking the base manifest), add a pre-deployment check, and write an incident note.

**Success criteria:**
- All pods Running on both clusters
- Fixes in overlays, not in the base manifest (except the PSA fix, which belongs in base)
- Pre-deployment check script validates storage class, gateway class, node architecture, and PSA level before applying
- Incident note naming each fault, root cause, fix, and prevention

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Forking the base manifest | Two diverging codebases; patches no longer apply to both | Use overlays; never fork |
| Adding PSA fix to overlay instead of base | PSA compliance only on cluster-gcp; dev cluster still runs insecure | PSA compliance belongs in the base manifest — it's a security requirement everywhere |
| Adding node selector as a permanent fix | arm64 nodes unused; cost inefficiency | Build multi-arch images; remove the node selector |
| Applying overlays before the StorageClass exists | PVC immediately Pending again | Verify the StorageClass exists on the target cluster before deploying |

## 10. Best practices

1. **Publish a cluster capability manifest** — storage classes, gateway classes, node architectures, and PSA enforcement level for each cluster; available in the developer portal.
2. **Write a pre-deployment check script** — validate that the manifest's required resources (storage classes, gateway classes) exist on the target cluster before deploying.
3. **Fix PSA violations in the base manifest** — PSA compliance is a security requirement, not a per-cluster quirk; non-compliant workloads should not reach any cluster.
4. **Build multi-arch images by default** — `docker buildx --platform linux/amd64,linux/arm64` adds minimal build time and future-proofs against ARM clusters.
5. **Never fork base manifests** — a fork that solves today's problem creates tomorrow's maintenance burden; always use overlays.

## 11. Knowledge check

1. A PersistentVolumeClaim is `Pending` on one cluster but `Bound` on another. The most likely cause is:
   a) The pod using the PVC has insufficient CPU requests
   b) The requested `storageClassName` does not exist on the failing cluster
   c) The PVC access mode (`ReadWriteOnce`) is not supported
   d) The PVC's capacity request is too large for available nodes

2. A pod crashes with `exec format error`. This means:
   a) The container's entrypoint command is not executable
   b) The container image was built for a different CPU architecture than the node
   c) The container image is corrupted
   d) The pod's security context prevents execution

3. A namespace with `pod-security.kubernetes.io/enforce=restricted` requires that all pods:
   a) Run with any security context configuration
   b) Meet the `restricted` Pod Security Standard: non-root, no privilege escalation, seccomp profile, dropped capabilities
   c) Have a pod disruption budget configured
   d) Run only on nodes with the `restricted=true` label

4. The correct place to fix a Pod Security Admission violation is:
   a) In a Kustomize overlay that only applies to the strict cluster
   b) In the base manifest, so all clusters get compliant workloads
   c) In the namespace label, by reducing the enforcement level
   d) In the Karmada OverridePolicy, so the PSA check is bypassed

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a pre-deployment check script (`preflight-check.sh`) that accepts a Kubernetes context and a manifest directory. It should verify: (a) all StorageClass references in PVCs exist on the target cluster, (b) all gatewayClassName references exist on the target cluster, (c) all container images are available for all node architectures, (d) all namespace PSA levels are known. Exit non-zero with a clear error message for each missing resource.
2. Research the Kubernetes Pod Security Standards levels (privileged, baseline, restricted). List the specific requirements for `restricted` that most commonly cause legacy workloads to fail. For each, write the minimum security context configuration needed to comply.
3. Write an architecture decision record for adopting multi-arch images in Brewbase CI. Include: context (ARM clusters are cost-effective), decision (build amd64 + arm64 by default), consequences (CI build time increase ~20%), and alternatives considered.

## 13. Lesson summary

Same manifest, different cluster failures are caused by cluster-specific configuration differences: missing storage classes, missing gateway classes, unsupported node architectures, and stricter Pod Security Admission levels. The diagnostic method is: check pod events and status first, then check the cluster's available resources (storage classes, gateway classes, node labels). Fix provider-specific differences with Kustomize overlays — never fork the base manifest. PSA violations belong in the base manifest, not an overlay, because security compliance should apply to all clusters. Build multi-arch images to support both amd64 and arm64 nodes. Add a pre-deployment check script to catch these failures before deployment.

## 14. Further learning

- [Kubernetes Pod Security Standards](https://kubernetes.io/docs/concepts/security/pod-security-standards/) — privileged, baseline, and restricted requirements
- [docker buildx multi-arch](https://docs.docker.com/build/building/multi-platform/) — multi-platform image builds
- [Kustomize patches](https://kubectl.docs.kubernetes.io/references/kustomize/kustomization/patches/) — strategic merge and JSON 6902 patches
- [Gateway API](https://gateway-api.sigs.k8s.io/) — HTTPRoute and GatewayClass
- [Kubernetes: Troubleshooting PVCs](https://kubernetes.io/docs/tasks/debug/debug-application/debug-running-pod/) — PVC and volume debugging
