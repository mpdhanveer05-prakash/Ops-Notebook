---
id: C19-L15
title: "Provisioning GKE for Brewbase"
course: C19
module: C19-M4
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Google Kubernetes Engine (GKE) is Google Cloud's managed Kubernetes service. For Brewbase, GKE hosts the stateful and complex microservices that need more control than Cloud Run provides: custom resource definitions, multi-container pods, persistent volumes, and fine-grained pod-level autoscaling. This lesson provisions a GKE Autopilot cluster — the recommended mode for most workloads — and deploys the Brewbase backend services using a Deployment, a Service, a HorizontalPodAutoscaler, and Workload Identity for secure credential access.

## 2. Prerequisites

- C19-L05 completed: VPC networks and subnets
- C19-L12 completed: Artifact Registry with Brewbase images
- C17 or equivalent: Kubernetes fundamentals (pods, deployments, services, namespaces)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Provision a GKE Autopilot cluster with private nodes and Workload Identity enabled
2. Deploy a Brewbase service using a Deployment, ConfigMap, Secret (from Secret Manager via ESO), and Service
3. Configure Workload Identity to allow a Kubernetes ServiceAccount to impersonate a Google Cloud service account without key files
4. Apply a HorizontalPodAutoscaler based on CPU and a custom Pub/Sub metric
5. Use `kubectl` commands to describe, debug, and restart pods

## 4. Conceptual explanation

### GKE modes

| Mode | Description | When to use |
|---|---|---|
| **Autopilot** | Google manages node provisioning, sizing, and upgrades; bill per pod | Recommended for most workloads; focus on application, not nodes |
| **Standard** | You manage node pools, machine types, and autoscaling | When you need specific hardware (GPUs, NVMe), host-level access, or custom node OS |

**Autopilot** is the default recommendation. Node sizes are computed automatically; you specify pod resource requests and GKE provisions the right underlying VM.

### Private clusters

A **private cluster** has nodes without external IP addresses. The control plane is accessible via a private endpoint (VPC-internal) or through a public endpoint protected by authorised networks.

Enable private cluster at creation:
```bash
gcloud container clusters create-auto brewbase-cluster \
  --enable-private-nodes \
  --master-ipv4-cidr=172.16.0.32/28
```

Nodes require Cloud NAT for outbound internet access (or pull images from Artifact Registry via VPC endpoint).

### Workload Identity

**Workload Identity** is the recommended way for pods to authenticate to Google Cloud APIs. It binds a Kubernetes ServiceAccount (KSA) to a Google Service Account (GSA) — no key file on disk.

```
Pod → KSA → annotated binding → GSA → IAM permissions
```

Setup:
1. Enable Workload Identity on the cluster: `--workload-pool=PROJECT.svc.id.goog`
2. Create a GSA and grant it the required IAM roles
3. Allow the KSA to impersonate the GSA:
   ```bash
   gcloud iam service-accounts add-iam-policy-binding GSA_EMAIL \
     --member="serviceAccount:PROJECT.svc.id.goog[NAMESPACE/KSA_NAME]" \
     --role="roles/iam.workloadIdentityUser"
   ```
4. Annotate the KSA:
   ```bash
   kubectl annotate serviceaccount KSA_NAME \
     --namespace=NAMESPACE \
     iam.gke.io/gcp-service-account=GSA_EMAIL
   ```

### GKE Autopilot resource requests

Autopilot requires all containers to specify `resources.requests`. Containers without requests are rejected. Use realistic values:

```yaml
resources:
  requests:
    cpu: "250m"
    memory: "512Mi"
  limits:
    cpu: "1000m"
    memory: "1Gi"
```

## 5. Architecture and working principles

```mermaid
%% GKE Autopilot cluster with Workload Identity
graph TD
    POD[Brewbase API pod\nkubernetes SA: brewbase-api] -->|Workload Identity| GSA[Google SA\nbrewbase-app@project.iam]
    GSA --> SQL[Cloud SQL\nbrewbase-db]
    GSA --> SM[Secret Manager\ndb-password]
    GSA --> AR[Artifact Registry\nbrewbase/api image]

    HPA[HorizontalPodAutoscaler\nCPU: 70%] -->|scale| DEPLOY[Deployment\nbrewbase-api\nreplicas: 2-20]
    DEPLOY --> POD

    SVC[Service\ntype: ClusterIP] --> DEPLOY
    ING[Ingress / Gateway API] --> SVC

    style GSA fill:#4285f4,color:#fff
    style HPA fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The key rotation emergency:** A team stored a service account JSON key in a Kubernetes Secret (base64-encoded). When the key was compromised, they had to rotate it across 12 deployments in 3 environments simultaneously. With Workload Identity, there is no key to rotate — the IAM binding is what changes, and the new binding takes effect within seconds.

**The Autopilot cost surprise:** A team migrated from Standard GKE (3 × n1-standard-4) to Autopilot. Their pods had no `resources.requests` set — Autopilot defaulted to 0.25 vCPU and 512 MB per pod. With 50 pods spread across the cluster, Autopilot provisioned the correct underlying VMs and the cost was 40% lower than the fixed Standard nodes, which had been sized for peak load.

**The node pool upgrade outage:** A Standard GKE team upgraded node pools during peak hours. The rolling upgrade cordon-and-drained nodes faster than the Deployment's `PodDisruptionBudget` allowed, taking several pods offline simultaneously. Autopilot manages node upgrades automatically with built-in surge and drain logic, respecting PodDisruptionBudgets.

## 7. Technical demonstration

```bash
PROJECT=$(gcloud config get-value project)
REGION=us-central1
CLUSTER=brewbase-cluster

# --- Enable APIs ---
gcloud services enable \
  container.googleapis.com \
  --project="$PROJECT"

# --- Provision GKE Autopilot cluster with Workload Identity ---
gcloud container clusters create-auto "$CLUSTER" \
  --region="$REGION" \
  --network=brewbase-vpc \
  --subnetwork=app-subnet \
  --enable-private-nodes \
  --master-ipv4-cidr=172.16.0.32/28 \
  --workload-pool="$PROJECT.svc.id.goog" \
  --project="$PROJECT"
# This takes ~10 minutes

# Get credentials
gcloud container clusters get-credentials "$CLUSTER" \
  --region="$REGION" \
  --project="$PROJECT"

# --- Create namespace ---
kubectl create namespace brewbase

# --- Workload Identity setup ---
GSA="brewbase-app@$PROJECT.iam.gserviceaccount.com"
KSA="brewbase-api"
NAMESPACE="brewbase"

# Allow the KSA to impersonate the GSA
gcloud iam service-accounts add-iam-policy-binding "$GSA" \
  --member="serviceAccount:$PROJECT.svc.id.goog[$NAMESPACE/$KSA]" \
  --role="roles/iam.workloadIdentityUser" \
  --project="$PROJECT"

# Create the KSA
kubectl create serviceaccount "$KSA" --namespace="$NAMESPACE"
kubectl annotate serviceaccount "$KSA" --namespace="$NAMESPACE" \
  iam.gke.io/gcp-service-account="$GSA"

# Verify Workload Identity is working (from a pod)
kubectl run -it --rm debug \
  --image=google/cloud-sdk:slim \
  --namespace="$NAMESPACE" \
  --serviceaccount="$KSA" \
  --restart=Never \
  -- gcloud auth print-identity-token

# --- Deploy Brewbase API ---
AR_IMAGE="$REGION-docker.pkg.dev/$PROJECT/brewbase/api:latest"
kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: brewbase-api
  namespace: brewbase
spec:
  replicas: 2
  selector:
    matchLabels:
      app: brewbase-api
  template:
    metadata:
      labels:
        app: brewbase-api
    spec:
      serviceAccountName: brewbase-api
      containers:
      - name: api
        image: $AR_IMAGE
        ports:
        - containerPort: 8080
        resources:
          requests:
            cpu: "250m"
            memory: "512Mi"
          limits:
            cpu: "1000m"
            memory: "1Gi"
        readinessProbe:
          httpGet:
            path: /readyz
            port: 8080
          initialDelaySeconds: 10
          periodSeconds: 10
        livenessProbe:
          httpGet:
            path: /readyz
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 30
---
apiVersion: v1
kind: Service
metadata:
  name: brewbase-api
  namespace: brewbase
spec:
  selector:
    app: brewbase-api
  ports:
  - port: 80
    targetPort: 8080
  type: ClusterIP
EOF

# --- HorizontalPodAutoscaler ---
kubectl apply -f - <<EOF
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: brewbase-api-hpa
  namespace: brewbase
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: brewbase-api
  minReplicas: 2
  maxReplicas: 20
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
EOF

# --- Verify deployment ---
kubectl rollout status deployment/brewbase-api --namespace=brewbase
kubectl get pods --namespace=brewbase
kubectl get hpa --namespace=brewbase

# --- Useful kubectl commands for debugging ---
# kubectl describe pod POD_NAME --namespace=brewbase
# kubectl logs POD_NAME --namespace=brewbase --tail=50
# kubectl exec -it POD_NAME --namespace=brewbase -- /bin/sh
# kubectl top pods --namespace=brewbase

# --- Cleanup ---
# kubectl delete namespace brewbase
# gcloud container clusters delete "$CLUSTER" --region="$REGION" --quiet
```

## 8. Hands-on lab

See [labs/LAB15_GKE_Autopilot_for_Brewbase/README.md](../labs/LAB15_GKE_Autopilot_for_Brewbase/README.md).

**Goal:** Provision a GKE Autopilot cluster, configure Workload Identity for the brewbase-api KSA, deploy the Brewbase API Deployment with a Service and HPA, verify pods are RUNNING and the HPA is active, and clean up the cluster.

**Success criteria:**
- `kubectl get pods --namespace=brewbase` shows 2 pods `Running`
- `kubectl run --rm debug --serviceaccount=brewbase-api` can call `gcloud auth print-identity-token` successfully
- `kubectl get hpa --namespace=brewbase` shows current/desired replicas
- Cluster deleted and confirmed at lab end

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| No `resources.requests` on Autopilot | Pod rejected: `Autopilot requires resource requests` | Add CPU and memory requests to all containers |
| Workload Identity annotation missing | Pod uses wrong identity; API calls fail with 401 | Annotate KSA with `iam.gke.io/gcp-service-account` |
| Private cluster with no Cloud NAT | Nodes cannot pull images from internet | Configure Cloud NAT or use Artifact Registry via VPC endpoint |
| PodDisruptionBudget too strict | Rolling update stalls | Allow at least one pod disruption; Autopilot upgrades require this |
| Wrong container port | Service not reachable | Match `containerPort` to the port the app listens on |

## 10. Best practices

1. **Use Autopilot for new workloads** — focus on application configuration, not node management.
2. **Always use Workload Identity** — no key files in secrets or volumes; IAM controls access centrally.
3. **Set resource requests on all containers** — required for Autopilot; also needed for HPA to function accurately.
4. **Define readiness and liveness probes** — without probes, Kubernetes sends traffic to pods before they are ready.
5. **Use namespaces to isolate teams and environments** — apply RBAC per namespace; limit cross-namespace access.
6. **Define PodDisruptionBudgets for all production Deployments** — prevents cluster maintenance from taking too many replicas offline simultaneously.

## 11. Knowledge check

1. GKE Autopilot:
   a) Requires you to manage and size node pools manually
   b) Provisions nodes automatically based on pod resource requests; you manage only pods
   c) Does not support Workload Identity
   d) Is only available in a single zone

2. Workload Identity binds:
   a) A node's default service account to a Kubernetes namespace
   b) A Kubernetes ServiceAccount to a Google Cloud service account via IAM
   c) An API key to a pod's environment variables
   d) A Secret to a Deployment's volumes

3. A HorizontalPodAutoscaler scales:
   a) Pod CPU and memory limits
   b) The number of replicas in a Deployment or StatefulSet based on a target metric
   c) The underlying node pool size
   d) Cloud Run service instances from Kubernetes

4. A private GKE cluster requires this for pods to pull images from the internet:
   a) An external IP on each node
   b) A firewall rule allowing egress from nodes
   c) Cloud NAT configured for the node subnet, or Artifact Registry served via a VPC endpoint
   d) The control plane's authorised networks whitelist

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Apply a **PodDisruptionBudget** for the `brewbase-api` Deployment requiring at least 1 pod available. Trigger a rolling update and verify the PDB prevents simultaneous unavailability.
2. Configure the HPA with a **custom metric** from Pub/Sub (unacknowledged message count on `order-events`). Use the Cloud Monitoring adapter or KEDA (Kubernetes Event-driven Autoscaling).
3. Deploy a second Brewbase service (`brewbase-menu-api`) in the same namespace and configure a **NetworkPolicy** that allows only `brewbase-api` to reach `brewbase-menu-api` on port 80, blocking all other pods.

## 13. Lesson summary

GKE Autopilot is the recommended mode for new clusters — node provisioning is managed by Google based on pod resource requests. Enable private nodes for security; configure Cloud NAT for outbound internet access from nodes. Workload Identity binds a Kubernetes ServiceAccount to a Google Cloud service account via IAM — no key files. All containers in Autopilot must specify resource requests. ReadinessProbe and livenessProbe define pod health; HPA scales replica count on CPU or custom metrics. Use PodDisruptionBudgets to protect production Deployments during cluster maintenance.

## 14. Further learning

- [GKE Autopilot overview](https://cloud.google.com/kubernetes-engine/docs/concepts/autopilot-overview) — node management, pricing, and limitations
- [Workload Identity](https://cloud.google.com/kubernetes-engine/docs/how-to/workload-identity) — setup and troubleshooting
- [HorizontalPodAutoscaler](https://cloud.google.com/kubernetes-engine/docs/concepts/horizontalpodautoscaler) — CPU, memory, and custom metric scaling
- [Private clusters](https://cloud.google.com/kubernetes-engine/docs/how-to/private-clusters) — control plane access, master authorised networks
- [PodDisruptionBudgets](https://kubernetes.io/docs/concepts/workloads/pods/disruptions/) — protecting availability during node maintenance
