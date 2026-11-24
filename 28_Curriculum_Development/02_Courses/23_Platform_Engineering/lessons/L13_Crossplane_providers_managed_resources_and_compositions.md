---
id: C23-L13
title: "Crossplane providers, managed resources and compositions"
course: C23
module: C23-M4
lesson_number: 13
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Crossplane extends Kubernetes with infrastructure APIs. This lesson teaches the Crossplane 2.x model — providers, managed resources, XRDs, compositions, and composition function pipelines — by building the `BrewbaseDatabase` API that platform teams expose to developers on the Brewbase Kubernetes cluster.

## 2. Prerequisites

- C23-L12: Self-service infrastructure models
- C15-L19: Kubernetes operators and CRDs

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install Crossplane on a kind cluster and configure a provider
2. Write a composite resource definition (XRD) and a composition that provisions in-cluster PostgreSQL
3. Use composition function pipelines to inject platform conventions into composed resources
4. Understand the lifecycle of a composite resource from creation to deletion

## 4. Conceptual explanation

### Crossplane architecture (2.x)

```
┌─────────────────────────────────────────────────────────────────┐
│  Kubernetes cluster (kind, brewbase-platform)                   │
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐  │
│  │  Crossplane core                                         │  │
│  │  - Manages providers, functions, configurations          │  │
│  │  - Reconciles CompositeResources and Claims              │  │
│  └──────────────────────────────────────────────────────────┘  │
│                                                                 │
│  ┌────────────────┐   ┌────────────────┐   ┌────────────────┐  │
│  │ Provider       │   │ Function        │   │ XRD            │  │
│  │ provider-helm  │   │ function-patch- │   │ BrewbaseDB     │  │
│  │ (provisions    │   │ and-transform   │   │ (the API       │  │
│  │  Helm releases)│   │ (composition    │   │  teams use)    │  │
│  └────────────────┘   │  logic)         │   └────────────────┘  │
│                       └────────────────┘                        │
└─────────────────────────────────────────────────────────────────┘
```

**Key Crossplane 2.x concepts:**

| Concept | What it is | Analogy |
|---|---|---|
| **Provider** | A controller that knows how to provision a specific kind of infrastructure (Helm, AWS, GCP) | A database driver |
| **Managed Resource (MR)** | A Kubernetes resource that maps 1:1 to a cloud/infra resource; owned by the provider | A raw SQL table |
| **CompositeResourceDefinition (XRD)** | Defines the custom API that teams use (`BrewbaseDatabase`) | A database view |
| **Composition** | Specifies how a composite resource is fulfilled (which MRs to create) | A stored procedure |
| **CompositeResource (XR)** | An instance of an XRD | A query result |
| **Claim** | A namespace-scoped version of an XR that teams create | A row that teams can see |
| **Function** | A pipeline step in a composition (replaces patch-and-transform inline) | A middleware |

### Installing Crossplane on kind

```bash
# Add Crossplane Helm repository
helm repo add crossplane-stable https://charts.crossplane.io/stable
helm repo update

# Install Crossplane (2.x)
helm install crossplane crossplane-stable/crossplane \
  --namespace crossplane-system \
  --create-namespace \
  --version 2.0.0

# Verify installation
kubectl get pods -n crossplane-system
# Expected: crossplane-*, crossplane-rbac-manager-* Running
```

### Installing the Helm provider for in-cluster provisioning

The Brewbase platform uses `provider-helm` to provision in-cluster databases (Helm releases) from Crossplane compositions. This avoids a cloud dependency for the lab environment.

```yaml
# crossplane/providers/provider-helm.yaml
apiVersion: pkg.crossplane.io/v1
kind: Provider
metadata:
  name: provider-helm
spec:
  package: xpkg.upbound.io/crossplane-contrib/provider-helm:v0.19.0
  runtimeConfigRef:
    name: provider-helm-runtime
---
apiVersion: pkg.crossplane.io/v1beta1
kind: DeploymentRuntimeConfig
metadata:
  name: provider-helm-runtime
spec:
  serviceAccountTemplate:
    metadata:
      name: provider-helm
---
# Grant the provider cluster-admin (acceptable for lab; scope down in production)
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: provider-helm-admin
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: cluster-admin
subjects:
  - kind: ServiceAccount
    name: provider-helm
    namespace: crossplane-system
```

```bash
kubectl apply -f crossplane/providers/provider-helm.yaml

# Wait for provider to be installed and healthy
kubectl wait provider/provider-helm --for=condition=Installed --timeout=120s
kubectl wait provider/provider-helm --for=condition=Healthy --timeout=120s
```

### Writing the BrewbaseDatabase XRD

The XRD defines the API that teams use to request a database:

```yaml
# crossplane/xrds/brewbasedatabase.yaml
apiVersion: apiextensions.crossplane.io/v1
kind: CompositeResourceDefinition
metadata:
  name: brewbasedatabases.platform.brewbase.io
spec:
  group: platform.brewbase.io
  names:
    kind: BrewbaseDatabase
    plural: brewbasedatabases
  claimNames:
    kind: BrewbaseDatabaseClaim
    plural: brewbasedatabaseclaims
  versions:
    - name: v1
      served: true
      referenceable: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              type: object
              required: [size]
              properties:
                size:
                  type: string
                  enum: [small, medium, large]
                  description: "small=1 CPU 1Gi, medium=2 CPU 2Gi, large=4 CPU 4Gi"
                engine:
                  type: string
                  default: postgresql
                  enum: [postgresql]
                environment:
                  type: string
                  default: development
                  enum: [development, staging, production]
            status:
              type: object
              properties:
                connectionSecretName:
                  type: string
                endpoint:
                  type: string
                ready:
                  type: boolean
  defaultCompositionRef:
    name: brewbasedatabase-helm
```

### Writing the composition

```yaml
# crossplane/compositions/brewbasedatabase-helm.yaml
apiVersion: apiextensions.crossplane.io/v1
kind: Composition
metadata:
  name: brewbasedatabase-helm
  labels:
    provider: helm
spec:
  compositeTypeRef:
    apiVersion: platform.brewbase.io/v1
    kind: BrewbaseDatabase
  mode: Pipeline
  pipeline:
    - step: patch-and-transform
      functionRef:
        name: function-patch-and-transform
      input:
        apiVersion: pt.fn.crossplane.io/v1beta1
        kind: Resources
        resources:
          - name: postgresql-release
            base:
              apiVersion: helm.crossplane.io/v1beta1
              kind: Release
              spec:
                rollbackLimit: 3
                forProvider:
                  namespace: brewbase-databases
                  chart:
                    name: postgresql
                    repository: https://charts.bitnami.com/bitnami
                    version: "15.5.38"
                  values:
                    primary:
                      persistence:
                        enabled: true
                      resources:
                        requests:
                          cpu: 100m
                          memory: 128Mi
                        limits:
                          cpu: 500m
                          memory: 512Mi
            patches:
              - fromFieldPath: metadata.name
                toFieldPath: metadata.name
                transforms:
                  - type: string
                    string:
                      type: Format
                      fmt: "%s-postgresql"
              - fromFieldPath: spec.size
                toFieldPath: spec.forProvider.values.primary.resources.limits.cpu
                transforms:
                  - type: map
                    map:
                      small: "1000m"
                      medium: "2000m"
                      large: "4000m"
              - fromFieldPath: spec.size
                toFieldPath: spec.forProvider.values.primary.resources.limits.memory
                transforms:
                  - type: map
                    map:
                      small: "1Gi"
                      medium: "2Gi"
                      large: "4Gi"
```

### Installing the composition function

Crossplane 2.x uses functions for composition logic. The built-in `function-patch-and-transform` handles field mapping:

```yaml
# crossplane/functions/function-patch-and-transform.yaml
apiVersion: pkg.crossplane.io/v1beta1
kind: Function
metadata:
  name: function-patch-and-transform
spec:
  package: xpkg.upbound.io/crossplane-contrib/function-patch-and-transform:v0.8.1
```

```bash
kubectl apply -f crossplane/functions/function-patch-and-transform.yaml
kubectl wait function/function-patch-and-transform --for=condition=Installed --timeout=120s
```

### Creating a database claim

Teams create a namespace-scoped claim (not a cluster-scoped XR):

```yaml
# orders-team/database-claim.yaml
apiVersion: platform.brewbase.io/v1
kind: BrewbaseDatabaseClaim
metadata:
  name: orders-db
  namespace: orders-team
spec:
  size: small
  engine: postgresql
  environment: development
```

```bash
kubectl apply -f orders-team/database-claim.yaml

# Watch the composite resource lifecycle
kubectl get brewbasedatabaseclaims -n orders-team
kubectl get brewbasedatabases   # cluster-scoped composite resource
kubectl get releases -n brewbase-databases  # the provisioned Helm release
```

### Understanding the lifecycle

```
Claim created (BrewbaseDatabaseClaim/orders-db in namespace orders-team)
        │
        ▼
Crossplane creates CompositeResource (BrewbaseDatabase/orders-team-orders-db-xxxxx)
        │
        ▼
Composition pipeline runs
        │
        ▼
function-patch-and-transform maps fields to Managed Resource (Release/orders-team-orders-db-xxxxx-postgresql)
        │
        ▼
provider-helm reconciles Release → creates Helm release in brewbase-databases namespace
        │
        ▼
PostgreSQL pod running → Composite resource status conditions: Ready=True
        │
        ▼
Claim status: Ready=True; connection secret available in orders-team namespace
```

## 5. Architecture and working principles

```mermaid
graph TD
    CLAIM["BrewbaseDatabaseClaim\n(namespace: orders-team)\nspec.size: small"]
    XR["BrewbaseDatabase (XR)\n(cluster-scoped)\ncomposition ref: brewbasedatabase-helm"]
    FUNCTION["function-patch-and-transform\n(composition pipeline step)"]
    MR["Release (Managed Resource)\n(provider-helm)"]
    POSTGRESQL["PostgreSQL Helm release\n(namespace: brewbase-databases)"]
    SECRET["Connection Secret\n(namespace: orders-team)"]

    CLAIM -- "claim references" --> XR
    XR -- "composition" --> FUNCTION
    FUNCTION -- "creates" --> MR
    MR -- "provisions" --> POSTGRESQL
    POSTGRESQL -- "connection details" --> SECRET

    style CLAIM fill:#1565c0,color:#fff
    style POSTGRESQL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The platform team that avoided cloud costs in dev:** A GCC platform team built their entire self-service database API using `provider-helm` with the Bitnami PostgreSQL chart for development and staging. Production used AWS RDS via `provider-aws`. Teams wrote the same `BrewbaseDatabaseClaim` YAML in all environments — the composition selected the right provider based on `spec.environment`. Cloud costs in dev were eliminated; the developer experience was identical across environments.

**The composition that prevented size drift:** A team requested a `large` database for a development environment "just to be safe." A Kyverno policy (C23-L12) blocked it. The team asked the platform team to override. The platform team reviewed: the service processed 10 requests/day in dev. They provisioned `small`. Six months later: the team never needed more than `small` in production. Estimated savings: €400/month on RDS costs.

**The connection secret pattern:** A platform team's first Crossplane implementation required teams to know the connection secret name. Teams frequently got it wrong (wrong namespace, wrong key name). The fix: the XRD status field always contains the connection secret name; teams query it with `kubectl get brewbasedatabaseclaim orders-db -o jsonpath='{.status.connectionSecretName}'`. Friction eliminated.

## 7. Technical demonstration

```bash
# Full setup sequence for Brewbase Crossplane

# 1. Install Crossplane
helm install crossplane crossplane-stable/crossplane \
  --namespace crossplane-system --create-namespace --version 2.0.0

# 2. Install provider and function
kubectl apply -f crossplane/providers/provider-helm.yaml
kubectl apply -f crossplane/functions/function-patch-and-transform.yaml

# 3. Apply XRD and composition
kubectl apply -f crossplane/xrds/brewbasedatabase.yaml
kubectl apply -f crossplane/compositions/brewbasedatabase-helm.yaml

# 4. Create a team namespace and claim
kubectl create namespace orders-team
kubectl apply -f - <<EOF
apiVersion: platform.brewbase.io/v1
kind: BrewbaseDatabaseClaim
metadata:
  name: orders-db
  namespace: orders-team
spec:
  size: small
  engine: postgresql
  environment: development
EOF

# 5. Watch the composite resource lifecycle
watch kubectl get brewbasedatabaseclaims,brewbasedatabases,releases -A

# 6. Check status conditions
kubectl describe brewbasedatabaseclaim orders-db -n orders-team | grep -A 10 "Conditions:"
```

## 8. Hands-on lab

**Lab C23-LAB13: Build the BrewbaseDatabase self-service API**

Install Crossplane on the kind cluster, build the `BrewbaseDatabase` XRD and composition using `provider-helm`, and create a database for the orders team.

**Success criteria:**
- Crossplane installed, provider-helm Healthy
- XRD `brewbasedatabases.platform.brewbase.io` registered
- Composition `brewbasedatabase-helm` applies patches based on `spec.size`
- Claim created in `orders-team` namespace; PostgreSQL Helm release running
- Composite resource Ready=True
- Connection secret available in `orders-team` namespace
- Kyverno policy denies `large` database creation in `development` environment

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Provider not Healthy | Compositions do nothing; no Releases created | `kubectl describe provider provider-helm`; check pod logs in `crossplane-system` |
| XRD not referenceable | Composition cannot reference the XRD | Ensure one XRD version has `referenceable: true` |
| Wrong composition mode | Pipeline functions do not run | For function-based compositions, `mode: Pipeline` is required |
| Claim stuck in Pending | Composite resource not Ready | `kubectl describe brewbasedatabase <name>`; look for `cannot compose resources` messages |

## 10. Best practices

1. **Namespace-scope everything teams touch** — teams create Claims (namespace-scoped), not CompositeResources (cluster-scoped); this prevents one team's resources from affecting another's.
2. **Provider security**: scope the provider's service account to the minimum required (not cluster-admin in production); `provider-helm` needs access only to the namespaces it provisions into.
3. **Version the XRD** — when the API changes (new field, changed default), add a new version and migrate claims; do not break existing claims by changing an existing version's schema.
4. **Store connection details as Secrets in the claim namespace** — teams should not need to know the internal resource names; the connection secret should be in their namespace with a predictable name.
5. **Test compositions with `crossplane beta render`** — render a composition locally before applying it to the cluster; it shows the managed resources that would be created without requiring a running cluster.

## 11. Knowledge check

1. The difference between a CompositeResourceDefinition (XRD) and a Composition is:
   a) The XRD is cluster-scoped; the Composition is namespace-scoped
   b) The XRD defines the API (the custom resource schema that teams use); the Composition specifies how to fulfil a request (which managed resources to create) — multiple Compositions can fulfil the same XRD (e.g., one using provider-helm for dev, one using provider-aws for production)
   c) The XRD contains the provisioning logic; the Composition defines the schema
   d) The XRD is written by developers; the Composition is written by the platform team

2. Composition function pipelines in Crossplane 2.x replaced inline patch-and-transform because:
   a) Inline patches are slower than function pipelines
   b) Functions are composable, testable, and can implement arbitrarily complex logic (Go functions, Python functions) beyond what inline patches support — composition logic can be version-controlled and tested independently
   c) Inline patches do not support field transformations
   d) Functions are required by all Kubernetes admission controllers

3. A Claim is preferable to a CompositeResource for teams because:
   a) Claims provision faster than CompositeResources
   b) Claims are namespace-scoped — teams can only see and manage their own claims within their namespace, while CompositeResources are cluster-scoped and require cluster-level permissions
   c) Claims support more resource types than CompositeResources
   d) Claims have higher resource quotas than CompositeResources

4. Crossplane's continuous reconciliation model means:
   a) The composition runs once when the resource is created
   b) The controller continuously watches the managed resource's actual state and re-applies the desired state if it drifts — if someone manually modifies the provisioned database (scales it, changes config), Crossplane reverts it to match the composition's output
   c) Crossplane polls cloud APIs every 10 seconds
   d) Crossplane only reconciles when the claim is manually updated

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the BrewbaseDatabase composition to also provision a PgBouncer connection pooler alongside the PostgreSQL release. PgBouncer should be deployed as a second Helm Release managed resource in the same composition. The composition should expose a `spec.connectionPooling: boolean` field; when true, the PgBouncer release is created and teams connect through PgBouncer instead of PostgreSQL directly.
2. Add a second composition `brewbasedatabase-rds` that (conceptually) provisions an AWS RDS PostgreSQL instance using `provider-aws`. Write the composition YAML (the managed resources do not need to actually apply — write the structure as if provider-aws were installed). The XRD's `spec.environment: production` should select this composition via a composition selector. Write the selector in the XRD.
3. Research Crossplane's `crossplane beta render` CLI command. How does it test a composition locally without a running cluster? What inputs does it require (XR, Composition, Function)? Write a CI step in a Forgejo Actions workflow YAML that runs `crossplane beta render` on every PR that modifies `crossplane/compositions/`.

## 13. Lesson summary

Crossplane extends Kubernetes with infrastructure APIs through a provider-composition-claim model. The XRD defines the developer-facing API (e.g., `BrewbaseDatabaseClaim` with `spec.size`); the composition specifies how to fulfil it (Helm release for dev, RDS for production). Composition function pipelines (Crossplane 2.x) handle field mapping and resource injection. Teams create namespace-scoped Claims; Crossplane creates cluster-scoped CompositeResources and reconciles them continuously. For the Brewbase lab: `provider-helm` provisions in-cluster PostgreSQL, eliminating cloud costs in development while keeping the same API surface that production uses.

## 14. Further learning

- [Crossplane documentation](https://docs.crossplane.io/) — official reference (2.x)
- [Upbound marketplace](https://marketplace.upbound.io/) — official providers and functions
- [crossplane beta render](https://docs.crossplane.io/latest/cli/command-reference/#beta-render) — local composition testing
- [Crossplane composition functions guide](https://docs.crossplane.io/latest/guides/write-a-composition-function-in-go/) — writing custom functions in Go
