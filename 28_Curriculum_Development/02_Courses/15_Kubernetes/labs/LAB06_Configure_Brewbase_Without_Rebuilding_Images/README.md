# C15-LAB06: Configure Brewbase without rebuilding images

> Tier: `local-k8s` · Cost: free · Time: about 60 minutes · Lesson: [C15-L06](../../lessons/L06_Configuration_And_Secrets.md)
> **Status:** draft; scripts not run end to end (authored without Docker).

## Objective

Take Brewbase API stand-ins whose Deployments contain credentials and settings, and move the settings into a **ConfigMap** and the credentials into a **Secret**. Add the pod name with the **Downward API**, change a setting, and show which changes reach running pods without a restart and which need one.

## Environment and cost

Ubuntu 24.04, Docker, 4 GB free RAM, internet. Free. The credentials in this lab are fake test values (`lab-only-not-a-real-secret`); never reuse the pattern with real secrets in files.

## Prerequisites

C15-L05 (Deployments, `rollout restart`) and C15-L06. The stand-ins are `busybox:1.37.0` shell scripts that serve three files on port 3000: `/env.txt` (pod name, user and mode taken from the environment), `/settings.json` (a mounted file) and `/healthz`.

## Tools and versions

kind v0.33.0, Kubernetes v1.37.0, kubectl v1.37.0, `busybox:1.37.0`.

## What you will build

```text
ConfigMap brewbase-config   APP_MODE=live (env)    settings.json (mounted file)
Secret    brewbase-db       username, password     (env via secretKeyRef)
Deployments orders-api (2), inventory-api (1)
   env:     APP_MODE <- ConfigMap key, DB_USER/DB_PASSWORD <- Secret keys, POD_NAME <- Downward API
   volume:  projected /config = ConfigMap settings.json + Downward API labels
```

## Steps

`bash setup.sh` deploys the **before** state (`files/brewbase-before.yaml`), copied to `~/c15-lab06/brewbase.yaml`.

1. **Find the problem.** `kubectl -n lab06 get deploy orders-api -o yaml | grep -B1 -A1 PASSWORD`: the password is a literal in the Deployment, readable by anyone who can read the Deployment and stored in Git if the manifest is.
2. **Create the Secret** without writing the value into a manifest you commit:

   ```bash
   kubectl -n lab06 create secret generic brewbase-db --from-literal=username=brewbase --from-literal=password='lab-only-not-a-real-secret'
   kubectl -n lab06 get secret brewbase-db -o jsonpath='{.data.password}' | base64 -d; echo
   ```

   Note that `-o yaml` shows base64, which anyone can decode: encoding is not encryption.
3. **Edit `brewbase.yaml`** for both Deployments: replace the literal `DB_USER` and `DB_PASSWORD` with `valueFrom.secretKeyRef`, and `APP_MODE` with `valueFrom.configMapKeyRef` (key `APP_MODE` of `brewbase-config`). Keep `POD_NAME` from the Downward API (`fieldRef: metadata.name`). Compare with `files/brewbase-config.yaml` after your attempt. Apply and wait for the rollout.
4. **See the Downward API.** `kubectl -n lab06 exec deploy/orders-api -- wget -qO- localhost:3000/env.txt` prints `pod=<its own name> db_user=brewbase mode=demo`. The projected volume also provides `/config/labels`.
5. **Change both settings** in the ConfigMap:

   ```bash
   kubectl -n lab06 patch configmap brewbase-config --type merge \
     -p '{"data":{"APP_MODE":"live","settings.json":"{\"max_items\": 20, \"banner\": \"autumn\"}\n"}}'
   ```

6. **Watch propagation.** Repeat step 4 and `wget -qO- localhost:3000/settings.json` every 10 seconds in a loop. Typically within about a minute the **file** shows `autumn` without any restart, while `env.txt` still says `mode=demo`: environment variables are fixed when the container starts.
7. **Restart to pick up the env change:** `kubectl -n lab06 rollout restart deploy/orders-api deploy/inventory-api`, wait, and read `env.txt` again (`mode=live`).
8. **Write `~/c15-lab06/notes.md`:** which of the two changes reached running pods without a restart, and how you could make a config change roll the Deployment automatically (checksum annotation, versioned immutable ConfigMap).

## Validation

```bash
bash check.sh
```

Checks: ConfigMap and Opaque Secret exist; no literal credentials (names matching PASS/USER/SECRET/TOKEN, or the password string) in any Deployment; both Deployments read the Secret; the ConfigMap holds `APP_MODE=live` and the `autumn` banner; every pod reports its own name, `mode=live`, and serves the current `settings.json`; `notes.md` exists.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pods `CreateContainerConfigError` | a referenced ConfigMap or Secret or key does not exist | `kubectl describe pod`; create it or fix the name/key |
| File still stale after 3 minutes | `subPath` mount, or the kubelet is slow | use a directory mount (this lab does); wait; check `kubectl exec ... ls -l /config` |
| `env.txt` shows an old mode | the env var is read at start | `rollout restart` |
| `base64: invalid input` | you copied a trailing newline | use `-n` with echo, or `--from-literal` |
| Password has a trailing newline | created with `echo` instead of `echo -n` | recreate with `--from-literal` |
| `check.sh` says "literal credentials still in" | an env entry still has `value:` | replace with `valueFrom` |

## Cleanup

```bash
bash cleanup.sh            # deletes the cluster and ~/c15-lab06
bash cleanup.sh --cleaned
```

## Stretch goals

- Mark the ConfigMap `immutable: true`, create `brewbase-config-v2`, point the Deployments at it, and observe the rollout it causes.
- Add a checksum annotation to the pod template that changes when the ConfigMap content changes (compute it with `sha256sum`).
- Use `kubectl auth can-i get secrets --as=system:serviceaccount:lab06:default -n lab06` and discuss who could read your Secret.

## Honest status

Authored without Docker. Verified offline: both manifests parse and validate against the Kubernetes 1.37 schemas; scripts pass `bash -n`; the `check.sh` credential scan was exercised against sample JSON with Python. Not run on a cluster: projected-volume propagation timing, symlink handling by busybox `httpd`, and all outputs described.
