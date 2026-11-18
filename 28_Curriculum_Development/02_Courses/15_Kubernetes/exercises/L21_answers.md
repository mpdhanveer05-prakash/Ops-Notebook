# C15-L21 Pod security: knowledge check answers

1. **(b) `allowPrivilegeEscalation: false`.** It sets `no_new_privs`, so a set-uid binary cannot raise privileges. `runAsNonRoot` only refuses to start as UID 0, `readOnlyRootFilesystem` limits writes, `fsGroup` controls volume ownership.

2. **(b) The Deployment is created but its Pods are rejected.** PSA checks Pods, so the apply succeeds (at most with a warning from the `warn` mode) and the ReplicaSet reports `FailedCreate` events. Existing Pods are not evicted (d is wrong).

3. `enforce` rejects violating Pods; `audit` allows them but records an audit annotation; `warn` allows them and returns a warning to the user. Safe order: set `warn` and `audit` to `restricted` (nothing breaks), collect and fix the violations (use `kubectl label --dry-run=server` to list existing violators), re-roll the workloads, confirm no warnings, then add `enforce=restricted` (preferably with a version pin). Credit the idea of gradual adoption and a dry run.

4. Any four of: `runAsNonRoot: true`; not running as UID 0; `allowPrivilegeEscalation: false`; `capabilities.drop: ["ALL"]` (only `NET_BIND_SERVICE` may be added); `seccompProfile` of `RuntimeDefault` or `Localhost`; a restricted list of volume types. (`baseline` only blocks known-dangerous settings such as privileged containers, host namespaces and `hostPath`.)

5. It was deprecated in v1.21 and removed in v1.25 because it was hard to use correctly and could not be adopted safely. Two reasons (any two): policy selection depended on RBAC `use` permissions and an ordering rule that was hard to predict; it mixed mutation with validation; it had no dry-run or warn mode, so enabling it could lock out the cluster; it was awkward to audit. Pod Security Admission replaced the common cases (three standards chosen by namespace label with audit and warn modes); ValidatingAdmissionPolicy, Kyverno and Gatekeeper cover custom rules.

6. `object.spec.containers.all(c, has(c.securityContext) && has(c.securityContext.allowPrivilegeEscalation) && c.securityContext.allowPrivilegeEscalation == false)`. Besides the policy you need a **ValidatingAdmissionPolicyBinding** (with `validationActions` such as `Deny`); without it the policy does nothing. Accept equivalent expressions that handle the missing field safely (a plain `c.securityContext.allowPrivilegeEscalation` access on an unset field would error).

7. Keep the filesystem read-only and give the application a writable path: add `volumes: [{name: tmp, emptyDir: {}}]` and `volumeMounts: [{name: tmp, mountPath: /tmp}]` (or the specific cache directory). The error names the path, so mount an `emptyDir` exactly there. Optionally set a `sizeLimit`.

8. Any two: it runs inside the API server (no extra network hop or latency); no webhook Pod, certificate or Service to keep alive, so no outage class where a dead webhook blocks all changes; policies are plain Kubernetes objects with `Warn`/`Audit`/`Deny` roll-out and CEL type checking at creation; no extra component to patch. A policy engine is still better when you need mutation with complex logic, resource generation, image signature verification, background reports on existing objects or a shared policy library.

9. `hostUsers: false` puts the Pod in a user namespace, so container UIDs (including root) map to unprivileged UIDs on the host, limiting the damage of a container escape. It needs a Linux kernel of at least 6.3 (idmapped mounts), a runtime that supports it (for example containerd 2.0 or newer, or CRI-O) and filesystems that support idmapped mounts. It is stable in v1.36.
