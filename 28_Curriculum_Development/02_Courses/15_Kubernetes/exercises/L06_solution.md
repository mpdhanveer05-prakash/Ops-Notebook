# C15-L06 assignment: reference solution and marking notes

Authoring note: not run on a cluster; behaviour described is expected, not observed.

## Reference manifest fragments

```yaml
spec:
  securityContext:
    fsGroup: 1000
  containers:
    - name: orders-api
      env:
        - {name: APP_MODE, valueFrom: {configMapKeyRef: {name: brewbase-config, key: APP_MODE}}}
        - {name: POD_NAME, valueFrom: {fieldRef: {fieldPath: metadata.name}}}
        - {name: POD_NAMESPACE, valueFrom: {fieldRef: {fieldPath: metadata.namespace}}}
        - {name: NODE_NAME, valueFrom: {fieldRef: {fieldPath: spec.nodeName}}}
        - {name: MEMORY_LIMIT_MIB, valueFrom: {resourceFieldRef: {containerName: orders-api, resource: limits.memory, divisor: 1Mi}}}
      resources:
        limits: {memory: 64Mi}
      volumeMounts:
        - {name: config, mountPath: /config, readOnly: true}
  volumes:
    - name: config
      projected:
        defaultMode: 0440
        sources:
          - configMap: {name: brewbase-config, items: [{key: settings.json, path: settings.json}]}
          - secret: {name: brewbase-db, items: [{key: password, path: db-password, mode: 0400}]}
```

With `fsGroup`, files are group-readable; a mode of `0400` for a non-root user also needs the file owner to match, so in practice use `0440` with `fsGroup` for non-root containers and say so in the notes (the Kubernetes documentation discusses this interaction).

## demo.sh expected output summary

| Step | Expected |
|---|---|
| (a) patch ConfigMap, poll the file | new content in about one to two minutes, no restart (RESTARTS unchanged) |
| (b) poll env var | old value until restart |
| (c) `subPath` mount of the same key | old content forever (until the pod is recreated) |
| (d) checksum annotation changed | new ReplicaSet created; `rollout status` completes; env var shows the new value |

## Immutable ConfigMap

`immutable: true` on `brewbase-config-v2`; changing the Deployment's reference rolls the pods; editing `data` is rejected by the API server ("field is immutable when `immutable` is set" or similar wording; the exact text is version dependent).

## secrets-review.md model content

- Who can read: cluster-admin identity (yes), a namespace `default` service account (no unless granted), a made-up user (no). Remember that anyone who can create a pod in the namespace can read it indirectly.
- Where stored: etcd (unencrypted unless encryption at rest is configured; kind does not enable it by default), node tmpfs while mounted, and in the container as a file.
- Improvements: RBAC (named `get` only, review pod-create rights); storage (enable encryption at rest, protect etcd backups); Git (SOPS/Sealed Secrets or external store, no plain manifests); lifecycle (rotation schedule, short-lived credentials, audit logs).

## Marking table (12 points)

| Criterion | Points |
|---|---|
| Env, settings file and credentials file delivered correctly via projected volume; Secret file mode set and readable | 3 |
| Downward API values including memory limit in MiB | 1 |
| `demo.sh` proves the four behaviours with captured output | 4 |
| Immutable ConfigMap pattern demonstrated | 1 |
| `secrets-review.md` with identities tested and concrete improvements | 2 |
| `no-creds.sh` fails before and passes after | 1 |

## Common errors

- Putting the Secret value into a ConfigMap or `stringData` in a committed file and then claiming the lab shows "no credentials in Git".
- Using `subPath` for the settings file and wondering why (a) fails.
- Computing the checksum from the ConfigMap but never writing it into the pod template, so nothing rolls.
- Forgetting that a non-root process cannot read a file mode `0400` owned by root: use `fsGroup`/`defaultMode` consistently.
