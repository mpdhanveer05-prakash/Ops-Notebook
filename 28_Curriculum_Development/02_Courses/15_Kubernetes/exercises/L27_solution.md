# C15-L27 A systematic method for failing workloads: reference solution and marking notes

Not run against a cluster during authoring (no Docker or kubectl on the authoring machine). `labs/LAB27_*/solution.sh` applies these fixes and writes reference notes.

## Lab marking table

| ID | Status seen | Evidence | Cause | Fix |
|---|---|---|---|---|
| S1 | CrashLoopBackOff | `logs --previous`: "fatal: DB_HOST is not set"; exit code 1 | Missing environment variable | `set env DB_HOST=...` |
| S2 | ErrImagePull / ImagePullBackOff | Event: manifest for `busybox:1.36.99-missing` not found | Nonexistent tag | `set image ... busybox:1.36` |
| S3 | CreateContainerConfigError | Event: couldn't find key `API_KEY` in Secret `lab27/s3-secret` | Wrong key reference (Secret has `API_TOKEN`) | Patch `secretKeyRef.key` |
| S4 | CrashLoopBackOff, Last State OOMKilled | Exit code 137, limit 16Mi | Memory limit below need | Raise limit to 128Mi |
| S5 | Pending | `FailedScheduling`: node(s) didn't match Pod's node selector (`disktype=ssd`) | Impossible `nodeSelector` | Remove it (or label a node deliberately) |
| S6 | Terminating | `deletionTimestamp` set; finalizer `lab.brewbase.dev/hold` | Finalizer without a controller | Patch `finalizers` to null after confirming it is safe |
| S7 | ContainerCreating | Event `FailedMount`: configmap `s7-config` not found | Missing ConfigMap | Create it |
| S8 | Running 1/1 but no traffic | EndpointSlice empty; Service selector `app=s8-web`, Pod label `app=s8` | Selector mismatch | Fix the Service selector |

## Marking notes

- Score each note on: symptom stated, evidence quoted (command and message), single verified cause, exact fix, a prevention that is not "be careful".
- Deduct for destructive shortcuts: deleting the namespace or the Deployments, `--force` on a Pod that was not stuck for a known reason, raising limits without measuring.
- Common errors: raising the OOM limit enormously with no measurement; adding a toleration for S5; deleting S8's Pods instead of reading the EndpointSlice; skipping `--previous` for S1.

## Assignment reference

The five-command checklist: Pending: `describe pod` (events), `get nodes --show-labels`, `describe node`, `get pvc,pv`, `describe quota`. ContainerCreating: `describe pod`, `get events`, `get pvc`, `get cm,secret`, `get pods -n kube-system` (CNI). ImagePullBackOff: `describe pod`, `get pod -o jsonpath` for the image, test the pull from a node or `kubectl run`, `get secret` for pull credentials, check registry rate limits. CrashLoopBackOff: `logs --previous`, `describe pod`, `get pod -o jsonpath` for exit code, `kubectl debug --copy-to`, `rollout history`. Terminating: `get pod -o yaml` (finalizers, deletionTimestamp), `get node`, `describe pod`, owner check, then a justified patch or force delete.
