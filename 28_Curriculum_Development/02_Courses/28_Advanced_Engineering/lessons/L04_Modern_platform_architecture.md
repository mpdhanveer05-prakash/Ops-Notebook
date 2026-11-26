---
id: C28-L04
title: "Modern platform architecture"
course: C28
module: C28-M2
lesson_number: 4
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

The original Kubernetes promise was: "run your application without caring about the host". The modern platform engineering extension is: "run your platform without caring about the application's infrastructure needs". This lesson covers three architectural patterns for delivering that promise: Knative Serving for scale-to-zero HTTP workloads, vCluster for strong tenant isolation inside a shared cluster, and Kubernetes as a universal control plane (Crossplane) for provisioning cloud resources. Each pattern addresses a different platform challenge — cost (scale-to-zero), isolation (virtual clusters), and self-service (Crossplane).

## 2. Prerequisites

- C28-L01: Operating Kubernetes as a fleet
- C23-L25: Advanced platform engineering (internal developer platforms)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare platform architecture patterns (shared cluster, cluster-per-team, virtual clusters, cells) for tenancy and cost
2. Deploy Knative Serving for scale-to-zero workloads and measure cold-start latency
3. Deploy vCluster to give a tenant an isolated virtual cluster inside a shared host cluster
4. Write an Architecture Decision Record comparing the two tenancy patterns

## 4. Conceptual explanation

### Platform architecture patterns comparison

| Pattern | Isolation | Cost | Operational overhead | Best for |
|---|---|---|---|---|
| Shared cluster, shared namespace | None | Lowest | Lowest | Small team, trusted tenants |
| Shared cluster, namespace-per-tenant | Network (NetworkPolicy) + RBAC | Low | Low | Most organisations |
| Shared cluster, virtual cluster (vCluster) | Near-cluster-level (own API server) | Medium | Medium | Teams needing their own CRDs |
| Dedicated cluster per tenant | Full | High | High | Compliance domains |
| Cell-based platform | Full per cell, shared between cells in a cell | High | Medium | Large orgs, regional isolation |

### Knative Serving: scale-to-zero HTTP workloads

Knative Serving (CNCF graduated) provides HTTP serverless workloads on Kubernetes. The key capability: automatic scale to zero when no requests arrive, then scale back up (from zero) when a request arrives.

**How scale-to-zero works:**
1. No requests for a configurable idle period (default 30s) → Knative scales the deployment to 0 replicas
2. A new request arrives → it is buffered by the Knative queue proxy
3. Knative scales the deployment to 1 replica → the request is served once the pod starts (cold start)
4. Load increases → Knative autoscaler (KPA) scales up based on concurrent requests per pod

```yaml
# Knative Service for Brewbase menu service (not executed — reference)
apiVersion: serving.knative.dev/v1
kind: Service
metadata:
  name: menu-service
  namespace: brewbase
spec:
  template:
    metadata:
      annotations:
        # Scale to zero after 60 seconds of no requests
        autoscaling.knative.dev/scale-to-zero-grace-period: "60s"
        # Target 10 concurrent requests per pod
        autoscaling.knative.dev/target: "10"
        # Minimum and maximum replicas
        autoscaling.knative.dev/min-scale: "0"
        autoscaling.knative.dev/max-scale: "20"
    spec:
      containers:
        - image: brewbase/menu-service:v1.4.2
          ports:
            - containerPort: 8080
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
```

**Cold start measurement:**

```bash
# Measure cold start latency after scale-to-zero (not executed — reference)
# Wait for menu-service to scale to zero
# kubectl get pods -n brewbase  # No menu-service pods

# Time the first request (cold start)
# time curl -s http://menu-service.brewbase.svc.cluster.local/menu > /dev/null

# Warm start comparison
# time curl -s http://menu-service.brewbase.svc.cluster.local/menu > /dev/null

# Typical results for a Go service with a 128Mi image:
# Cold start: 1.2-3.0 seconds (image pull + container start + app init)
# Warm start: 5-30 milliseconds
```

**Knative traffic splitting (canary deployments):**

```yaml
# Split traffic between two revisions (not executed — reference)
apiVersion: serving.knative.dev/v1
kind: Service
metadata:
  name: menu-service
  namespace: brewbase
spec:
  traffic:
    - revisionName: menu-service-v1
      percent: 90
    - revisionName: menu-service-v2
      percent: 10
```

**When to use Knative vs always-on containers:**

| Characteristic | Use Knative | Use always-on containers |
|---|---|---|
| Traffic pattern | Sporadic, bursty | Sustained, predictable |
| Cold start tolerance | > 1 second acceptable | < 100ms required |
| Cost priority | Idle cost must be $0 | Stability over cost |
| Request rate | < 1 req/s average | > 10 req/s sustained |
| State | Stateless HTTP | Stateful or background jobs |

### vCluster: virtual clusters for tenant isolation

vCluster creates a virtual Kubernetes cluster inside a host cluster. Each vCluster has:
- Its own kube-apiserver (running as a pod in the host cluster)
- Its own etcd (or SQLite for lightweight vClusters)
- Its own RBAC, namespaces, and CRDs

From the tenant's perspective, they have a full Kubernetes cluster. From the host's perspective, the vCluster is just a pod.

```bash
# Install vCluster CLI (not executed — reference)
# curl -L -o vcluster "https://github.com/loft-sh/vcluster/releases/latest/download/vcluster-linux-amd64" && chmod +x vcluster && mv vcluster /usr/local/bin/

# Create a vCluster for a tenant (Latte team)
# vcluster create latte-team --namespace vcluster-latte

# Connect to the vCluster
# vcluster connect latte-team --namespace vcluster-latte -- bash

# Inside the vCluster (looks like a full cluster to the tenant)
# kubectl get nodes
# → Shows the same nodes as the host cluster (vCluster shares host nodes)
# kubectl create namespace my-custom-ns
# kubectl apply -f my-custom-crd.yaml  # Tenant can install their own CRDs

# Exit the vCluster context
# exit

# From the host cluster perspective (vCluster is just a pod)
# kubectl get pods -n vcluster-latte
# → NAME: latte-team-0  STATUS: Running
```

```yaml
# vCluster configuration: restrict tenant to specific resource quotas
# (vcluster.yaml, applied during creation)
# (not executed — reference)
controlPlane:
  backingStore:
    etcd:
      embedded:
        enabled: true  # Lightweight mode: no separate etcd pod
  resourceQuota:
    cpu: "4"
    memory: "8Gi"
    pods: "50"
  limitRange:
    defaultCpu: "100m"
    defaultMemory: "128Mi"
    maxCpu: "2"
    maxMemory: "2Gi"
```

**vCluster isolation model:**

vCluster provides near-cluster-level isolation:
- Tenants cannot see resources in other tenants' vClusters
- Tenants can install their own CRDs (which are scoped to their vCluster's API server)
- Tenants cannot escape to the host cluster (host kubelet and nodes are not exposed)

What vCluster does NOT provide:
- Kernel-level isolation (tenants share the same host OS kernel)
- Node isolation (tenants share host nodes; a tenant workload can compete for CPU with other tenants)

For stronger isolation (kernel-level), use dedicated clusters or kata containers.

### Crossplane: Kubernetes as a universal control plane

Crossplane (CNCF graduated) extends Kubernetes to provision and manage any cloud resource using Kubernetes custom resources and the Kubernetes reconciliation loop.

```yaml
# Crossplane Composition: define a "Brewbase Postgres Database" abstraction
# (not executed — reference)
apiVersion: apiextensions.crossplane.io/v1
kind: Composition
metadata:
  name: brewbase-postgres
spec:
  compositeTypeRef:
    apiVersion: brewbase.io/v1alpha1
    kind: BrewbasePostgres
  resources:
    - name: rds-instance
      base:
        apiVersion: rds.aws.upbound.io/v1beta1
        kind: Instance
        spec:
          forProvider:
            region: ap-south-1
            engine: postgres
            engineVersion: "16"
            instanceClass: db.t4g.medium
            dbName: brewbase
            username: brewbase
            skipFinalSnapshot: true
      patches:
        - type: FromCompositeFieldPath
          fromFieldPath: spec.size
          toFieldPath: spec.forProvider.instanceClass
          transforms:
            - type: map
              map:
                small: db.t4g.medium
                large: db.t4g.xlarge
```

```yaml
# A developer claims a Brewbase Postgres Database (self-service)
apiVersion: brewbase.io/v1alpha1
kind: BrewbasePostgres
metadata:
  name: orders-db
  namespace: orders
spec:
  size: small
  writeConnectionSecretToRef:
    name: orders-db-connection
    namespace: orders
```

Crossplane reconciles this claim into an actual RDS instance. The developer never touches the AWS console or Terraform — they submit a Kubernetes manifest to their platform team's cluster.

### Architecture Decision Record: vCluster vs dedicated cluster

```markdown
## ADR-042: Latte team tenant isolation pattern

### Context
The Latte team (12 engineers) needs to run Kubernetes workloads on the platform.
They have custom CRDs for their workflow engine that conflict with the host cluster's CRDs.
They need RBAC admin rights for their own namespace.

### Decision
Use vCluster (virtual cluster), not a dedicated cluster.

### Options evaluated

| Option | Isolation | Monthly cost | CRD support | Admin RBAC |
|---|---|---|---|---|
| Shared namespace | Low | $0 overhead | No | No |
| vCluster | Near-cluster | $5/month (extra etcd pod) | Yes (scoped to vCluster) | Yes (within vCluster) |
| Dedicated EKS cluster | Full | $73/month (control plane) + nodes | Yes | Yes |

### Rationale
vCluster provides CRD isolation and admin RBAC at 1/14 the cost of a dedicated cluster.
The Latte team's compliance requirements do not require kernel-level isolation.
If compliance requirements change, the vCluster can be migrated to a dedicated cluster
by extracting its workloads to a new cluster (exit strategy: standard Kubernetes manifests).

### Cost
- vCluster overhead: ~$5/month for the embedded etcd pod
- Dedicated cluster alternative: $73/month (EKS control plane) + ~$150/month (3× t3.medium nodes)
- Saving vs dedicated cluster: ~$218/month

### Risks
- Node-level resource contention: vCluster shares host nodes; a Latte workload can starve other tenants
  → Mitigation: LimitRange and ResourceQuota on the host namespace where vCluster runs
- vCluster is not Kubernetes-native (it is a third-party tool from Loft) — verify project support SLA

### Cost owner: team = platform, cost-centre = CC-003-PLATFORM
```

## 5. Architecture and working principles

```mermaid
graph TD
    HOST["Host cluster\n(shared Kubernetes)"]
    KNATIVE["Knative Serving\n(scale-to-zero)"]
    VCLUSTER_A["vCluster: latte-team\n(own API server + CRDs)"]
    VCLUSTER_B["vCluster: espresso-team\n(own API server + CRDs)"]
    CROSSPLANE["Crossplane\n(cloud resource provisioning)"]
    AWS["AWS\n(RDS, S3, etc.)"]

    HOST --> KNATIVE
    HOST --> VCLUSTER_A
    HOST --> VCLUSTER_B
    HOST --> CROSSPLANE
    CROSSPLANE --> AWS
```

## 6. Lab: C28-LAB04 — Scale to zero and a tenant in a box

**Objective:** Install Knative Serving, run Brewbase's menu service with scale-to-zero, measure cold-start latency. Then create a vCluster for a tenant and show isolation from the host cluster.

```bash
# Part 1: Knative scale-to-zero (not executed — reference)

# Install Knative Serving
# kubectl apply -f https://github.com/knative/serving/releases/download/knative-v1.16.0/serving-crds.yaml
# kubectl apply -f https://github.com/knative/serving/releases/download/knative-v1.16.0/serving-core.yaml
# kubectl apply -f https://github.com/knative/net-kourier/releases/download/knative-v1.16.0/kourier.yaml
# kubectl patch configmap/config-network --namespace knative-serving --type merge \
#   --patch '{"data":{"ingress-class":"kourier.ingress.networking.knative.dev"}}'

# Deploy menu-service as a Knative Service
# kubectl apply -f knative-menu-service.yaml -n brewbase

# Wait for it to become Ready
# kubectl get ksvc menu-service -n brewbase

# Generate initial load (pod comes up)
# kubectl run -it --rm loadgen --image=alpine --restart=Never --namespace=brewbase -- \
#   sh -c "apk add curl; for i in $(seq 1 10); do curl -s http://menu-service.brewbase.svc.cluster.local/menu; done"

# Wait 90 seconds for scale-to-zero
# watch kubectl get pods -n brewbase  # Watch menu-service pod disappear

# Measure cold start
# time curl -s http://menu-service.brewbase.svc.cluster.local/menu > /dev/null

# Part 2: vCluster tenant isolation (not executed — reference)

# Install vCluster CLI
# vcluster create latte-team --namespace vcluster-latte

# Connect to vCluster and install a custom CRD
# vcluster connect latte-team --namespace vcluster-latte -- \
#   kubectl apply -f latte-team-custom-crd.yaml

# Verify the CRD is NOT visible in the host cluster
# kubectl get crds | grep latte
# → No results (the CRD is scoped to the vCluster)

# Verify the vCluster cannot see host cluster resources
# vcluster connect latte-team --namespace vcluster-latte -- \
#   kubectl get pods -n kube-system
# → Shows vCluster system pods, not host cluster system pods

# Write the ADR (Section 4 template) comparing vCluster vs dedicated cluster
```

**Success criteria:** Knative scales menu-service to 0 pods after 90 seconds of inactivity. Cold-start latency is measured and recorded (expected: 1-5 seconds for a container on kind). The latte-team vCluster has its own CRD installed that is not visible from the host cluster.

## 7. Real-world engineering examples

**Zalando (Knative):** Zalando uses Knative Serving for their event-triggered, bursty workloads — image resizing, PDF generation, notification dispatch. These services sit idle for most of the day and handle traffic spikes during product launches. With always-on containers, they would pay for 50 idle instances. With Knative scale-to-zero, they pay for 0 when idle. For Zalando's scale (100 million customers), the annual saving from Knative scale-to-zero on appropriate workloads exceeds €2M.

**Loft.sh (vCluster):** Loft.sh (the creator of vCluster) runs their own platform as a fleet of vClusters — giving each enterprise customer their own virtual cluster without the cost of provisioning dedicated EKS clusters. A customer's vCluster starts in under 30 seconds (versus 15 minutes for a new EKS cluster). Customer data is isolated but the host infrastructure is shared, reducing their cost per customer by 70%.

**Upbound (Crossplane):** Upbound (the company behind Crossplane) enables developer self-service at enterprises like Deutsche Telekom and Volt. Developers submit a Kubernetes manifest for the cloud resource they need (a PostgreSQL database, an S3 bucket, an SQS queue) and the platform team's Crossplane compositions provision it with correct security settings, tagging, and cost allocation — without the developer ever touching the cloud provider console or writing Terraform.

## 8. Knowledge check

1. The primary trade-off between vCluster and dedicated Kubernetes clusters for tenant isolation is:

   a) vCluster cannot run stateful workloads because its etcd is not production-grade
   b) vCluster provides near-cluster-level isolation (own API server, CRDs, RBAC) at a fraction of the cost of a dedicated cluster (one extra pod vs a full control plane and dedicated nodes), but does not provide kernel-level or node-level isolation — tenants share the host kernel and nodes; a noisy tenant workload can consume all host CPU, affecting other tenants; dedicated clusters provide full isolation but at 10-20× the cost; vCluster is the right choice when the isolation requirement is "separate namespaces and CRDs" but not "separate physical nodes or kernels"
   c) vCluster requires a dedicated node pool for the virtual API server
   d) vCluster cannot be used with Helm and requires all resources to be deployed via kubectl apply

2. Knative Serving's scale-to-zero feature is most cost-effective when:

   a) The workload processes background jobs that run for more than 5 minutes
   b) The workload handles HTTP traffic that is sporadic or bursty and can tolerate cold-start latency of 1-5 seconds — a service that processes 10 requests per day during office hours but zero at night is idle 70% of the time; with always-on containers, you pay for 100% of the capacity; with Knative scale-to-zero, you pay only during the 30% of time when requests are flowing; the break-even depends on cold-start tolerance; if users cannot tolerate > 500ms latency and the container takes 2 seconds to cold-start, Knative is not suitable (use always-on with minimum replicas instead)
   c) The workload uses TCP connections rather than HTTP (Knative Serving works better with TCP)
   d) The service has extremely high and predictable traffic (Knative scales fastest at high load)

3. Crossplane's core design principle ("Kubernetes as a universal control plane") means:

   a) All cloud provider APIs are proxied through the Kubernetes API server
   b) Cloud resources (RDS instances, S3 buckets, GCP Cloud SQL) are expressed as Kubernetes custom resources and managed by the Kubernetes reconciliation loop — a Crossplane controller watches for `kind: Instance` resources and creates or deletes the corresponding RDS instance to match; developers use `kubectl apply` to claim resources; the platform team defines Compositions that abstract cloud provider specifics behind a team-friendly API (like `kind: BrewbasePostgres`); this brings cloud provisioning into the same GitOps workflow as application deployment, with version control, review, and audit through the same tools
   c) Crossplane replaces Terraform by converting all Terraform files to Kubernetes YAML
   d) All workloads must run in the cloud provider's Kubernetes service (EKS, GKE, AKS) to use Crossplane

4. The cell-based platform pattern addresses which limitation of a simple hub-and-spoke multi-cluster model?

   a) Hub-and-spoke clusters do not support Kubernetes network policies
   b) The hub cluster becomes a single point of failure for all application deployments — if the management cluster (hub) has an outage, Argo CD cannot deploy to any spoke cluster; a cell-based architecture splits the fleet into independent cells, each with their own management cluster and workload clusters; a cell failure affects only the applications in that cell; cells also map naturally to geographic regions (cell = one AWS region) where compliance requires that management traffic not cross regional boundaries; the trade-off is higher operational complexity — each cell must be independently managed, monitored, and upgraded
   c) Hub-and-spoke does not support multi-cloud deployments
   d) Hub-and-spoke clusters require all tenants to be on the same Kubernetes minor version

**Answers:** 1-b, 2-b, 3-b, 4-b

## 9. Practical assignment

1. Install Knative Serving on a kind cluster using the Kourier networking layer. Deploy Brewbase's menu service as a Knative Service with `minScale: 0` and `maxScale: 10`. Wait for it to scale to zero. Measure the cold-start latency by timing the first HTTP request after scale-to-zero. Compare to warm-start latency. Report: cold-start time, warm-start time, and the trade-off between `minScale: 0` (cost-optimal) and `minScale: 1` (latency-optimal) for this service.
2. Create two vClusters (latte-team and espresso-team) in the same host cluster. Install a custom CRD in the latte-team vCluster. Verify: (a) the CRD is not visible in the espresso-team vCluster; (b) the CRD is not visible in the host cluster; (c) resources created in latte-team are not visible in espresso-team. Apply a ResourceQuota on the host namespace where latte-team's vCluster runs (limit to 4 CPU, 8 Gi memory). Verify that the vCluster enforces this limit.
3. Write an Architecture Decision Record for the following scenario: "The Brewbase team needs to give each of its three product squads (Latte, Espresso, Cold Brew) their own Kubernetes environment. Each squad wants admin RBAC and to install their own Helm charts. The platform team's budget allows $200/month total for squad infrastructure." Compare three options (shared namespaces, vClusters, dedicated EKS clusters) with cost estimates and isolation analysis.

## 10. Lesson summary

Modern platform architecture patterns address three distinct needs: Knative Serving for scale-to-zero HTTP workloads (cost savings of 70%+ for bursty services, at the cost of cold-start latency); vCluster for tenant isolation with CRDs and admin RBAC at near-zero cost overhead (one pod per vCluster, not one cluster); Crossplane for developer self-service cloud resource provisioning via Kubernetes custom resources. Architecture Decision Records for platform choices must include a tenancy model comparison with cost per option and an explicit exit plan. vCluster is the preferred pattern for teams needing CRD isolation without compliance requiring kernel-level separation; dedicated clusters are justified only by compliance or extreme scale requirements.

## 11. Further learning

- [Knative Serving documentation](https://knative.dev/docs/serving/)
- [vCluster documentation](https://www.vcluster.com/docs/)
- [Crossplane documentation](https://docs.crossplane.io/)
- [Knative performance benchmarks](https://knative.dev/docs/concepts/performance/)
- [Platform Engineering patterns (CNCF)](https://tag-app-delivery.cncf.io/whitepapers/platforms/)
