# C15-L21 Pod security: reference solution and marking notes

None of the commands were run against a cluster during authoring (no Docker or kubectl on the authoring machine); mark the reasoning and the evidence. `labs/LAB21_*/files/hardened.yaml` is a verified-by-parsing reference for the first task.

## 1. Hardened inventory-api

Pod level: `runAsNonRoot: true`, `runAsUser: 10002`, `seccompProfile: {type: RuntimeDefault}`. Container level: `allowPrivilegeEscalation: false`, `capabilities: {drop: ["ALL"]}`, `readOnlyRootFilesystem: true`; `emptyDir` volumes mounted at `/tmp` and `/var/cache/inventory`; `containerPort: 8080`; requests and limits for CPU and memory. Evidence: a clean server-side dry run of `enforce=restricted`.

## 2. brewbase-agents

```bash
kubectl create namespace brewbase-agents
kubectl label namespace brewbase-agents pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted
```

A DaemonSet with `hostNetwork: true` is accepted as an object but its Pods are **rejected** (`violates PodSecurity "baseline:latest": host namespaces (hostNetwork=true)`), visible as `FailedCreate` on the DaemonSet. The `warn=restricted` label would additionally list the missing securityContext fields. Fix: either a namespace labelled `privileged` for node agents (preferred, keep it small and reviewed) or remove `hostNetwork` if the agent does not need it.

## 3. require-owner-label

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicy
metadata: {name: require-owner-label}
spec:
  failurePolicy: Fail
  matchConstraints:
    resourceRules:
      - {apiGroups: ["apps"], apiVersions: ["v1"], operations: ["CREATE", "UPDATE"], resources: ["deployments"]}
  validations:
    - expression: "has(object.metadata.labels) && 'team' in object.metadata.labels"
      message: "Deployments must carry a team label"
---
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicyBinding
metadata: {name: require-owner-label-brewbase}
spec:
  policyName: require-owner-label
  validationActions: ["Warn"]
  matchResources:
    namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: brewbase}}
```

With `Warn`, `kubectl create deployment x --image=docker.io/library/busybox:1.36 -n brewbase` succeeds with the warning text; after changing to `["Deny"]` it fails with `denied request: Deployments must carry a team label`.

## Marking notes

- Full marks need the dry-run evidence, the baseline versus restricted explanation, and the Warn-then-Deny sequence.
- Common errors: forgetting the binding; matching `pods` instead of `deployments`; using `edit` of the namespace label instead of the dry run; writing `readOnlyRootFilesystem` without the `emptyDir`.
- PSA does not require `readOnlyRootFilesystem`; accept it as extra hardening, not as a PSA requirement.
