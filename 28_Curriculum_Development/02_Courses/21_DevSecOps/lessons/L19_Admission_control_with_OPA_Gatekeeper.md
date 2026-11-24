---
id: C21-L19
title: "Admission control with OPA Gatekeeper"
course: C21
module: C21-M6
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Pre-deployment scanning catches misconfigurations in the repository. Admission control catches them at the Kubernetes API server — the last preventable point before a misconfiguration reaches a cluster. This lesson installs OPA Gatekeeper on kind, writes ConstraintTemplates and Constraints for Brewbase rules, rolls them out through dryrun and warn modes, and enforces them. It also covers ValidatingAdmissionPolicy (CEL) and Pod Security Admission as alternatives.

## 2. Prerequisites

- C21-L18: Policy as code with OPA, Rego and Conftest
- C15-L21: Kubernetes RBAC and admission control

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install Gatekeeper on kind and write ConstraintTemplates and Constraints
2. Roll out a policy safely through dryrun and warn enforcement actions
3. Compare Gatekeeper, ValidatingAdmissionPolicy (CEL) and Pod Security Admission
4. Explain the Kubernetes admission control flow

## 4. Conceptual explanation

### Kubernetes admission control flow

```
kubectl apply →
  API Server →
    Authentication →
      Authorisation (RBAC) →
        Mutating Admission Webhooks →
          ValidatingAdmissionPolicy (CEL, built-in) →
            Validating Admission Webhooks (Gatekeeper/Kyverno) →
              etcd persistence
```

**Pod Security Admission** (PSA) replaces the deprecated PodSecurityPolicy (PSP). PSA enforces pod security standards (`baseline`, `restricted`, `privileged`) at the namespace level using labels. PSA is built into Kubernetes and requires no external controller.

**Gatekeeper** uses validating admission webhooks and OPA/Rego policies. It provides more flexibility than PSA but requires a running controller.

**ValidatingAdmissionPolicy** (VAP, stable in Kubernetes 1.30+) uses CEL (Common Expression Language) for validation without an external webhook. It is built into the API server.

### Gatekeeper ConstraintTemplate

A ConstraintTemplate defines the schema of a constraint and the Rego logic that evaluates it.

```yaml
# constrainttemplates/allowed-registries.yaml
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sallowedregistries
spec:
  crd:
    spec:
      names:
        kind: K8sAllowedRegistries
      validation:
        openAPIV3Schema:
          type: object
          properties:
            registries:
              type: array
              items:
                type: string
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8sallowedregistries

        import rego.v1

        violation contains {"msg": msg} if {
          container := input.review.object.spec.containers[_]
          not any_allowed(container.image)
          msg := sprintf("Container image '%v' is from a disallowed registry", [container.image])
        }

        any_allowed(image) if {
          registry := input.parameters.registries[_]
          startswith(image, registry)
        }
```

### Gatekeeper Constraint

A Constraint is an instance of a ConstraintTemplate that provides parameters and applies to specific resource types.

```yaml
# constraints/brewbase-allowed-registries.yaml
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sAllowedRegistries
metadata:
  name: brewbase-allowed-registries
spec:
  enforcementAction: deny  # dryrun → warn → deny
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
    namespaces: ["brewbase-production", "brewbase-staging"]
  parameters:
    registries:
      - "localhost:5000/brewbase-"
      - "gcr.io/distroless/"
      - "ghcr.io/brewbase/"
```

### Enforcement actions

| Action | Behaviour | Use case |
|---|---|---|
| `dryrun` | Violation logged but request allowed | Initial rollout; measure impact |
| `warn` | Violation logged as warning; request allowed | Transition period; notify developers |
| `deny` | Violation causes admission rejection | Enforced policy |

**Safe rollout procedure:**
1. Deploy constraint with `enforcementAction: dryrun`
2. Run audit: `kubectl get K8sAllowedRegistries -o yaml` to see violations
3. Fix violations in existing workloads
4. Change to `enforcementAction: warn`; monitor for new violations
5. Change to `enforcementAction: deny` when confident

### Gatekeeper audit

```bash
# Check audit results
kubectl get K8sAllowedRegistries brewbase-allowed-registries -o jsonpath='{.status.violations}'

# View all constraint violations across all constraints
kubectl get constraints --all-namespaces -o json | \
  jq '.items[] | .status.violations[] | {resource: .name, message: .message}'
```

### ValidatingAdmissionPolicy (CEL)

Gatekeeper's main alternative. No external webhook required; built into the API server.

```yaml
# ValidatingAdmissionPolicy (CEL) — Kubernetes 1.30+
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicy
metadata:
  name: brewbase-no-latest-tag
spec:
  failurePolicy: Fail
  matchConstraints:
    resourceRules:
      - apiGroups: ["apps"]
        apiVersions: ["v1"]
        operations: ["CREATE", "UPDATE"]
        resources: ["deployments"]
  validations:
    - expression: |
        object.spec.template.spec.containers.all(c,
          !c.image.endsWith(":latest") && c.image.contains(":"))
      message: "Container images must specify a non-latest tag"
```

## 5. Architecture and working principles

```mermaid
graph TD
    KUBECTL[kubectl apply\nor helm upgrade]
    API[Kubernetes API Server]
    PSA[Pod Security Admission\nbuilt-in namespace labels]
    VAP[ValidatingAdmissionPolicy\nCEL, built-in]
    GATE[OPA Gatekeeper\nwebhook controller]
    REGO[ConstraintTemplate\nRego logic]
    CONSTR[Constraint\nparameters + scope]
    AUDIT[Gatekeeper audit\nperiodic violation scan]

    KUBECTL --> API --> PSA
    API --> VAP
    API --> GATE
    GATE --> REGO
    GATE --> CONSTR
    GATE --> AUDIT

    style GATE fill:#1565c0,color:#fff
    style AUDIT fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The privileged pod that admission control caught:** A developer's Helm chart had `securityContext.privileged: true` from a copy-paste error. The IaC scan passed (incorrect values file scanned — see C21-L13). At admission, Gatekeeper's `K8sNoPrivilegedContainers` constraint rejected the deployment with a clear message: "Container 'api' is privileged. This is not allowed." The developer fixed the chart and redeployed successfully.

**The dryrun audit that found 23 violations:** A team deployed a "no latest tags" Gatekeeper constraint in `dryrun` mode. The audit found 23 existing deployments using `:latest` tags. The team spent one sprint pinning all images by digest. After confirming zero violations in audit, they switched to `deny`. Zero rejection surprises at enforcement time.

**The Gatekeeper outage from a misconfigured webhook:** A team deployed Gatekeeper with `failurePolicy: Fail` (the default). The Gatekeeper controller pod crashed due to an OOM condition. All new workload requests were rejected — including the Gatekeeper pod trying to restart. The cluster was partially unrecoverable without manual intervention (deleting the webhook configuration). Post-incident: Gatekeeper deployed with 3 replicas; `failurePolicy: Ignore` for `kube-system` namespace; Gatekeeper pods excluded from webhook scope.

## 7. Technical demonstration

```bash
# Install kind cluster
kind create cluster --name brewbase-admission

# Install Gatekeeper
kubectl apply -f https://raw.githubusercontent.com/open-policy-agent/gatekeeper/v3.17.1/deploy/gatekeeper.yaml

# Wait for Gatekeeper to be ready
kubectl rollout status deployment gatekeeper-controller-manager -n gatekeeper-system

# --- Deploy ConstraintTemplates ---
# Allowed registries
kubectl apply -f - << 'EOF'
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8sallowedregistries
spec:
  crd:
    spec:
      names:
        kind: K8sAllowedRegistries
      validation:
        openAPIV3Schema:
          type: object
          properties:
            registries:
              type: array
              items:
                type: string
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8sallowedregistries
        import rego.v1
        violation contains {"msg": msg} if {
          container := input.review.object.spec.containers[_]
          not any(startswith(container.image, reg) | reg := input.parameters.registries[_])
          msg := sprintf("Image '%v' is not from an allowed registry", [container.image])
        }
EOF

# Required labels
kubectl apply -f - << 'EOF'
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8srequiredlabels
spec:
  crd:
    spec:
      names:
        kind: K8sRequiredLabels
      validation:
        openAPIV3Schema:
          type: object
          properties:
            labels:
              type: array
              items:
                type: string
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8srequiredlabels
        import rego.v1
        violation contains {"msg": msg} if {
          required := input.parameters.labels[_]
          not input.review.object.metadata.labels[required]
          msg := sprintf("Missing required label: '%v'", [required])
        }
EOF

# No privileged containers
kubectl apply -f - << 'EOF'
apiVersion: templates.gatekeeper.sh/v1
kind: ConstraintTemplate
metadata:
  name: k8snoprivilegedcontainers
spec:
  crd:
    spec:
      names:
        kind: K8sNoPrivilegedContainers
  targets:
    - target: admission.k8s.gatekeeper.sh
      rego: |
        package k8snoprivilegedcontainers
        import rego.v1
        violation contains {"msg": msg} if {
          container := input.review.object.spec.containers[_]
          container.securityContext.privileged
          msg := sprintf("Container '%v' is privileged", [container.name])
        }
EOF

# --- Deploy Constraints (starting with dryrun) ---
kubectl apply -f - << 'EOF'
apiVersion: constraints.gatekeeper.sh/v1beta1
kind: K8sAllowedRegistries
metadata:
  name: brewbase-allowed-registries
spec:
  enforcementAction: dryrun
  match:
    kinds:
      - apiGroups: [""]
        kinds: ["Pod"]
  parameters:
    registries:
      - "localhost:5000/brewbase-"
      - "gcr.io/distroless/"
EOF

# --- Check audit results ---
# Wait for first audit cycle
sleep 60
kubectl get K8sAllowedRegistries brewbase-allowed-registries \
  -o jsonpath='{.status.violations}' | jq .

# --- Test: deploy compliant workload ---
kubectl apply -f - << 'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: brewbase-orders-api
  labels:
    app: orders-api
    version: "1.0.0"
spec:
  containers:
    - name: orders-api
      image: localhost:5000/brewbase-orders-api:1.0.0
      resources:
        limits:
          cpu: "500m"
          memory: "256Mi"
        requests:
          cpu: "100m"
          memory: "128Mi"
      securityContext:
        privileged: false
        runAsNonRoot: true
EOF
# → Created (matches allowed registry)

# --- Test: deploy non-compliant workload (after switching to deny) ---
kubectl patch K8sAllowedRegistries brewbase-allowed-registries \
  --type=merge -p '{"spec":{"enforcementAction":"deny"}}'

kubectl apply -f - << 'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: bad-pod
spec:
  containers:
    - name: nginx
      image: nginx:latest  # not from allowed registry
EOF
# → Error: admission webhook denied: Image 'nginx:latest' is not from an allowed registry
```

## 8. Hands-on lab

See [labs/LAB19_gatekeeper/README.md](../labs/LAB19_gatekeeper/README.md).

**Goal:** Install Gatekeeper on kind, implement allowed-registries, required-labels and no-privileged constraints, roll each through dryrun and warn using audit output, then enforce.

**Success criteria:**
- Three constraints deployed: allowed-registries, required-labels, no-privileged
- Each rolled out through dryrun → warn → deny using audit
- Non-compliant Brewbase manifest rejected with clear message
- Existing compliant workloads keep running

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Skipping dryrun → enforce directly | Legitimate workloads rejected; production outage | Always dryrun first; fix violations; warn; then deny |
| Gatekeeper with one replica | Controller crash = all admission rejected (failurePolicy: Fail) | Deploy 3+ replicas; set `failurePolicy: Ignore` for critical namespaces |
| Template Rego error | Constraint shows error state | Test Rego in OPA Rego Playground before deploying |
| Excluding kube-system not configured | System pods rejected if Gatekeeper crashes | Add namespace exclusion for kube-system in Gatekeeper config |

## 10. Best practices

1. **Always start with `dryrun`** — audit violations in existing workloads before enforcing.
2. **Deploy Gatekeeper with 3+ replicas** — a single-replica Gatekeeper with `failurePolicy: Fail` can make a cluster unrecoverable.
3. **Exclude system namespaces** — `kube-system`, `gatekeeper-system`, and other critical namespaces should be excluded from policy scope.
4. **Test Rego logic before deploying** — use the OPA Rego Playground or `opa eval` to validate before creating a ConstraintTemplate.
5. **Use audit results as a prioritised fix queue** — sort violations by namespace and resource type to systematically eliminate violations before enforcing.

## 11. Knowledge check

1. The Gatekeeper `dryrun` enforcement action means:
   a) The policy logic is not evaluated
   b) Policy violations are logged in the constraint's status but the request is allowed through
   c) The constraint is deployed in read-only mode and cannot be changed
   d) Violations are sent to a Slack channel but the request is blocked

2. Gatekeeper's ConstraintTemplate and Constraint are separate resources because:
   a) They are stored in different Kubernetes namespaces
   b) The ConstraintTemplate defines the reusable policy logic; the Constraint provides parameters and scope, allowing the same logic to be reused with different settings
   c) ConstraintTemplates are cluster-scoped; Constraints are namespace-scoped
   d) ConstraintTemplates are created by security teams; Constraints are created by developers

3. ValidatingAdmissionPolicy (CEL) differs from Gatekeeper in that:
   a) CEL policies are evaluated by an external webhook; Gatekeeper uses built-in admission
   b) CEL is built into the Kubernetes API server and requires no external controller; Gatekeeper runs as a separate deployment
   c) CEL is more powerful than Rego for complex policy logic
   d) CEL is deprecated in favour of Gatekeeper

4. Pod Security Admission (PSA) is preferred over Gatekeeper when:
   a) The team needs custom business-logic validation
   b) The team only needs to enforce one of three pod security standard levels (baseline, restricted, privileged) without custom logic
   c) The team uses a Kubernetes version before 1.25
   d) The team needs to validate Terraform resources

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a ConstraintTemplate that enforces memory limits on all containers in the `brewbase-production` namespace. The constraint should require both `resources.limits.memory` and `resources.requests.memory` to be set. Include two unit tests: one for a pod missing memory limits, one for a compliant pod.
2. Research OPA Gatekeeper's mutation feature. How does `Assign` and `AssignMetadata` work for mutating objects at admission? Write a `MutatingWebhookConfiguration` equivalent in Gatekeeper YAML that adds the label `environment: production` to all pods in the `brewbase-production` namespace.
3. Compare Gatekeeper and Kyverno for the following use cases: (a) enforcing allowed image registries, (b) generating default NetworkPolicies, (c) verifying image signatures. For each, explain which tool is simpler to configure and why.

## 13. Lesson summary

Admission control is the last preventable point before a misconfiguration reaches a cluster. Gatekeeper uses ConstraintTemplates (Rego logic) and Constraints (parameters + scope). Roll out safely: dryrun → audit → fix → warn → deny. Pod Security Admission handles pod security standards without an external controller. ValidatingAdmissionPolicy (CEL) is built into Kubernetes 1.30+ for simpler policies. Always run Gatekeeper with 3+ replicas; exclude system namespaces. The same Rego skills from C21-L18 transfer directly to Gatekeeper policies.

## 14. Further learning

- [OPA Gatekeeper](https://open-policy-agent.github.io/gatekeeper/) — documentation and examples
- [Gatekeeper policy library](https://github.com/open-policy-agent/gatekeeper-library) — ready-made constraint templates
- [ValidatingAdmissionPolicy](https://kubernetes.io/docs/reference/access-authn-authz/validating-admission-policy/) — CEL-based built-in admission
- [Pod Security Admission](https://kubernetes.io/docs/concepts/security/pod-security-admission/) — built-in pod standards
- [Kubernetes admission control flow](https://kubernetes.io/docs/reference/access-authn-authz/extensible-admission-controllers/) — webhook mechanics
