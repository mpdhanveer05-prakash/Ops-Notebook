---
id: C21-L18
title: "Policy as code with OPA, Rego and Conftest"
course: C21
module: C21-M6
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Security policies defined in wikis and documentation are unenforceable. Policy as code — versioned, tested, reviewed, deployed — turns security requirements into executable gates. This lesson uses the Open Policy Agent (OPA) and Rego to write policies that evaluate Terraform plans, Kubernetes manifests and Helm charts; unit-tests them; and enforces them with Conftest in CI. Five production Brewbase policies: required tags, no public storage, approved regions, resource limits present, no latest tags.

## 2. Prerequisites

- C21-L12: IaC security with Checkov and Trivy
- C06-L15: OPA introduction

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write Rego rules that evaluate JSON and YAML input
2. Unit-test policies with `opa test` and lint them with Regal
3. Enforce Brewbase rules on Terraform plans and Kubernetes manifests with Conftest in CI
4. Version and distribute policies as bundles

## 4. Conceptual explanation

### OPA project status

OPA (Open Policy Agent) is a CNCF graduated project. In 2023, Styra (the company that created OPA) had staff changes (employees moved to Apple and elsewhere). OPA remains actively maintained as a CNCF project; it is not Styra-dependent. The commercial Styra DAS product continues separately.

### Rego v1

Rego v1 (introduced in OPA 0.59.0) is the current language version. Key changes from earlier Rego:
- `import rego.v1` required at the top of every policy
- `every` keyword for universal quantification
- Stricter function naming and import rules

```rego
package brewbase.terraform.required_tags

import rego.v1

# Policy: all Terraform resources must have an Environment tag
deny contains msg if {
    resource := input.resource_changes[_]
    not resource.change.after.tags.Environment
    msg := sprintf("Resource %v is missing required tag 'Environment'", [resource.address])
}
```

### Rego basics

```rego
package brewbase.kubernetes.no_latest_tag

import rego.v1

# Sets: collect all violations
deny contains msg if {
    container := input.spec.containers[_]
    endswith(container.image, ":latest")
    msg := sprintf("Container '%v' uses mutable ':latest' tag", [container.name])
}

deny contains msg if {
    container := input.spec.containers[_]
    not contains(container.image, ":")
    msg := sprintf("Container '%v' has no image tag (implicit latest)", [container.name])
}

# Default: no deny when there are no containers
default deny := set()
```

### Testing Rego with `opa test`

```rego
# policies/tests/no_latest_tag_test.rego
package brewbase.kubernetes.no_latest_tag_test

import rego.v1
import data.brewbase.kubernetes.no_latest_tag

test_deny_latest_tag if {
    result := no_latest_tag.deny with input as {
        "spec": {"containers": [{"name": "api", "image": "nginx:latest"}]}
    }
    count(result) > 0
}

test_allow_pinned_digest if {
    result := no_latest_tag.deny with input as {
        "spec": {"containers": [{"name": "api", "image": "nginx@sha256:abc123"}]}
    }
    count(result) == 0
}

test_deny_no_tag if {
    result := no_latest_tag.deny with input as {
        "spec": {"containers": [{"name": "api", "image": "nginx"}]}
    }
    count(result) > 0
}
```

### Conftest

Conftest evaluates structured data against OPA/Rego policies. It supports JSON, YAML, Terraform plan JSON, Dockerfile, and more.

```bash
# Install Conftest
brew install conftest

# Evaluate a Kubernetes manifest
conftest test k8s/manifests/orders-api.yaml -p policies/

# Evaluate a Terraform plan JSON
conftest test tfplan.json -p policies/

# Evaluate a Helm rendered output
helm template brewbase charts/brewbase/ | conftest test - -p policies/

# Output in SARIF
conftest test k8s/manifests/ -p policies/ -o sarif > conftest.sarif
```

### Policy bundles

Policies can be packaged as OCI artefacts and distributed via any OCI registry:

```bash
# Build a policy bundle
opa build -b policies/ -o brewbase-policies.tar.gz

# Push to OCI registry
oras push localhost:5000/brewbase-policies:latest \
  brewbase-policies.tar.gz:application/vnd.oci.image.layer.v1.tar+gzip

# Pull and use in Conftest
conftest pull oci://localhost:5000/brewbase-policies:latest -p /tmp/policies/
conftest test k8s/manifests/ -p /tmp/policies/
```

## 5. Architecture and working principles

```mermaid
graph TD
    REGO[Rego policies\nversion-controlled]
    TESTS[opa test\n90% coverage]
    REGAL[Regal lint\nRego code quality]
    BUNDLE[OPA bundle\nOCI artefact]
    CONFTEST[Conftest\nin CI pipeline]
    TF[Terraform plan JSON]
    K8S[Kubernetes YAML]
    HELM[Rendered Helm]
    RESULT{Deny / Allow}

    REGO --> TESTS
    REGO --> REGAL
    REGO --> BUNDLE --> CONFTEST
    TF --> CONFTEST
    K8S --> CONFTEST
    HELM --> CONFTEST
    CONFTEST --> RESULT

    style RESULT fill:#fbbc04,color:#000
```

## 6. Real-world engineering examples

**The policy that found 47 untagged resources:** A team had a wiki page saying "all AWS resources must have an `Environment` tag." Nobody enforced it programmatically. When they wrote a Rego policy and ran it against their Terraform plan JSON, 47 resources across 12 modules were missing the tag. The fix took one sprint; the policy now blocks any PR that introduces an untagged resource.

**The Conftest policy that replaced a 200-line Python script:** A platform team maintained a Python script that validated Kubernetes manifests against their internal standards. The script was hard to test, broken after Kubernetes API version changes, and had no documented rules. They rewrote the validation as 8 Rego policies with `opa test` coverage. The policies are clearer, testable, and can be run with Conftest from CI in 3 seconds.

**The Rego policy bundle that propagated to 40 repositories:** A security team wrote 15 Rego policies and pushed them as an OCI bundle to their internal registry. Each repository's CI pipeline pulls the latest bundle at run time. When a new policy is added, all 40 repositories enforce it on the next CI run without any per-repository changes. Post-rollout: a new "no hardcoded namespace: kube-system in app workloads" policy propagated to all repositories in one day.

## 7. Technical demonstration

```bash
# Install tools
brew install opa conftest
go install github.com/StyraInc/regal@latest

# --- Write the five Brewbase policies ---
mkdir -p policies/terraform policies/kubernetes policies/tests

# Policy 1: Required tags
cat > policies/terraform/required_tags.rego << 'EOF'
package brewbase.terraform.required_tags

import rego.v1

required_tags := {"Environment", "Service", "Owner"}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.change.actions[_] != "delete"
    missing := required_tags - {tag | resource.change.after.tags[tag]}
    count(missing) > 0
    msg := sprintf("Resource '%v' is missing required tags: %v",
                   [resource.address, missing])
}
EOF

# Policy 2: No public storage
cat > policies/terraform/no_public_storage.rego << 'EOF'
package brewbase.terraform.no_public_storage

import rego.v1

deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_acl"
    acl := resource.change.after.acl
    acl in {"public-read", "public-read-write", "authenticated-read"}
    msg := sprintf("S3 bucket ACL '%v' is not allowed in Brewbase", [acl])
}

deny contains msg if {
    resource := input.resource_changes[_]
    resource.type == "aws_s3_bucket_public_access_block"
    not resource.change.after.block_public_acls
    msg := sprintf("S3 bucket '%v' must have block_public_acls enabled",
                   [resource.address])
}
EOF

# Policy 3: Approved regions
cat > policies/terraform/approved_regions.rego << 'EOF'
package brewbase.terraform.approved_regions

import rego.v1

approved_regions := {"eu-west-1", "eu-west-2", "ap-south-1"}

deny contains msg if {
    resource := input.resource_changes[_]
    region := resource.change.after.region
    not region in approved_regions
    msg := sprintf("Resource '%v' uses region '%v' which is not approved for Brewbase",
                   [resource.address, region])
}
EOF

# Policy 4: Resource limits (Kubernetes)
cat > policies/kubernetes/resource_limits.rego << 'EOF'
package brewbase.kubernetes.resource_limits

import rego.v1

deny contains msg if {
    container := input.spec.containers[_]
    not container.resources.limits.cpu
    msg := sprintf("Container '%v' has no CPU limit", [container.name])
}

deny contains msg if {
    container := input.spec.containers[_]
    not container.resources.limits.memory
    msg := sprintf("Container '%v' has no memory limit", [container.name])
}

deny contains msg if {
    container := input.spec.containers[_]
    not container.resources.requests.cpu
    msg := sprintf("Container '%v' has no CPU request", [container.name])
}
EOF

# Policy 5: No latest tags
cat > policies/kubernetes/no_latest_tag.rego << 'EOF'
package brewbase.kubernetes.no_latest_tag

import rego.v1

deny contains msg if {
    container := input.spec.containers[_]
    endswith(container.image, ":latest")
    msg := sprintf("Container '%v' uses ':latest' tag", [container.name])
}

deny contains msg if {
    container := input.spec.containers[_]
    not contains(container.image, ":")
    msg := sprintf("Container '%v' has no tag specified (implicit latest)", [container.name])
}
EOF

# --- Unit tests ---
cat > policies/tests/resource_limits_test.rego << 'EOF'
package brewbase.kubernetes.resource_limits_test

import rego.v1
import data.brewbase.kubernetes.resource_limits

test_deny_missing_cpu_limit if {
    result := resource_limits.deny with input as {
        "spec": {"containers": [{"name": "api", "resources": {"limits": {"memory": "256Mi"}}}]}
    }
    count(result) > 0
}

test_allow_full_limits if {
    result := resource_limits.deny with input as {"spec": {"containers": [
        {"name": "api", "resources": {"limits": {"cpu": "500m", "memory": "256Mi"},
                                       "requests": {"cpu": "100m", "memory": "128Mi"}}}
    ]}}
    count(result) == 0
}
EOF

# Run unit tests
opa test policies/ -v
# → PASS: 8/8 tests

# Check coverage
opa test policies/ --coverage --format json | jq '.coverage'
# → 92.3%

# --- Regal lint ---
regal lint policies/
# → Reports any Rego style violations

# --- Conftest enforcement ---
# Terraform plan
conftest test tfplan.json -p policies/terraform/
# → 3 failures: missing tags, public bucket, unapproved region

# Kubernetes manifests
conftest test k8s/manifests/orders-api.yaml -p policies/kubernetes/
# → 1 failure: container has no memory limit

# Helm rendered output
helm template brewbase charts/brewbase/ | \
  conftest test - -p policies/kubernetes/
```

## 8. Hands-on lab

See [labs/LAB18_policy_as_code/README.md](../labs/LAB18_policy_as_code/README.md).

**Goal:** Write five Rego policies with unit tests at 90% coverage and run them with Conftest against provided Terraform plan JSON and rendered manifests in CI.

**Success criteria:**
- Five policies written, tested, linted with Regal
- `opa test` coverage ≥ 90%
- Pipeline fails on each seeded violation (one per policy)
- Pipeline passes after violations are fixed

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Missing `import rego.v1` | Rego syntax errors with Rego v1 features | Add `import rego.v1` to every policy file |
| `deny` as a function instead of a set | Multiple violations not collected | Use `deny contains msg if { ... }` pattern for collecting all violations |
| Testing with `opa eval` instead of `opa test` | No coverage measurement, ad-hoc verification | Use `opa test` with test files for systematic coverage |
| Policy not in the right package path for Conftest | Conftest finds no policies matching the input type | Ensure the package name matches what Conftest expects for the input type |

## 10. Best practices

1. **Policy as code means: versioned, tested, reviewed, like application code** — a policy that hasn't been tested is just documentation.
2. **Use `deny contains msg` pattern** — collects all violations in one pass; a single `deny` rule returns at most one violation.
3. **Target 90% test coverage** — `opa test --coverage` measures it; each deny path should have both a pass and a fail test.
4. **Distribute policies as OCI bundles** — a central bundle means all repositories enforce the same version; updates propagate automatically.
5. **Run Regal** — a Rego linter catches style issues and anti-patterns that `opa test` doesn't.

## 11. Knowledge check

1. The Rego `deny contains msg if { ... }` pattern is preferred over a single `deny` rule because:
   a) It is faster to evaluate
   b) It collects all violations into a set, allowing multiple violations to be reported from a single policy evaluation
   c) It is required by OPA v1 syntax
   d) Conftest only recognises the `contains` form

2. `import rego.v1` at the top of a Rego policy:
   a) Imports the OPA standard library
   b) Enables Rego v1 syntax, which is the current language standard
   c) Requires OPA version 1.0.0 or later to be installed
   d) Makes the policy compatible with older versions of OPA

3. Conftest can evaluate which of the following input types against Rego policies?
   a) Only JSON files
   b) JSON, YAML, Terraform plan JSON, Dockerfiles, Helm charts and many other structured formats
   c) Only Kubernetes YAML manifests
   d) Only Terraform HCL files

4. Distributing policies as OCI bundles means:
   a) Each repository stores its own copy of the policies in its .rego directory
   b) Policies are packaged and pushed to an OCI registry; CI pipelines pull the latest bundle at run time, enabling central updates that propagate to all repositories
   c) Policies are compiled into the CI runner image
   d) Policies are executed in an OCI container separate from the CI pipeline

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Rego policy that denies any Kubernetes Deployment where a container's `securityContext` does not set `runAsNonRoot: true`. Write unit tests: one test where a container fails the check, one where it passes, and one for a pod with multiple containers where one passes and one fails.
2. Research the OPA Rego Playground. Write and test a policy that validates Terraform plan JSON for three different resource types using the playground. Export the policy and add `import rego.v1` for Conftest compatibility.
3. Design a policy bundle distribution workflow: (a) policies are stored in a dedicated Git repository, (b) a CI pipeline runs `opa test` and `regal lint`, (c) on merge to main, the bundle is published to an internal OCI registry, (d) application repositories pull the latest bundle in CI. Write the CI workflow YAML for both the policy repository and an application repository.

## 13. Lesson summary

Policy as code turns security requirements into executable, testable gates. Rego v1 with `import rego.v1` is the current standard; use `deny contains msg` to collect all violations. `opa test` measures coverage — target 90%; `regal` enforces code quality. Conftest evaluates Terraform plans, Kubernetes manifests, Helm charts and more against Rego policies in CI. OCI bundles distribute policies centrally so all repositories enforce the same version. Five Brewbase policies: required tags, no public storage, approved regions, resource limits, no latest tags.

## 14. Further learning

- [OPA documentation](https://www.openpolicyagent.org/docs/latest/) — Rego language reference
- [Rego v1 migration](https://www.openpolicyagent.org/docs/latest/rego-v1/) — changes from earlier versions
- [Regal linter](https://github.com/StyraInc/regal) — Rego code quality
- [Conftest documentation](https://www.conftest.dev/) — policy testing for configuration files
- [OPA Rego Playground](https://play.openpolicyagent.org/) — interactive Rego evaluation
