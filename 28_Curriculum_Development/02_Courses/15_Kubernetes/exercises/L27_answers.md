# C15-L27 A systematic method for failing workloads: knowledge check answers

1. `kubectl logs POD --previous` (the output of the container instance that died: the stack trace, missing variable or connection error) and `kubectl describe pod POD` (Last State with reason and exit code, probe failures and Events at the bottom). Credit also `kubectl events --for pod/POD`.

2. (i) exit 127: command not found (typo or wrong path in `command`/`args`, wrong image); (ii) 137 with `OOMKilled`: the container exceeded its memory limit; (iii) `CreateContainerConfigError`: a referenced ConfigMap, Secret or key is missing (or a security setting conflicts); (iv) `ErrImagePull` with `toomanyrequests`: registry rate limit, fixed by authenticating, mirroring or using a pull-through cache.

3. The evidence is on the **ReplicaSet** (`kubectl describe rs`) or the Deployment's events, because no Pod objects exist. Two causes: a ResourceQuota is exhausted (`exceeded quota`), or admission rejects the Pods (Pod Security or a ValidatingAdmissionPolicy; `FailedCreate` with the message). Credit a missing ServiceAccount too.

4. `OOMKilled`: the **container** exceeded **its own** memory limit and the kernel killed it (Last State Reason OOMKilled, exit code 137). `Evicted`: the **kubelet** removed the whole Pod because the **node** was short of memory, disk or PIDs; Pods using more than they requested are chosen first. OOMKilled restarts the container in place; Evicted leaves a Failed Pod and the controller creates a replacement elsewhere.

5. The container has not been created yet, so there is no process to log. Look at `describe pod` Events (`FailedMount`, `FailedCreatePodSandBox` network errors, image pulling) and at the volumes: missing ConfigMap, Secret or PVC, an unattached volume, a CNI problem.

6. Any three: a finalizer whose controller is missing; an application ignoring SIGTERM with a long grace period; the node unreachable or down; a volume that will not unmount. Force deletion (`--force --grace-period=0`) is acceptable for a Deployment-managed Pod on a node you have confirmed is dead or gone, or for a disposable debug object, with the reason recorded. It is not acceptable for StatefulSet Pods or for a node that may still be running the container, because two instances could run at once and corrupt shared data.

7. `kubectl create secret docker-registry regcred -n NS --docker-server=... --docker-username=... --docker-password=...` then `kubectl patch serviceaccount default -n NS -p '{"imagePullSecrets":[{"name":"regcred"}]}'` (or `imagePullSecrets` in the Pod template). A Secret in another namespace is not visible: image pull Secrets must be in the **same namespace** as the Pod, so the pull still fails with an authorization error.

8. (a) `kubectl debug -it POD --image=docker.io/nicolaka/netshoot --target=CONTAINER` adds an ephemeral container sharing the process namespace so you can inspect processes and files via `/proc/PID/root`; (b) `kubectl debug POD -it --copy-to=POD-debug --container=CONTAINER -- sh` clones the Pod with the command replaced by a shell (needs an image with a shell, so also change `--image` if there is none); (c) `kubectl debug node/NODE` to inspect from the node. Credit two.

9. Example: "Timeline: release at 14:02, alert at 14:05, rollback at 14:11. Impact: orders failed for 6 minutes. Cause: the Deployment set `DB_HOSTNAME` instead of `DB_HOST`, so the app exited with code 1 at start (logs --previous: 'DB_HOST is not set'). Fix: `kubectl rollout undo`, then correct the variable name. Prevention: a CI smoke test that starts the container with the rendered manifest, and a restart-rate alert." Mark for evidence, a single clear cause, a concrete prevention and no blame.
