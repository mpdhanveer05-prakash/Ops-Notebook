# C15-L06 Configuration and Secrets: knowledge check answers

1. **c.** Environment variables are resolved once when the container starts; the running process never sees later edits. A restart or rollout is needed.

2. **c.** A `subPath` mount binds one file from the old directory and misses the atomic symlink swap the kubelet performs on update, so it stays stale. Directory mounts, projected volumes and the Downward API labels file all update.

3. Base64 is an encoding that anyone can reverse (`base64 -d`); it provides no confidentiality. Real controls (any three): least-privilege RBAC (no broad `get`/`list`/`watch` on Secrets, careful pod-creation rights); encryption at rest in etcd (and encrypted backups); external secret stores with rotation (Vault/OpenBao, cloud secret managers) synchronised by an operator or CSI driver; mounting as files with restrictive modes instead of environment variables; keeping Secrets out of Git in plain text (SOPS, Sealed Secrets); audit logging of Secret access.

4. (1) The referenced ConfigMap or Secret does not exist (wrong name or wrong namespace). (2) The object exists but the referenced key is missing (and `optional` is not set). Also possible: a typo in `configMapKeyRef`/`secretKeyRef`. `kubectl describe pod <name>` shows the event naming the missing object or key.

5. `kubectl create secret generic db --from-literal=username=app --from-literal=password='s3cr3t'` (the password appears in your shell history; use `--from-file` with a file in a protected directory, or read from a prompt, to avoid that). Read: `kubectl get secret db -o jsonpath='{.data.password}' | base64 -d`.

6. (a) Add a checksum annotation to the pod template (for example `checksum/config: <sha256 of the ConfigMap data>`), computed by your tooling (Helm does this with `sha256sum` of the rendered template), so a change to the ConfigMap changes the template and triggers a rolling update. (b) Use versioned immutable ConfigMaps (`config-v8`) and change the reference in the Deployment. Also acceptable: `kubectl rollout restart` after each change, or a controller such as Reloader.

7. `list` (and `watch`) on Secrets returns the full objects including values, not just names, so it is as powerful as `get` on all of them. A user who can create pods can define a pod that mounts any Secret of the namespace (as a volume or env var) and read it from the container or its logs, so pod creation is an indirect read permission; this is why Secret protection needs RBAC, admission policy and namespace separation together.

8. ```yaml
   env:
     - name: POD_NAME
       valueFrom:
         fieldRef:
           fieldPath: metadata.name
     - name: MEMORY_LIMIT_MIB
       valueFrom:
         resourceFieldRef:
           containerName: orders-api
           resource: limits.memory
           divisor: 1Mi
   ```
   The container must define `resources.limits.memory`; otherwise the value is the node's allocatable memory.

9. It is the kubelet's atomic update mechanism for ConfigMap, Secret and projected volumes: new content is written to a new timestamped directory and the `..data` symlink is switched to it in one operation, and the visible file names are symlinks through `..data`. It guarantees that a reader sees either the old complete file set or the new complete file set, never a mix or a half-written file.

10. A Secret of type `kubernetes.io/tls` (keys `tls.crt` and `tls.key`), mounted as a **directory volume** (no `subPath`) with `defaultMode` `0400`, so that the files update in place after rotation. The application must re-read the certificate files without restarting (reload on a signal or file watch, or re-read for each new connection), and you should monitor expiry. Automation such as cert-manager (C15-L11) renews the Secret.
