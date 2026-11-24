---
id: C20-L13
title: "Portability layers and their limits"
course: C20
module: C20-M5
lesson_number: 13
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Containers are portable. Kubernetes is portable. The claim that a containerised application can move between clouds is technically true at the container layer and practically untrue at every layer above it. This lesson tests portability claim by claim — deploying Brewbase to two clusters configured to behave like different cloud providers, keeping a difference log, and writing an exit plan. The result is a portability scorecard: what travels unchanged, what needs adapting, and what must be rebuilt from scratch.

## 2. Prerequisites

- C20-L02: Architecture patterns and ADRs
- C15-L03: Kubernetes Deployments, Services and storage

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Classify each Brewbase dependency as portable, portable with effort, or provider-bound
2. Design a Terraform module structure with a common interface and provider-specific implementations
3. Deploy Brewbase to two differently configured clusters with Kustomize overlays
4. Write an exit plan with effort, data transfer cost, and contractual steps for leaving a provider

## 4. Conceptual explanation

### What containers and Kubernetes make portable

**Truly portable (move unchanged):**
- Container images (assuming multi-arch builds for amd64/arm64)
- Kubernetes Deployment, StatefulSet, ConfigMap, Secret YAML
- Kubernetes Service (ClusterIP type only)
- Application code and configuration not referencing cloud-specific APIs

**Portable with effort (needs adapting):**
- Kubernetes Service (LoadBalancer type) — provider-specific annotations change
- Storage: `StorageClass` names differ (`gp3` vs `premium-rwo` vs `standard-rwo`)
- Gateway API implementations — HTTPRoute syntax is standard, but `gatewayClassName` values differ
- Container registry references — `123456789.dkr.ecr.us-east-1.amazonaws.com/brewbase:1.0` vs `gcr.io/project/brewbase:1.0`
- DNS and cert-manager annotations

**Provider-bound (cannot transfer directly):**
- Managed databases (RDS, Cloud SQL, Azure Database) — schema + data export/import required
- Cloud IAM roles and annotations (`eks.amazonaws.com/role-arn` vs `iam.gke.io/gcp-service-account`)
- Cloud-specific Kubernetes operators (AWS Load Balancer Controller, GCP Config Connector)
- Storage volumes created from provider-specific StorageClasses — data migration needed
- Cloud-specific add-ons (VPC CNI, kube-proxy replacements with provider tuning)

### Terraform module structure for portability

A portable IaC design uses a common interface (variable and output names) with provider-specific implementations:

```
modules/
  network/
    variables.tf       ← common interface: cidr_block, name, etc.
    outputs.tf         ← common outputs: vpc_id, subnet_ids
    aws/
      main.tf          ← AWS VPC, subnets, route tables
    gcp/
      main.tf          ← GCP VPC, subnets
  
  cluster/
    variables.tf       ← node_count, machine_type, etc.
    outputs.tf         ← kubeconfig, cluster_endpoint
    aws/
      main.tf          ← EKS
    gcp/
      main.tf          ← GKE
```

The root module selects the provider module with `count` or `for_each`:
```hcl
module "network" {
  source = var.cloud_provider == "aws" ? "./modules/network/aws" : "./modules/network/gcp"
  cidr_block = var.cidr_block
  name       = var.environment
}
```

### Kustomize overlays for multi-cluster differences

Kustomize overlays allow a base manifest to be specialised per cluster without forking:

```
k8s/
  base/
    deployment.yaml
    service.yaml
    kustomization.yaml
  overlays/
    cluster-aws/
      storage-patch.yaml   ← storageClassName: gp3
      gateway-patch.yaml   ← gatewayClassName: aws
      kustomization.yaml
    cluster-gcp/
      storage-patch.yaml   ← storageClassName: standard-rwo
      gateway-patch.yaml   ← gatewayClassName: gke-l7-global-external-managed
      kustomization.yaml
```

### Exit planning (EU Data Act and egress waivers)

The EU Data Act (2024) requires cloud providers to offer:
- Egress waiver for data transferred when switching providers (waiver until end of 2027, then structured charges)
- Switching assistance (technical support for the migration)
- Contractual portability clauses

An exit plan must include:
1. **Data inventory:** Which managed services hold data, how much, and in what format
2. **Export procedure:** How to export data from each managed service (pg_dump, S3 export, etc.)
3. **Migration effort estimate:** Engineering time to redeploy the application to the target provider
4. **Egress cost estimate:** Data transfer cost at published rates (or under EU Data Act waiver)
5. **Contractual notice period:** How much notice is required to terminate the cloud contract

## 5. Architecture and working principles

```mermaid
graph LR
    subgraph "Base manifests"
        BASE[k8s/base/\ndeployment.yaml\nservice.yaml\nkustomization.yaml]
    end

    subgraph "AWS overlay\nkind cluster 1"
        OVL_AWS[storageClass: gp3\ngatewayClass: aws\nimage: ecr.amazonaws.com/...]
        K8S_AWS[Brewbase\non kind-aws]
    end

    subgraph "GCP overlay\nkind cluster 2"
        OVL_GCP[storageClass: standard-rwo\ngatewayClass: gke-l7...\nimage: gcr.io/...]
        K8S_GCP[Brewbase\non kind-gcp]
    end

    BASE -->|kustomize build overlays/cluster-aws| OVL_AWS
    OVL_AWS -->|kubectl apply| K8S_AWS

    BASE -->|kustomize build overlays/cluster-gcp| OVL_GCP
    OVL_GCP -->|kubectl apply| K8S_GCP

    style BASE fill:#4285f4,color:#fff
    style K8S_AWS fill:#ff9900,color:#000
    style K8S_GCP fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The StorageClass that doesn't exist:** A team moved a stateful workload to a new provider. The PersistentVolumeClaim manifests requested `storageClassName: gp3` (an AWS EBS storage class). On GKE, `gp3` does not exist. The PVCs remained `Pending`. The fix was straightforward — a Kustomize overlay patching the storage class — but the team had not inventoried storage class dependencies before the migration. Lesson: storage classes are a provider-specific dependency; always include them in the portability assessment.

**The IAM annotation migration:** A team migrated a Kubernetes workload from EKS to GKE. The workload used an IRSA (IAM Roles for Service Accounts) annotation: `eks.amazonaws.com/role-arn: arn:aws:iam::...`. On GKE, the equivalent is `iam.gke.io/gcp-service-account: name@project.iam.gserviceaccount.com`. The service account annotation schema is entirely different, and the backing roles and policies must be recreated in GCP IAM. A patch in a Kustomize overlay handled the annotation change, but recreating the GCP service account and workload identity binding required new Terraform.

**The database that cost $50K to export:** A startup stored 2 TB of time-series data in a provider-specific time-series database service. When evaluating a provider switch, they calculated the egress cost: $0.09/GB × 2048 GB = $184 in direct egress, plus the time-series export format was proprietary — it required a 3-week engineering effort to transform the data into the format the target service accepted. The EU Data Act egress waiver only applied to data transferred out of the EU; the startup's data was in US regions. Total switching cost: $184 egress + $45,000 engineering = $45,184. Lesson: proprietary data services are the highest-cost portability barrier; factor exit cost into the original platform choice.

## 7. Technical demonstration

```bash
# Create two kind clusters configured as "different providers"
cat > labs/LAB13_portability/kind-aws.yaml << 'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: kind-aws
nodes:
  - role: control-plane
  - role: worker
EOF

cat > labs/LAB13_portability/kind-gcp.yaml << 'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
name: kind-gcp
nodes:
  - role: control-plane
  - role: worker
EOF

kind create cluster --config labs/LAB13_portability/kind-aws.yaml
kind create cluster --config labs/LAB13_portability/kind-gcp.yaml

# Install different StorageClass to simulate provider differences
kubectl --context kind-kind-aws apply -f - << 'EOF'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
EOF

kubectl --context kind-kind-gcp apply -f - << 'EOF'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: standard-rwo
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
EOF

# Deploy Brewbase to AWS cluster with AWS overlay
kubectl --context kind-kind-aws apply -k labs/LAB13_portability/k8s/overlays/cluster-aws/

# Deploy Brewbase to GCP cluster with GCP overlay
kubectl --context kind-kind-gcp apply -k labs/LAB13_portability/k8s/overlays/cluster-gcp/

# Verify both are running
kubectl --context kind-kind-aws get pods -n brewbase
kubectl --context kind-kind-gcp get pods -n brewbase

# Diff the actual applied manifests to find all differences
kubectl --context kind-kind-aws get all -n brewbase -o yaml > /tmp/aws-state.yaml
kubectl --context kind-kind-gcp get all -n brewbase -o yaml > /tmp/gcp-state.yaml
diff <(yq '.items[].spec' /tmp/aws-state.yaml) \
     <(yq '.items[].spec' /tmp/gcp-state.yaml) | head -50

# --- Portability scorecard ---
echo "=== Portability scorecard ==="
echo "Portable (unchanged): Deployment, ConfigMap, Secret, HPA"
echo "Portable with effort: StorageClass (overlay), Gateway annotations (overlay), image registry (overlay)"
echo "Provider-bound: IAM annotations (new Terraform required), managed database (data migration required)"
```

## 8. Hands-on lab

See [labs/LAB13_portability/README.md](../labs/LAB13_portability/README.md).

**Goal:** Deploy Brewbase to two kind clusters configured with different storage classes, Gateway implementations, registry mirrors and node labels. Keep a difference log. Write a portability scorecard classifying each dependency. Write an exit plan for switching from the "AWS cluster" to the "GCP cluster".

**Success criteria:**
- Brewbase healthy on both clusters with every difference in an overlay (no forked base manifests)
- Portability scorecard classifies all 15+ Brewbase dependencies
- Exit plan includes data migration steps, effort estimate, and egress cost calculation
- Written comparison of Kustomize overlays vs. Helm values for managing these differences

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Assuming container portability = application portability | Pods run but features break | Test the application end-to-end, not just pod readiness |
| Forking base manifests per provider | Divergent bases over time; patches apply to only one | Use Kustomize overlays; never fork the base |
| Ignoring storage class in portability assessment | PVCs stuck Pending on the target cluster | Include storage class as a required overlay |
| Forgetting IAM annotations in the portability assessment | Pods cannot access cloud resources on the target | IAM annotations are provider-bound; plan Terraform changes alongside app migration |

## 10. Best practices

1. **Classify every dependency before the first migration** — a portability assessment that takes 2 days prevents a 6-week migration incident.
2. **Never fork base manifests for provider differences** — Kustomize overlays maintain a single source of truth; forks diverge silently.
3. **Exit plan is part of architecture review** — write the exit plan at architecture review time, not at exit time; the cost of leaving is a constraint on the original decision.
4. **Test the exit plan in staging** — a written exit plan that has never been tested is a hypothesis; run a drill before you need it for real.
5. **Watch the CDKTF and Deployment Manager deprecation pattern** — provider-specific IaC tools get deprecated; build on vendor-neutral tools (Terraform/OpenTofu, Pulumi) where possible.

## 11. Knowledge check

1. A Kubernetes workload that uses `storageClassName: gp3` is:
   a) Fully portable — all Kubernetes StorageClasses are standardized
   b) Portable with effort — the StorageClass name must be patched per provider in an overlay
   c) Provider-bound — it can only run on AWS EKS
   d) Not deployable — `gp3` is not a valid StorageClass name

2. The EU Data Act (2024) egress waiver for switching cloud providers:
   a) Permanently eliminates egress charges for all data transfers
   b) Provides a temporary waiver for data transferred when switching providers, available until end of 2027
   c) Applies only to databases, not object storage or compute instances
   d) Only applies to data stored in Google Cloud, not AWS or Azure

3. A Terraform module structure for portability should:
   a) Use separate Terraform codebases for each provider with no shared code
   b) Define a common variable and output interface with provider-specific implementations
   c) Use only provider-agnostic resources (like `null_resource`) to avoid provider lock-in
   d) Copy-paste code between providers to ensure they behave identically

4. The highest-cost portability barrier when switching cloud providers is typically:
   a) Container image re-tagging and pushing to the target registry
   b) Proprietary managed data service data with large volumes or proprietary export formats
   c) Kubernetes Deployment YAML differences between providers
   d) LoadBalancer Service annotation changes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build the portability scorecard for the full Brewbase application (web frontend, orders-api, inventory-api, PostgreSQL). For each component, classify its dependencies as portable, portable with effort, or provider-bound. Include the effort estimate (hours) for each "portable with effort" dependency.
2. Write a Kustomize overlay for a hypothetical Azure cluster: AKS uses `managed-premium` for storage, `azure` for gateway class, and `aksworkload` for the IAM annotation key. Write the full overlay directory structure.
3. Research the EU Data Act switching assistance requirements. What specific obligations does the Act place on cloud providers to assist customers who are switching? What is the deadline for providers to comply?

## 13. Lesson summary

Container portability is a floor, not a ceiling. Deployment and StatefulSet manifests travel unchanged; LoadBalancer annotations, storage classes, IAM annotations, and gateway class names are provider-specific and must be managed with Kustomize overlays. Managed data services are the highest-cost portability barrier — data migration is engineering work measured in weeks and dollars. Terraform module interfaces create a common abstraction with provider-specific implementations; never share provider-specific resources across providers. Write the exit plan at architecture review time — including data volumes, egress cost, engineering effort, and contractual notice periods. The EU Data Act egress waiver reduces but does not eliminate switching costs for EU data.

## 14. Further learning

- [Kustomize documentation](https://kustomize.io/) — bases, overlays and patches
- [EU Data Act summary (European Commission)](https://digital-strategy.ec.europa.eu/en/policies/data-act) — switching and portability obligations
- [CNCF Cloud Native Landscape](https://landscape.cncf.io/) — provider-neutral alternatives for common cloud services
- [Crossplane documentation](https://docs.crossplane.io/) — Kubernetes-native abstraction for cloud resources
- [OpenTofu (Terraform fork)](https://opentofu.org/) — vendor-neutral IaC after HashiCorp licence change
