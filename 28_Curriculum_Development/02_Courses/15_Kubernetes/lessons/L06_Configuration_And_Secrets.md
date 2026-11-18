---
id: C15-L06
course: C15
module: C15-M2
title: Configuration and Secrets
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C15-L05]
environment: local-k8s
cost: "Free. kind and kubectl on a laptop or VM; public images only."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine", "kind v0.33.0", "kubectl v1.37.0", "python3 (check script only)"]
diagrams: []
labs: [C15-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Configuration and Secrets

## 1. Lesson introduction

A developer commits a Deployment manifest to the Brewbase repository. It contains `DB_PASSWORD: "hunter2"` in plain text, and the same file is applied to staging and production by editing it. Two weeks later someone changes a feature flag by editing the ConfigMap and is surprised that half the pods still show the old behaviour. A security review then asks, "Who can read the database password?" and the honest answer is "anyone who can read this repository, any Deployment in this namespace, and anyone who can list Secrets".

In C12 you met the principle "build once, configure at run time": the same image must run in every environment, with settings supplied from outside. Kubernetes gives you objects for that: **ConfigMaps** for ordinary settings and **Secrets** for sensitive values, delivered to pods as environment variables or as files. But the details decide whether the system behaves: some delivery methods update live and some never do; a Secret is *encoded*, not *encrypted*; and who may read it is a matter of RBAC and cluster configuration, not of the object type.

This lesson teaches how to create and consume both objects, which update paths reach running pods and which need a restart, what protects Secrets and what does not, and how to give a pod information about itself with the Downward API and projected volumes. The lab moves Brewbase's settings and credentials out of the Deployment specs.

**The problem this lesson solves:** putting configuration and credentials inside images or Deployment specs makes releases fragile and leaks secrets; using ConfigMaps and Secrets incorrectly gives stale settings or a false sense of security.

## 2. Prerequisites

- [C15-L05](L05_Deployments_ReplicaSets_And_Rolling_Updates.md): Deployments, rollouts, `kubectl rollout restart`.
- [C12-L12](../../12_Docker/lessons/L12_Volumes_Bind_Mounts_And_Tmpfs_Keeping_Data_And_Configuration.md): configuration and secrets in containers (environment variables, mounted files); [C12-L18](../../12_Docker/lessons/L18_Container_Security_Basics_Hardening_Images_And_Runtime_Settings.md): why secrets do not belong in images.
- Understanding of base64 as an encoding (you can run `echo -n hi | base64`).

**Self-check:**

1. Why is a password in a Dockerfile `ENV` a problem? (It becomes part of the image layers and `docker inspect` output, readable by anyone with the image.)
2. What is the difference between an environment variable and a file mount for delivering a setting? (An environment variable is fixed at process start; a file can be re-read or change while the process runs.)
3. Can base64 text be reversed without a key? (Yes, trivially; it is encoding, not encryption.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Supply configuration to pods from ConfigMaps and Secrets as environment variables and mounted files.
2. Explain which update paths reach running pods (mounted files) and which require a restart (environment variables, `subPath`).
3. Explain why base64 Secrets are not encryption and list the controls that protect them (RBAC, encryption at rest, external stores).
4. Expose pod metadata with the Downward API and combine sources with projected volumes.

## 4. Conceptual explanation

### 4.1 ConfigMaps

A **ConfigMap** is a namespaced object that holds non-sensitive configuration as key-value pairs. Values are strings in `data` (UTF-8 text) or base64 in `binaryData` (arbitrary bytes). The total size is limited to 1 MiB, so it holds settings, not datasets. A value can be one line (`LOG_LEVEL: info`) or a whole file (`nginx.conf: |` followed by the file's content).

Create one in three ways:

```bash
kubectl create configmap brewbase-config --from-literal=LOG_LEVEL=info --from-literal=APP_MODE=demo
kubectl create configmap nginx-conf --from-file=nginx.conf              # key = file name, value = file content
kubectl create configmap app-env --from-env-file=app.env                # each KEY=VALUE line becomes a key
```

or write the YAML (`kind: ConfigMap` with `data:`) and keep it in Git next to the Deployment. Generating YAML with `--dry-run=client -o yaml` is a convenient way to start.

### 4.2 Delivering configuration to a container

There are four ways, and they behave differently.

**A single key as an environment variable:**

```yaml
env:
  - name: APP_MODE
    valueFrom:
      configMapKeyRef:
        name: brewbase-config
        key: APP_MODE
        optional: false        # true: start even if the key or ConfigMap is missing
```

**All keys as environment variables** with `envFrom` (key names must be valid variable names; an optional `prefix` avoids clashes):

```yaml
envFrom:
  - configMapRef:
      name: brewbase-config
  - secretRef:
      name: brewbase-db
    prefix: DB_
```

**As files** by mounting the ConfigMap as a volume: each key becomes a file named after the key, in the mount directory.

```yaml
volumes:
  - name: config
    configMap:
      name: brewbase-config
      items:                      # optional: choose keys and file names
        - key: settings.json
          path: settings.json
containers:
  - name: orders-api
    volumeMounts:
      - name: config
        mountPath: /config
```

**As command-line arguments**, by first defining an environment variable and then referring to it as `$(NAME)` in `args`.

If a referenced ConfigMap, Secret or required key does not exist, the pod cannot start: it shows `CreateContainerConfigError`, and `kubectl describe pod` names the missing object. Use `optional: true` only when the application truly works without it.

### 4.3 What updates and what does not

This is the most common source of surprise.

| Delivery | Reaches running pods after the ConfigMap changes? |
|---|---|
| Environment variable (`env`, `envFrom`) | **No.** Fixed when the container starts. A new value needs a new container (restart or rollout). |
| Volume mount of the whole ConfigMap (or selected `items`) | **Yes, eventually.** The kubelet refreshes the files, typically within a minute or two (its sync period plus cache delay). The application must re-read the file to notice. |
| Volume mount with **`subPath`** | **No.** A `subPath` mount (used to place one file in an existing directory) is a direct bind of one file and never updates. |
| Command-line arguments | **No.** Fixed at start. |

How the live update works: the kubelet writes the files into a hidden timestamped directory and switches a symlink (`..data`) atomically, so a reader never sees a half-written file. That is why a mounted ConfigMap is a directory of symlinks, and why `subPath` (which binds a file inside the old directory) misses the switch.

Consequences for design. If a setting must change without restarting the process, deliver it as a **file** and make the application re-read it (or reload on a signal). If the application reads configuration only at start, treat a change as a deployment: make the pods roll (section 4.7). Do not assume an edit to a ConfigMap changes behaviour; test it.

### 4.4 Immutable ConfigMaps and Secrets

Setting `immutable: true` on a ConfigMap or Secret forbids any change to its `data` (you may only delete and recreate it). Benefits: protection against accidental edits that would take down every pod at once, and lower load on the API server because kubelets stop watching immutable objects. Pattern: give configuration versioned names (`brewbase-config-v7`), mark them immutable and change the Deployment to reference the new name. The reference change is a pod-template change, so the Deployment **rolls automatically**, and the old config stays available for rollback.

### 4.5 Secrets

A **Secret** has the same shape as a ConfigMap but is meant for sensitive data: passwords, tokens, keys, certificates. Values are stored base64-encoded in `data`. For convenience you may write plain text in `stringData`; the API server encodes it when storing. Size limit 1 MiB.

Secrets have a **type** that tells tools what keys to expect:

| Type | Purpose | Required keys |
|---|---|---|
| `Opaque` | the default; arbitrary keys | none |
| `kubernetes.io/tls` | a TLS certificate and key | `tls.crt`, `tls.key` |
| `kubernetes.io/dockerconfigjson` | credentials for a container registry (`imagePullSecrets`) | `.dockerconfigjson` |
| `kubernetes.io/basic-auth`, `kubernetes.io/ssh-auth` | username and password, or SSH key | `username`/`password`; `ssh-privatekey` |
| `kubernetes.io/service-account-token` | a long-lived ServiceAccount token (legacy) | created only on request |

Prefer the helper commands: `kubectl create secret generic brewbase-db --from-literal=username=... --from-literal=password=...`, `kubectl create secret tls`, `kubectl create secret docker-registry`. About service account tokens: modern clusters give pods short-lived, automatically rotated tokens through a projected volume (C15-L20); do not create the legacy long-lived token Secrets unless a tool forces you to.

A classic trap: `echo "mypassword" | base64` includes the newline, so the stored password has a trailing newline and authentication fails. Use `echo -n` or `--from-literal`.

### 4.6 What a Secret does and does not protect

Be exact about this, because people trust Secrets more than they should.

- **Base64 is an encoding, not encryption.** `kubectl get secret x -o yaml` followed by `base64 -d` reveals the value. The format is there to carry binary data, not to hide it.
- **Anyone with `get`, `list` or `watch` on Secrets in a namespace can read every value.** `list` returns the values too, not just names. Grant these verbs very sparingly; do not give them to broad roles. Also, anyone who can **create a pod** in the namespace can mount a Secret into it and print it, so pod creation rights are Secret read rights in practice (C15-L20, C15-L21).
- **In etcd** Secrets are stored unencrypted by default, so a copy of the etcd data or a backup exposes them. **Encryption at rest** is an API server setting (an `EncryptionConfiguration` with a provider such as AES-CBC, secretbox or a KMS plug-in), and managed services usually offer it as an option. It protects the disk, not a user with API access.
- **On the node,** Secret volumes are mounted from memory (`tmpfs`), so they are not written to the node's disk; but anyone with root on the node can read them.
- **Environment variables are leaky.** They appear in `/proc/<pid>/environ`, in crash dumps, in `docker inspect`-style outputs, and are inherited by child processes and sometimes logged. A mounted file with restrictive permissions (`defaultMode: 0400`) is a safer default for high-value secrets.
- **Git is not a vault.** Never commit plain Secret manifests. Options: create Secrets out of band; encrypt them in Git (Sealed Secrets, SOPS; C15-L30); or keep the value in an **external secret store** (cloud secret managers, HashiCorp Vault or its open-source fork OpenBao) and synchronise it into the cluster with the External Secrets Operator or mount it with the Secrets Store CSI Driver (C21 covers the programme side).

The controls therefore stack: *least-privilege RBAC* (who can read), *encryption at rest* (disk and backups), *external stores and rotation* (lifecycle), *mounted files rather than env vars* (leak surface), and *never in Git in clear text*.

### 4.7 Rolling a Deployment when configuration changes

If the application reads config at start (environment variables, or files read once), the pods must be recreated for the change to take effect. Three approaches:

1. **Manual:** `kubectl rollout restart deploy/orders-api` after changing the ConfigMap.
2. **Checksum annotation:** put a hash of the config in the pod template, for example `checksum/config: <sha256 of the ConfigMap data>`. When the config changes, the annotation changes, the template hash changes, and the Deployment rolls. Helm charts commonly do this (C15-L18).
3. **Versioned immutable ConfigMaps** as in 4.4, where a new name is a template change by itself.

An alternative is an in-cluster controller such as Reloader that watches ConfigMaps and restarts workloads; it solves the same problem with a moving part to operate.

### 4.8 The Downward API

Sometimes a pod needs facts about itself: its name (for log fields), namespace, node, IP, labels, or its own CPU and memory limits (to size a thread pool). The **Downward API** exposes them without calling the API server, as environment variables or files.

```yaml
env:
  - name: POD_NAME
    valueFrom:
      fieldRef:
        fieldPath: metadata.name
  - name: POD_NAMESPACE
    valueFrom:
      fieldRef:
        fieldPath: metadata.namespace
  - name: NODE_NAME
    valueFrom:
      fieldRef:
        fieldPath: spec.nodeName
  - name: MEMORY_LIMIT_BYTES
    valueFrom:
      resourceFieldRef:
        containerName: orders-api
        resource: limits.memory
```

Available `fieldRef` paths include `metadata.name`, `metadata.namespace`, `metadata.uid`, `metadata.labels['key']`, `metadata.annotations['key']`, `spec.nodeName`, `spec.serviceAccountName`, `status.podIP`, `status.hostIP`. The complete **labels and annotations maps** (not single keys) are available only as files through a `downwardAPI` volume, and those files do update when labels change. `resourceFieldRef` supports `requests`/`limits` for `cpu`, `memory`, `ephemeral-storage`, with an optional `divisor` to choose units.

### 4.9 Projected volumes

A **projected volume** merges several sources into one directory: `configMap`, `secret`, `downwardAPI`, `serviceAccountToken` and `clusterTrustBundle`. It lets you hand an application one `/config` directory instead of many mounts:

```yaml
volumes:
  - name: config
    projected:
      sources:
        - configMap:
            name: brewbase-config
            items: [{key: settings.json, path: settings.json}]
        - secret:
            name: brewbase-db
            items: [{key: password, path: db-password, mode: 0400}]
        - downwardAPI:
            items:
              - path: labels
                fieldRef: {fieldPath: metadata.labels}
```

All entries keep the live-update behaviour of their source type (so a `subPath` caveat does not arise unless you add one). Paths must not collide. The lab uses a projected volume that combines the ConfigMap file and the pod's labels.

## 5. Architecture and working principles

### 5.1 How configuration gets from the API to a process

1. You create the ConfigMap or Secret; the API server stores it in etcd (Secrets unencrypted unless encryption at rest is on).
2. The scheduler places a pod that references it. The scheduler does not check that the object exists.
3. On the node, the **kubelet** fetches the referenced objects (it is authorised to read exactly the Secrets and ConfigMaps of pods bound to its node, through the node authoriser) and prepares the pod.
4. For **environment variables** the kubelet resolves the values once and passes them to the container runtime in the container's environment. The process cannot see later changes.
5. For **volumes** the kubelet writes files into a directory on the node (Secrets on `tmpfs`) and bind-mounts it into the container. It re-syncs periodically and swaps the `..data` symlink atomically when content changes.
6. If anything required is missing the container is never created and the pod shows `CreateContainerConfigError` (events say which object or key).

### 5.2 Choosing the delivery method

| Need | Use | Why |
|---|---|---|
| A few scalar settings read at start (12-factor style) | `env` with `configMapKeyRef` | simplest; visible in `describe` |
| Many keys for one component | `envFrom` | less YAML; mind name clashes |
| A config file (nginx.conf, settings.json) | volume mount (directory) | the app expects a file; updates propagate |
| One file into an existing directory | volume with `subPath` | works, but never updates |
| A password or key | Secret as a file with mode `0400`; env only if the app cannot read files | smaller leak surface |
| Information about the pod itself | Downward API (env or file) | no API call needed |
| Several sources in one directory | projected volume | one mount |

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the secret in Git.** A team discovers a database password in the history of their manifests repository. They rotate the password, move the value to an external secret manager, and use the External Secrets Operator to create the Kubernetes Secret in the cluster; Git now holds only the reference (`secretKey: brewbase/db`). A pre-commit scan blocks future plain Secrets. Lesson: removing the file does not remove the history; rotation does.

**Example 2: the flag that did not flip.** An operator edits the ConfigMap key `FEATURE_PROMO=on` and nothing changes for hours. The application reads the value from an environment variable. After the team adds a checksum annotation to the pod template, every change to the ConfigMap triggers a rolling update, and "edit config" and "deploy" become the same action with the same audit trail.

**Example 3: `subPath` and the stale certificate.** A proxy mounts a certificate Secret with `subPath` to put one file into `/etc/ssl`. After rotation, the Secret holds the new certificate but the proxy keeps serving the old one for weeks, until a pod restarts. The team changes to a directory mount and a reload on file change, and monitors certificate expiry.

**Example 4: who can read what.** An audit finds that a CI service account has the `list` verb on Secrets across the namespace because of a generic "viewer" role. Since `list` returns values, the "read-only" account could read every credential. They replace it with a role that grants `get` on two named Secrets (C15-L20).

## 7. Technical demonstration

For **Ubuntu 24.04**, kind cluster `c15-lab06`, namespace `lab06` (the lab's stand-ins). Outputs are typical, not captured.

### 7.1 Create a ConfigMap and a Secret

```bash
kubectl -n lab06 create secret generic brewbase-db \
  --from-literal=username=brewbase --from-literal=password='lab-only-not-a-real-secret'
kubectl -n lab06 get secret brewbase-db -o yaml | head -n 12
kubectl -n lab06 get secret brewbase-db -o jsonpath='{.data.password}' | base64 -d; echo
```

```text
apiVersion: v1
data:
  password: bGFiLW9ubHktbm90LWEtcmVhbC1zZWNyZXQ=
  username: YnJld2Jhc2U=
kind: Secret
...
lab-only-not-a-real-secret
```

The value is one command away from plain text. This is why who may `get` the Secret matters more than the encoding.

### 7.2 Wire them into a Deployment

The finished lab manifest (`files/brewbase-config.yaml`) uses `configMapKeyRef`, `secretKeyRef` and a Downward API `fieldRef`:

```yaml
env:
  - name: APP_MODE
    valueFrom: {configMapKeyRef: {name: brewbase-config, key: APP_MODE}}
  - name: DB_PASSWORD
    valueFrom: {secretKeyRef: {name: brewbase-db, key: password}}
  - name: POD_NAME
    valueFrom: {fieldRef: {fieldPath: metadata.name}}
```

Apply, then check what the pod sees:

```bash
kubectl -n lab06 apply -f brewbase-config.yaml
kubectl -n lab06 exec deploy/orders-api -- wget -qO- localhost:3000/env.txt
```

```text
pod=orders-api-6f5b9c7d8-xk2lp db_user=brewbase mode=demo
```

Confirm that the Deployment no longer contains the password: `kubectl -n lab06 get deploy orders-api -o yaml | grep -c lab-only` prints `0`. (The pod's environment does hold it: `kubectl exec ... -- env | grep DB_`; that is the leak surface discussed in 4.6.)

### 7.3 Watch which update paths work

```bash
kubectl -n lab06 patch configmap brewbase-config --type merge \
  -p '{"data":{"APP_MODE":"live","settings.json":"{\"max_items\": 20, \"banner\": \"autumn\"}\n"}}'
for i in $(seq 1 12); do
  kubectl -n lab06 exec deploy/orders-api -- sh -c 'wget -qO- localhost:3000/settings.json; wget -qO- localhost:3000/env.txt'
  sleep 10
done
```

```text
{"max_items": 20, "banner": "welcome"}
pod=orders-api-... mode=demo
...
{"max_items": 20, "banner": "autumn"}      # after roughly a minute, with no restart
pod=orders-api-... mode=demo               # still the old environment
```

The file changed in place, the environment did not. Now make the environment change count:

```bash
kubectl -n lab06 rollout restart deploy/orders-api
kubectl -n lab06 rollout status deploy/orders-api
kubectl -n lab06 exec deploy/orders-api -- wget -qO- localhost:3000/env.txt     # mode=live
```

### 7.4 The `subPath` trap

Add a second volume mount of the same ConfigMap with `subPath: settings.json` to a scratch pod and repeat the patch: that file never changes while the directory mount does. Look at the file layout to see why:

```bash
kubectl -n lab06 exec deploy/orders-api -- ls -la /config
```

```text
drwxrwxrwt ... ..2026_11_17_10_31_02.123456789
lrwxrwxrwx ... ..data -> ..2026_11_17_10_31_02.123456789
lrwxrwxrwx ... settings.json -> ..data/settings.json
```

The visible files are symlinks through `..data`; each update creates a new timestamped directory and re-points `..data`.

### 7.5 Immutable, versioned configuration

Write the ConfigMap with `immutable: true` and a versioned name, and point the Deployment at it:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: brewbase-config-v2
  namespace: lab06
immutable: true
data:
  APP_MODE: "live"
```

Change `configMapKeyRef.name` in the Deployment from `brewbase-config` to `brewbase-config-v2` and apply: the pod template changed, so the Deployment rolls, and `kubectl rollout undo` returns to the old name. Trying to edit the data of `brewbase-config-v2` afterwards is rejected by the API server with a message that the field is immutable.

### 7.6 Show who can read Secrets

```bash
kubectl -n lab06 auth can-i get secrets --as=system:serviceaccount:lab06:default
kubectl -n lab06 auth can-i list secrets
```

The default service account normally cannot; your own kind admin identity can. Always test an identity, not an assumption.

## 8. Hands-on lab

**C15-LAB06: Configure Brewbase without rebuilding images** (tier: local-k8s, free, about 60 minutes). Full instructions: `labs/LAB06_Configure_Brewbase_Without_Rebuilding_Images/README.md`.

You start from Brewbase API stand-ins whose Deployments carry credentials and settings, move the settings into a ConfigMap and the credentials into a Secret, add the pod name through the Downward API, change a setting, and show which pods see it without a restart. Success: `bash check.sh` finds no credentials in the Deployment specs and the APIs report the new setting.

```bash
cd labs/LAB06_Configure_Brewbase_Without_Rebuilding_Images
bash setup.sh      # the "before" state
bash check.sh      # FAIL until the refactoring is done
```

`bash solution.sh` performs the lab; `bash cleanup.sh` removes it. The credentials are fake lab values.

**In-browser practice.** No simulation is planned for this lesson; use the kind lab.

**Honest status.** Not run end to end (authored without Docker). Manifests validated offline against the Kubernetes 1.37 schemas; the credential scan logic was run against sample JSON. Propagation timing and outputs are expected, not observed.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `CreateContainerConfigError` | referenced ConfigMap, Secret or key missing | `kubectl describe pod` names it; create it or fix the reference |
| Edited ConfigMap, no behaviour change | value delivered as env var, or app reads the file once | restart the pods; or make the app re-read |
| Mounted file never updates | `subPath` mount | mount the directory instead |
| Authentication fails with a "correct" password | trailing newline from `echo \| base64` | `echo -n`, or `--from-literal` |
| `illegal base64 data` | wrong encoding or whitespace in `data:` | use `stringData` or `--from-literal` |
| `envFrom` ignores some keys | key names are not valid environment variable names (for example contain `-` or `.`) | rename keys, or mount as files; check events |
| Secret visible in Git history | plain Secret manifest committed | rotate the secret; use SOPS, Sealed Secrets or an external store |
| "Forbidden" reading a Secret you created | RBAC: no `get` on secrets | expected; see C15-L20 |
| Large config rejected | over 1 MiB | split, or mount from a volume or image |
| Changing an immutable ConfigMap fails | `immutable: true` | create a new versioned object and update the reference |
| Rolling restarts on every apply | a generated name or random suffix in the template | pin names and sort generated lists |

## 10. Best practices

- **Build once, configure per environment**: no settings in images, and none hard-coded in Deployment specs.
- **Secrets never in plain text in Git.** Use out-of-band creation, SOPS or Sealed Secrets, or an external secret store with rotation.
- **Least-privilege RBAC for Secrets**: never `list` or `watch` Secrets cluster-wide; remember that pod creation can read Secrets.
- **Turn on encryption at rest** (or use a managed service that does) and protect etcd backups.
- **Prefer mounted files for secrets**, with `defaultMode: 0400` and a non-root `fsGroup`; keep env vars for non-sensitive settings.
- **Make config changes deployments:** checksum annotations or versioned immutable ConfigMaps so a change rolls pods and can be rolled back.
- **Avoid `subPath`** for anything that must update; mount directories.
- **Use the Downward API** for pod identity in logs and metrics instead of calling the API server.
- **Document each key** (owner, default, restart required?) next to the ConfigMap.

## 11. Knowledge check

Answers are in `exercises/L06_answers.md`.

1. **(Multiple choice)** A ConfigMap key is injected as an environment variable. After you edit the ConfigMap, what happens in running pods? a) the value changes within a minute  b) the value changes immediately  c) nothing, until the container restarts  d) the pod is deleted
2. **(Multiple choice)** Which delivery will **never** reflect a ConfigMap update in a running pod? a) directory mount  b) projected volume  c) `subPath` mount  d) `downwardAPI` labels file
3. **(Conceptual)** A colleague says "Secrets are safe because they are base64 encoded". Correct this and list three real controls.
4. **(Scenario)** `kubectl get pods` shows `CreateContainerConfigError` for a new pod. Name two causes related to this lesson and the command that tells you which.
5. **(Practical)** Write the command to create a Secret `db` with keys `username=app` and `password=s3cr3t` without leaving the password in a file, and the command to read the password back as plain text.
6. **(Scenario)** A developer says "I changed the ConfigMap and the pods did not pick it up; the Deployment says unchanged". Give two ways to make a ConfigMap change roll the Deployment automatically.
7. **(Conceptual)** Why is the RBAC verb `list` on Secrets dangerous, and why can a user who can create pods read Secrets even without `get`?
8. **(Practical)** Write the YAML fragment that exposes the pod's own name and its memory limit (in MiB) as environment variables.
9. **(Interpretation)** The ConfigMap is mounted at `/config` and `ls -la /config` shows `settings.json -> ..data/settings.json` and a `..data` symlink. What mechanism is this, and what does it guarantee?
10. **(Scenario)** You must give a pod a TLS certificate that is rotated every 60 days without restarting the pod. Which Secret type and delivery do you use, and what must the application do?

## 12. Practical assignment

**Scenario.** The Brewbase platform team wants a configuration convention for all services, and a reviewable demonstration that credentials do not leak through Deployment specs or Git.

**Requirements.** On the LAB06 cluster (or a fresh one):

1. Deliver three kinds of settings to `orders-api` stand-ins: an environment variable from a ConfigMap, a settings **file** from the same ConfigMap, and credentials from a Secret **as a file** with mode `0400` (not an environment variable). Use a projected volume for the two files.
2. Add Downward API values for pod name, namespace, node name and the memory limit.
3. Demonstrate in one script `demo.sh`: (a) the file changes without a restart; (b) the env var does not; (c) a `subPath` mount of the same key stays stale; (d) a checksum annotation turns a config change into a rolling update. Capture the output.
4. Make a second ConfigMap immutable and show the rollout when the reference changes and the API rejection when you try to edit it.
5. Write `secrets-review.md`: for your Secret list who can read it in your cluster (`kubectl auth can-i` for three identities), where it is stored (etcd, node tmpfs), and one improvement for each of: RBAC, storage, Git, lifecycle.
6. Run a scan script `no-creds.sh` that fails if any Deployment, Pod template or ConfigMap in the namespace contains the test password string, and show it failing on the "before" manifest and passing on yours.

**Acceptance criteria:** `demo.sh` output proves all four behaviours; credentials appear in no Deployment or ConfigMap; the Secret is mounted with mode `0400` and the pod can read it; `no-creds.sh` exits 1 on the before-state and 0 on yours; the review names concrete controls.

Hints: `exercises/L06_hints.md`. Reference solution: `exercises/L06_solution.md`.

## 13. Lesson summary

- ConfigMaps hold non-sensitive settings; Secrets hold sensitive values. Both are namespaced, limited to 1 MiB and consumed as env vars, files, or arguments.
- Environment variables and `subPath` mounts are fixed at start; directory mounts update in place (atomic symlink swap, with a delay); the application must re-read files.
- Make config changes roll pods deliberately: `rollout restart`, checksum annotations, or versioned immutable objects.
- Secrets are base64-encoded, not encrypted. Protection is layered: least-privilege RBAC (including pod-creation rights), encryption at rest, mounted files rather than env vars, external stores and rotation, and never plain in Git.
- Secret types (`Opaque`, `tls`, `dockerconfigjson`, `basic-auth`, `ssh-auth`, legacy `service-account-token`) tell tools which keys to expect.
- The Downward API exposes pod facts as env vars or files; projected volumes merge several sources into one directory.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes authors), <https://kubernetes.io/docs/home/>: "ConfigMaps", "Secrets", "Good practices for Kubernetes Secrets" and "Downward API".
- **Kubernetes security checklist** (Kubernetes authors), <https://kubernetes.io/docs/concepts/security/security-checklist/>: the Secrets and RBAC items.
- Next lesson: [C15-L07](L07_Health_Resources_And_Quality_Of_Service.md).

