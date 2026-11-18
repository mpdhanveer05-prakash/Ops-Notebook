---
id: C15-L21
course: C15
module: C15-M6
title: Pod security - securityContext, Pod Security Admission and admission policies
level: advanced
type: hands-on
estimated_minutes: 135
prerequisites: [C15-L20, C12-L18]
environment: local-k8s
cost: "Free. kind on Docker Engine; one public image (busybox) and no accounts."
tools: ["kind v0.33.0 with node image kindest/node v1.37.0", "kubectl v1.37.x", "Bash on Ubuntu 24.04"]
diagrams: []
labs: [C15-LAB21]
deprecations: [DEP-03]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Pod security - securityContext, Pod Security Admission and admission policies

## 1. Lesson introduction

RBAC (C15-L20) decides who may create a Pod. It says nothing about what is **inside** the Pod. A developer who is allowed to create Pods in `brewbase` can write `privileged: true`, mount the node's root filesystem with `hostPath`, run as root with every Linux capability, and share the node's network. From inside that container, escaping to the node and then to every other workload on it is a matter of a few commands. The Pod passed authorization, so nothing stopped it.

This lesson is about the controls that decide what a Pod may contain. At the bottom is the **securityContext**, the fields in the Pod spec that drop privileges. Above it is **Pod Security Admission (PSA)**, a built-in admission controller that rejects Pods that do not meet a named standard. Beside it is **ValidatingAdmissionPolicy (VAP)**, which lets you write your own rules in the Common Expression Language (CEL) without running a webhook. You will also meet the retired **PodSecurityPolicy** that PSA replaced, and see where the policy engines Kyverno and OPA Gatekeeper fit (they are taught in C21).

**The problem this lesson solves:** workloads default to running as root with a broad set of Linux capabilities and a writable filesystem. Hardening each container and enforcing a minimum standard per namespace turns a code-execution bug in one Pod from a cluster incident into a contained one.

## 2. Prerequisites

- C15-L20: RBAC, ServiceAccounts, and the three gates (authentication, authorization, admission).
- C12-L18: container hardening: non-root users, read-only root filesystems, Linux capabilities and seccomp as container features. This lesson shows how to request the same things from Kubernetes.
- Working knowledge of Deployments and Pod specs (C15-L04 and C15-L05).

**Self-check:**

1. What does `USER 10001` in a Dockerfile do, and what does Kubernetes' `runAsUser` do? (The image sets the default user; `runAsUser` overrides it at run time.)
2. Name two Linux capabilities and what each allows. (For example `NET_BIND_SERVICE` binds ports below 1024; `NET_RAW` creates raw sockets; `SYS_ADMIN` is very broad.)
3. Is a request that RBAC allowed guaranteed to be stored? (No: admission can still reject or change it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Harden pods with securityContext settings (non-root, read-only root filesystem, no privilege escalation, dropped capabilities, seccomp RuntimeDefault).
2. Enforce the baseline and restricted Pod Security Standards per namespace using enforce, audit and warn labels.
3. Write a ValidatingAdmissionPolicy in CEL that enforces an organisational rule.
4. Explain why PodSecurityPolicy was removed and where Kyverno and OPA Gatekeeper fit.

## 4. Conceptual explanation

### 4.1 What a container can do by default

A container is a Linux process with namespaces and cgroups (C12-L02). If the Pod spec asks for nothing special, the container runs as the user the image defines (often root, UID 0), keeps a default set of capabilities, may gain more privilege through set-uid programs, writes freely to its filesystem layer and uses the runtime's default seccomp filter, if the cluster applies one. None of that is a bug; it is a default tuned for compatibility. For production you narrow it.

### 4.2 The securityContext, field by field

`securityContext` exists at two levels. The **Pod level** (`spec.securityContext`) applies to all containers and volumes; the **container level** (`spec.containers[].securityContext`) applies to one container and wins on conflict.

| Field | Level | Meaning |
|---|---|---|
| `runAsNonRoot: true` | Pod or container | The kubelet refuses to start the container if it would run as UID 0. It needs a numeric user, either from `runAsUser` or from a numeric `USER` in the image |
| `runAsUser`, `runAsGroup` | Pod or container | The numeric UID and primary GID of the process |
| `fsGroup` | Pod | A group that owns mounted volumes so a non-root process can write them |
| `supplementalGroups` | Pod | Extra groups for the process |
| `allowPrivilegeEscalation: false` | Container | Blocks a process from gaining more privilege than its parent (sets Linux `no_new_privs`), so set-uid binaries do not elevate |
| `capabilities.drop: ["ALL"]` | Container | Removes every Linux capability; add back only what is needed, for example `NET_BIND_SERVICE` |
| `readOnlyRootFilesystem: true` | Container | Mounts the container's root filesystem read-only; writable paths come from `emptyDir` volumes |
| `privileged: true` | Container | Gives the container essentially root on the host, all devices and all capabilities. Almost never acceptable for applications |
| `seccompProfile.type: RuntimeDefault` | Pod or container | Applies the container runtime's default syscall filter, blocking dozens of rarely needed and dangerous system calls |
| `appArmorProfile` | Pod or container | Selects an AppArmor profile (`RuntimeDefault`, `Localhost`, `Unconfined`) on nodes that use AppArmor |

A hardened container spec looks like this:

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: orders-api-hardened
spec:
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 10001
    runAsGroup: 10001
    fsGroup: 10001
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: orders-api
      image: registry.example.com/brewbase/orders-api:1.4.2
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities:
          drop: ["ALL"]
      volumeMounts:
        - {name: tmp, mountPath: /tmp}
  volumes:
    - name: tmp
      emptyDir: {}
```

Read it as a checklist: not root, no escalation, no capabilities, filesystem read-only except `/tmp`, default syscall filter. The `emptyDir` is how a read-only container still writes temporary files. If a container breaks after you set `readOnlyRootFilesystem: true`, its log says which path it tried to write; mount an `emptyDir` there.

Three specific host-sharing settings deserve a warning because each removes a boundary entirely: **`hostNetwork: true`** (the Pod uses the node's network namespace and can reach node-local services), **`hostPID`/`hostIPC`** (it sees the node's processes or shared memory) and **`hostPath` volumes** (it mounts a node directory; mounting `/` or `/var/run/docker.sock` or the containerd socket is equivalent to root on the node). Legitimate uses exist (node agents, CNI plugins), which is why they live in dedicated, restricted namespaces.

### 4.3 The Pod Security Standards

Kubernetes defines three cumulative profiles called the **Pod Security Standards (PSS)**:

| Level | Intent | What it forbids (examples) |
|---|---|---|
| `privileged` | Unrestricted; for system and infrastructure workloads | Nothing |
| `baseline` | Prevents known privilege escalations; compatible with most existing images | `privileged`, host namespaces, `hostPath` and host ports, adding dangerous capabilities, unsafe sysctls, AppArmor `Unconfined`, custom SELinux types |
| `restricted` | Current hardening best practice | Everything in baseline plus: must set `runAsNonRoot: true`, must not run as UID 0, `allowPrivilegeEscalation` must be `false`, capabilities must drop `ALL` (only `NET_BIND_SERVICE` may be added), seccomp must be `RuntimeDefault` or `Localhost`, only a safe list of volume types |

`restricted` does **not** require `readOnlyRootFilesystem`; that stays your own good practice. The exact field-by-field list is in the Kubernetes "Pod Security Standards" page, which you should check against your cluster's version.

### 4.4 Pod Security Admission: labels on a namespace

**Pod Security Admission (PSA)** is a built-in admission controller, on by default since Kubernetes v1.25. You configure it with **labels on a namespace**; no objects to install. Each label picks a level and a mode:

| Mode label | Effect when a Pod violates the level |
|---|---|
| `pod-security.kubernetes.io/enforce` | The Pod is **rejected** |
| `pod-security.kubernetes.io/audit` | Allowed, but an annotation is written to the audit log |
| `pod-security.kubernetes.io/warn` | Allowed, but the user receives a **warning** in the API response |

Each mode has an optional version label (`pod-security.kubernetes.io/enforce-version: v1.37` or `latest`) that pins the *definition* of the standard to a Kubernetes release, so a cluster upgrade does not silently tighten the rules.

```bash
kubectl label namespace brewbase \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted
```

The recommended roll-out is three steps: **warn and audit first** (nothing breaks, you collect every violation), **fix the workloads**, then **enforce**. You can preview the effect of an enforce label without applying it:

```bash
kubectl label --dry-run=server --overwrite namespace brewbase \
  pod-security.kubernetes.io/enforce=restricted
```

The server evaluates all existing Pods in the namespace against the level and prints a warning for each violator. This is the safest way to find out what an `enforce` label would affect.

Two details that surprise people:

- PSA checks **Pods**. If you create a Deployment that would produce an invalid Pod, the Deployment is accepted (with a `warn` message at most) and the **ReplicaSet fails to create Pods**; the evidence is an event on the ReplicaSet, not an error from `kubectl apply`. Existing running Pods are not evicted when you add an `enforce` label.
- PSA has **exemptions** configured at the API server (specific usernames, runtime classes or namespaces such as `kube-system`), and it applies one profile per namespace for each mode. A namespace that needs a privileged agent and an ordinary application needs to be split in two.

### 4.5 What changed: PodSecurityPolicy is gone

**PodSecurityPolicy (PSP)** was the original cluster-wide Pod restriction mechanism. It was **deprecated in v1.21 and removed in v1.25** (August 2022). Many older tutorials, Helm charts and blog posts still create `PodSecurityPolicy` objects and `use` permissions for them; on a current cluster those manifests are rejected because the API no longer exists (DEP-03). The reasons it was retired are instructive:

- **It was hard to use correctly.** A PSP only took effect for Pods whose creator (user or ServiceAccount) had RBAC permission to `use` it, and when several PSPs matched, the choice depended on ordering rules that few people could predict. Enabling it on a running cluster often locked everything out.
- **It mixed mutation and validation**, so what a Pod ended up with depended on which policy was picked.
- **It had no safe roll-out path.** There was no dry-run or warn mode.

Pod Security Admission replaced it with something deliberately simpler: three fixed standards, selected by namespace label, with `warn` and `audit` modes for gradual adoption. What PSA does *not* do is customisation: it cannot say "only images from our registry" or "every Deployment must have an owner label". For that, use VAP (next) or a policy engine.

### 4.6 ValidatingAdmissionPolicy with CEL

A **ValidatingAdmissionPolicy** is a rule evaluated **inside the API server** against every matching request, written in the **Common Expression Language (CEL)**. It needs no webhook server, so there is no extra network hop, no TLS certificate to rotate and no outage if a webhook pod dies. It reached **GA in Kubernetes v1.30** and uses `apiVersion: admissionregistration.k8s.io/v1`.

Two objects work together: the **policy** says *what to check*, and a **binding** says *where and how to enforce it*. A policy with no binding does nothing.

```yaml
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicy
metadata:
  name: approved-registries
spec:
  failurePolicy: Fail
  matchConstraints:
    resourceRules:
      - apiGroups: [""]
        apiVersions: ["v1"]
        operations: ["CREATE", "UPDATE"]
        resources: ["pods"]
  variables:
    - name: allImages
      expression: >-
        object.spec.containers.map(c, c.image) +
        (has(object.spec.initContainers) ? object.spec.initContainers.map(c, c.image) : [])
  validations:
    - expression: "variables.allImages.all(i, i.startsWith('docker.io/library/'))"
      messageExpression: >-
        'image not from an approved registry: ' +
        variables.allImages.filter(i, !i.startsWith('docker.io/library/')).join(', ')
      reason: Forbidden
---
apiVersion: admissionregistration.k8s.io/v1
kind: ValidatingAdmissionPolicyBinding
metadata:
  name: approved-registries-brewbase
spec:
  policyName: approved-registries
  validationActions: ["Deny"]
  matchResources:
    namespaceSelector:
      matchLabels:
        kubernetes.io/metadata.name: brewbase
```

How to read it:

- `matchConstraints` selects the requests to evaluate (here: creating or updating Pods). The binding narrows by namespace.
- In CEL, `object` is the incoming object (and `oldObject` the previous one on update). `has(field)` tests optional fields, `.all(x, predicate)`, `.exists(...)`, `.map(...)` and `.filter(...)` work on lists, `startsWith`, `matches` (regular expression) and `size()` work on strings and lists. Expressions must return a boolean; `true` means the request is acceptable.
- `variables` name sub-expressions for reuse. `messageExpression` builds the text the user sees; a static `message` also works.
- `failurePolicy: Fail` means that an *error evaluating the policy* rejects the request (the safe default for security rules); `Ignore` lets it through.
- `validationActions` on the binding chooses what happens on violation: `Deny`, `Warn` (a warning to the client) and/or `Audit` (an audit annotation). **Start with `Warn` and `Audit`, then add `Deny`**, the same roll-out as PSA.
- Policies can take **parameters** (`paramKind` plus `paramRef` on the binding) so one policy serves many namespaces with different allowed lists, for example a ConfigMap holding the registry list.
- Because the policy matches Pods, a Deployment that would create a violating Pod is accepted and its ReplicaSet fails to create Pods. If you also want the Deployment itself rejected, add a rule for Deployments (`object.spec.template.spec.containers`).

CEL runs with a cost limit so a bad expression cannot hang the API server; the API server rejects a policy whose expression is mistyped or too expensive at creation time, which is a useful early check. Test policies in a scratch namespace with `kubectl apply --dry-run=server` and read the rejection message.

**MutatingAdmissionPolicy** is the mutating counterpart (it sets or patches fields, for example adding a default label or a securityContext). It became **stable in Kubernetes v1.36** and, like VAP, needs a binding; use it for simple defaults and prefer a policy engine for complex mutation. Check the "Mutating Admission Policy" documentation for your cluster's version before relying on it, because it is newer than VAP.

### 4.7 User namespaces for Pods

Even a non-root container normally shares the host's user ID space: UID 0 inside a container is UID 0 on the node, so a container-escape bug as root is serious. **User namespaces** map container UIDs to unprivileged UIDs on the host. You turn them on per Pod with `spec.hostUsers: false`: root inside the container becomes an ordinary user outside it. The feature became **stable in v1.36**. It needs a Linux 6.3 or newer kernel, a runtime that supports it (containerd 2.0 or newer, or CRI-O) and filesystems that support idmapped mounts, so check the nodes before relying on it. It is defence in depth: use it in addition to, not instead of, the settings above.

### 4.8 Where Kyverno and OPA Gatekeeper fit

VAP and PSA are built into Kubernetes and deliberately limited. **Kyverno** (policies written as YAML) and **OPA Gatekeeper** (policies written in Rego) are policy engines installed as admission webhooks. They add what the built-ins lack: generating resources, mutating objects with rich logic, checking image signatures, background reports on existing objects and reusable policy libraries. A common stack is PSA for the baseline, VAP for simple organisation rules and an engine for complex or reporting needs. C21 teaches Kyverno and Gatekeeper in depth; here you only need to recognise the boundary.

## 5. Architecture and working principles

### 5.1 Where each control runs

| Control | Enforced by | When | Granularity |
|---|---|---|---|
| `securityContext` | The kubelet and container runtime (Linux kernel features) | When the container starts and while it runs | Per Pod or container |
| Pod Security Admission | The API server's built-in admission plugin | When a Pod is created or updated | Per namespace (label) |
| ValidatingAdmissionPolicy | The API server's CEL engine | On every matching request | Any resource; per binding |
| Policy engine webhook (Kyverno, Gatekeeper) | A Pod in the cluster called by the API server | On every matching request | Any resource; per policy |

The first row is **the actual protection**; the others are **gatekeepers that check you asked for it**. A PSA `restricted` namespace does not harden a container, it refuses Pods that have not hardened themselves.

### 5.2 Admission order

Looking back at the request chain in C15-D15 (C15-L20): authorization is done, then **mutating** admission runs (policies and webhooks that change the object), then the object is validated against its schema, then **validating** admission runs (PSA, ValidatingAdmissionPolicy, validating webhooks). Because validation comes after mutation, a mutating policy that adds `runAsNonRoot` can make a Pod pass PSA, and a validating rule sees the final object. PSA and VAP never modify a Pod; they only accept or reject it.

### 5.3 What each PSA mode costs

`enforce` adds a check on every Pod create or update, which is cheap. `warn` and `audit` do the same check and report it. Pod-creating controllers (Deployments, StatefulSets, Jobs, DaemonSets) are also checked **when you create or update the controller itself** for `warn` and `audit` modes so that you see a warning at `kubectl apply` time, which is why `warn` is so useful for finding violations during a roll-out: the warning arrives with the apply, without waiting for a Pod to fail to start.

### 5.4 Failure behaviour

- If a VAP expression fails with an error, `failurePolicy` decides (`Fail` rejects, `Ignore` allows). A policy that is *syntactically wrong* is rejected when you create it.
- If a validating **webhook** is unreachable, its own `failurePolicy` decides; a `Fail` policy with a dead webhook can block all deployments, a failure you will diagnose in C15-L28. VAP avoids that class of outage because it runs inside the API server.

## 6. Real-world engineering examples

1. **The mining container.** An exposed dashboard in a development namespace allows remote code execution. The container runs as root with default capabilities and a writable filesystem, so the attacker installs a crypto miner and downloads tools. With `runAsNonRoot`, a read-only root filesystem and `drop: ["ALL"]`, the same exploit cannot write binaries or open raw sockets, and `allowPrivilegeEscalation: false` stops the set-uid trick. The incident becomes an alert instead of a clean-up.
2. **The hostPath surprise.** A team copies a manifest that mounts `/var/run/docker.sock` "just to read container stats". Under `baseline`, `hostPath` is forbidden, so the Pod is rejected on day one rather than discovered in a security review a year later.
3. **The upgrade that tightened nothing.** A platform team labels namespaces with `enforce-version: v1.37`. When the cluster is upgraded and the standard changes in a later release, namespaces keep the old definition until the team deliberately bumps the label, so upgrades do not unexpectedly break workloads.
4. **One registry for the company.** Pulling images from random public registries is a supply-chain risk (the signing and scanning work is C21). A ValidatingAdmissionPolicy that allows only the company registry prefix, bound with `Warn` for two weeks and then `Deny`, gives developers time to move images without a flag day.

These are illustrative scenarios, not reports about named organisations.

## 7. Technical demonstration

The commands are for Linux (Ubuntu 24.04) against a kind cluster running Kubernetes v1.37. Warning text is typical; exact wording is generated by the API server of your version.

### 7.1 See what restricted would complain about

```bash
kubectl create namespace demo
kubectl run root-pod -n demo --image=docker.io/library/busybox:1.36 -- sleep 3600
kubectl label --dry-run=server --overwrite namespace demo pod-security.kubernetes.io/enforce=restricted
```

```text
Warning: existing pods in namespace "demo" violate the new PodSecurity enforce level "restricted:latest"
Warning: root-pod: allowPrivilegeEscalation != false, unrestricted capabilities, runAsNonRoot != true, seccompProfile
namespace/demo labeled (server dry run)
```

Nothing changed (it was a dry run), but you learned exactly which four things to fix in this Pod: privilege escalation, capabilities, non-root and seccomp.

### 7.2 Turn on warn and watch it teach

```bash
kubectl label namespace demo pod-security.kubernetes.io/warn=restricted
kubectl create deployment web -n demo --image=docker.io/library/busybox:1.36 -- sleep 3600
```

```text
Warning: would violate PodSecurity "restricted:latest": allowPrivilegeEscalation != false (container "busybox" must set securityContext.allowPrivilegeEscalation=false), unrestricted capabilities (container "busybox" must set securityContext.capabilities.drop=["ALL"]), runAsNonRoot != true (pod or container "busybox" must set securityContext.runAsNonRoot=true), seccompProfile (pod or container "busybox" must set securityContext.seccompProfile.type to "RuntimeDefault" or "Localhost")
deployment.apps/web created
```

The Deployment is created anyway (`warn` never blocks). Each phrase names the field to set.

### 7.3 Fix it, then enforce

```bash
kubectl patch deployment web -n demo --type=strategic -p '
spec:
  template:
    spec:
      securityContext: {runAsNonRoot: true, runAsUser: 65534, seccompProfile: {type: RuntimeDefault}}
      containers:
        - name: busybox
          securityContext: {allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: {drop: ["ALL"]}}
'
kubectl label namespace demo pod-security.kubernetes.io/enforce=restricted --overwrite
kubectl rollout status deployment/web -n demo
```

The patch produced no warning, and the rollout completes because the new Pods are compliant. UID 65534 is `nobody` in many images; it is used here because busybox needs a numeric non-root user.

Now try a privileged Pod:

```bash
kubectl run bad -n demo --image=docker.io/library/busybox:1.36 --privileged -- sleep 1
```

```text
Error from server (Forbidden): pods "bad" is forbidden: violates PodSecurity "restricted:latest": privileged (container "bad" must not set securityContext.privileged=true), allowPrivilegeEscalation != false ...
```

This is **enforce** in action: `403`, with a message that lists every violated control.

### 7.4 A policy that blocks an image registry

Apply the policy and binding from section 4.6 (bound to namespace `brewbase`), then:

```bash
kubectl run hub -n brewbase --image=docker.io/nginxinc/nginx-unprivileged:1.27-alpine
```

```text
The pods "hub" is invalid: : ValidatingAdmissionPolicy 'approved-registries' with binding 'approved-registries-brewbase' denied request: image not from an approved registry: docker.io/nginxinc/nginx-unprivileged:1.27-alpine
```

The message names the policy, the binding and your custom text. The image is never pulled; the rejection happens at admission. Replace `Deny` with `Warn` in the binding to see the same text as a warning while the Pod is created.

### 7.5 Finding out why a Deployment has no Pods

When PSA or a policy rejects the Pods a Deployment tries to create, `kubectl get pods` shows nothing. Look at the ReplicaSet:

```bash
kubectl describe replicaset -n demo -l app=web
```

```text
Warning  FailedCreate  ...  Error creating: pods "web-..." is forbidden: violates PodSecurity "restricted:latest": ...
```

Learn this reflex: **Deployment shows 0/N ready and there are no Pods: read ReplicaSet events.**

## 8. Hands-on lab

**Lab C15-LAB21, Make Brewbase pass the restricted profile** (tier `local-k8s`, free, about 60 minutes). Folder: `labs/LAB21_Make_Brewbase_Pass_The_Restricted_Profile/`.

Setup creates a kind cluster and a `brewbase` namespace with three stand-in workloads (`orders-api`, `inventory-api`, `worker`) that run as root with default capabilities, exactly as many real manifests do. You:

1. Label the namespace `warn=restricted` and `audit=restricted` and collect the warnings from a re-apply.
2. Fix every workload's securityContext (non-root, no privilege escalation, drop `ALL`, seccomp `RuntimeDefault`, read-only root filesystem with an `emptyDir` for scratch space).
3. Check with `kubectl label --dry-run=server` that nothing would violate, then switch to `enforce=restricted`.
4. Add a ValidatingAdmissionPolicy and binding that reject images outside the approved registry prefix, and prove it with a test Pod from another registry namespace.

The course's "approved registry" in this lab is the Docker Official Images namespace `docker.io/library/`; in a company it would be your own registry. `check.sh` verifies the label, healthy Pods, the policy and both rejections. `solution.sh` does it all. The security part of the **SIM-K8S** simulation (coming on the website) will let you try securityContext and PSA labels without a cluster.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Deployment `0/2` after adding `enforce`, no Pods | Pod template violates the level | `kubectl describe rs`, read `FailedCreate`, fix the template |
| `container has runAsNonRoot and image will run as root` | `runAsNonRoot: true` but the image's user is not numeric or is 0 | Set a numeric `runAsUser`, or build the image with a numeric `USER` |
| `CreateContainerConfigError` mentioning `non-numeric user` | Image `USER` is a name, not a UID | Set `runAsUser` to a number |
| Container exits with "read-only file system" | `readOnlyRootFilesystem: true` and the app writes (often `/tmp`, `/var/run`, cache dirs) | Mount `emptyDir` volumes at those paths |
| Process cannot bind port 80 | Non-root user and port below 1024 without `NET_BIND_SERVICE` | Listen on 8080 and map it with the Service |
| `restricted` still warns about `seccompProfile` | Only set on one container, or missing at Pod level | Set `spec.securityContext.seccompProfile.type: RuntimeDefault` |
| Adding the `enforce` label did not remove running root Pods | PSA does not evict existing Pods | Roll the workloads so new Pods are admitted under the level |
| Policy created but nothing is rejected | No binding, binding `validationActions` is `Warn`, or `namespaceSelector` does not match | `kubectl get validatingadmissionpolicybinding -o yaml`; check namespace labels |
| Policy creation fails with a CEL type error | Mistyped field path or wrong type | Read the error: it names the expression and the position; test in a scratch namespace |
| A `hostPath` or `privileged` DaemonSet is rejected in its namespace | The namespace is labelled `restricted` or `baseline` | Put node agents in their own namespace labelled `privileged` |

## 10. Best practices

- **Set the pod-level and container-level fields together**: `runAsNonRoot`, numeric `runAsUser`, `seccompProfile: RuntimeDefault`, `allowPrivilegeEscalation: false`, `drop: ["ALL"]`, `readOnlyRootFilesystem: true`. Put them in your Helm chart defaults (C15-L18) so every service starts hardened.
- **Roll out PSA in three steps** (warn and audit, fix, enforce) and use `kubectl label --dry-run=server` before enforcing.
- **Pin versions** (`enforce-version`) in production so upgrades do not change rules unexpectedly; update the pin deliberately.
- **Put privileged workloads in dedicated namespaces** and keep them few and reviewed.
- **Use ValidatingAdmissionPolicy for simple, in-process rules** with `Warn` first; use Kyverno or Gatekeeper (C21) when you need mutation, generation, signatures or reports.
- **Remember that PSA checks Pods.** Always look at ReplicaSet and Job events when a controller has no Pods.
- **Do not use PodSecurityPolicy examples**; they cannot work on v1.25 or newer.

## 11. Knowledge check

1. Which securityContext field prevents a process from gaining privileges through a set-uid binary? (a) `runAsNonRoot` (b) `allowPrivilegeEscalation: false` (c) `readOnlyRootFilesystem` (d) `fsGroup`.
2. A namespace is labelled `pod-security.kubernetes.io/enforce=restricted`. A Deployment with a root container is applied. What happens? (a) `kubectl apply` fails (b) the Deployment is created but its Pods are rejected (c) Pods start and a warning is logged (d) existing Pods are evicted.
3. Explain the difference between the `enforce`, `audit` and `warn` modes and describe the safest order to adopt `restricted` in a namespace that already runs workloads.
4. Name four controls that the `restricted` standard requires that `baseline` does not.
5. Why was PodSecurityPolicy removed, and what replaced it? Give two reasons it was hard to use.
6. Write a CEL expression (as it would appear in `validations[].expression`) that is true only when every container in a Pod sets `securityContext.allowPrivilegeEscalation` to `false`. State which object you need besides the policy to make it take effect.
7. Scenario: you apply `readOnlyRootFilesystem: true` to `orders-api` and it crashes with "EROFS: read-only file system, open '/tmp/cache'". Describe the fix without turning the setting off.
8. Why might a ValidatingAdmissionPolicy be a better choice than a validating webhook for a simple "images must come from our registry" rule? Give two reasons and one situation where a policy engine is still better.
9. What does `hostUsers: false` do, and what must be true of the node for it to work?

Answers are in `exercises/L21_answers.md`.

## 12. Practical assignment

The `inventory-api` team ships a Pod spec that needs two writable directories (`/tmp` and `/var/cache/inventory`) and listens on port 8080. Using the lab cluster:

1. Write a hardened Deployment `inventory-api` that passes `restricted` with `readOnlyRootFilesystem: true`, mounting `emptyDir` volumes at the two writable paths and setting CPU and memory requests and limits.
2. Create a new namespace `brewbase-agents` labelled `enforce=baseline` and `warn=restricted`. Deploy a DaemonSet that needs `hostNetwork: true` and show the result in the baseline namespace. Explain whether it is admitted and what the `warn=restricted` label tells you.
3. Write a second ValidatingAdmissionPolicy `require-owner-label` that rejects Deployments in `brewbase` without a label `team`, bound first with `validationActions: ["Warn"]`, then switched to `Deny`. Show both outcomes.

Acceptance criteria: the Deployment is Available and `kubectl label --dry-run=server --overwrite ns brewbase pod-security.kubernetes.io/enforce=restricted` prints no warning for it; the DaemonSet result is explained with the Pod Security Standards (host namespaces are forbidden by `baseline`, so `hostNetwork` is rejected there; it needs a namespace at `privileged`); the policy shows a warning, then a denial with your message. Hints: `exercises/L21_hints.md`; reference solution: `exercises/L21_solution.md`.

## 13. Lesson summary

- RBAC controls who creates Pods; securityContext, PSA and admission policies control what the Pod may contain.
- Harden containers with non-root, no privilege escalation, dropped capabilities, seccomp `RuntimeDefault` and a read-only root filesystem with `emptyDir` for scratch space.
- Pod Security Standards: `privileged`, `baseline`, `restricted`; applied per namespace with `enforce`, `audit` and `warn` labels, optionally version-pinned. Roll out with warn, fix, enforce, and preview with `--dry-run=server`.
- PSA acts on Pods; a Deployment with bad Pods is accepted and its ReplicaSet reports `FailedCreate`.
- PodSecurityPolicy was removed in v1.25; PSA replaced the common cases and VAP (GA in v1.30) lets you write custom CEL rules without a webhook. MutatingAdmissionPolicy and user namespaces (`hostUsers: false`) are stable in v1.36.
- Kyverno and OPA Gatekeeper cover what the built-ins do not; C21 teaches them.

## 14. Further learning

- Kubernetes Security Checklist (`k8s_security_checklist`): Pod security items, https://kubernetes.io/docs/concepts/security/security-checklist/ (Kubernetes project).
- Kubernetes documentation (`k8s_docs`): the "Pod Security Standards", "Pod Security Admission" and "Validating Admission Policy" pages, https://kubernetes.io/docs/home/ (Kubernetes project).
- kind (`kind`): how the lab clusters are configured, https://kind.sigs.k8s.io/ (Kubernetes SIG Testing).
- Optional: C21 for Kyverno, OPA Gatekeeper and image signature policies; C12-L18 for the container-side view of the same hardening.
