# C15-L05 Deployments and rolling updates: knowledge check answers

1. **b.** Only a change to `spec.template` (here the image) creates a new pod-template hash and therefore a rollout. Scaling changes `replicas` only; annotations on the Deployment's own metadata and `revisionHistoryLimit` do not change the template.

2. Surge = ceil(25% of 8) = ceil(2) = 2; unavailable = floor(2) = 2. Maximum pods = 8 + 2 = **10**; minimum available = 8 - 2 = **6**.

3. Surge = ceil(0.75) = 1; unavailable = floor(0.75) = 0. Maximum pods = **4**, minimum available = **3**. It is a surge-first rollout: a new pod is created and must become available before an old one is removed.

4. The Deployment hashes the pod template and adds `pod-template-hash=<hash>` to the ReplicaSet's selector and to the labels of the pods it creates (the ReplicaSet is named `<deployment>-<hash>`). Each ReplicaSet's selector therefore includes its own hash, so it selects only its own pods; ReplicaSets for different templates have different hashes and cannot match each other's pods. The new version is the ReplicaSet whose hash matches the current template.

5. The Deployment creates one new pod (surge) and keeps all old pods. The new pod starts but is never ready, so nothing is scaled down and nothing becomes available; traffic goes only to old pods. After 120 seconds the `Progressing` condition becomes `False` with reason `ProgressDeadlineExceeded`; the new pod keeps failing (and restarts) and the Deployment does not roll back automatically. The pipeline's `kubectl rollout status --timeout=...` should fail, then run `kubectl rollout undo` (or fix forward), and report the failure with the logs of the new pod.

6. **b.** A ready pod must stay ready for `minReadySeconds` before it is counted as available, which delays the rollout's next step and filters out pods that crash soon after starting.

7. `kubectl set image deploy/orders-api orders-api=orders-api:2.1.0`; `kubectl rollout status deploy/orders-api --timeout=120s`; `kubectl rollout history deploy/orders-api --revision=3`; `kubectl rollout undo deploy/orders-api --to-revision=2`.

8. Use `Recreate` (stop all v1 pods, then start v2), accepting a short outage that you announce. The long-term fix is to make database changes backward compatible (expand, migrate, contract) so that v1 and v2 can run side by side and the service can use `RollingUpdate`.

9. Four of five pods are ready/available; the fifth (updated) pod is not ready. It could be a rollout in progress, a failing readiness probe, a pod that cannot be scheduled, an image pull problem or a crash loop. `kubectl describe deploy <name>` shows the conditions and `kubectl get pods` / `kubectl describe pod` shows why that pod is not ready; `kubectl rollout status` shows progress.

10. Pause the Deployment (`kubectl rollout pause`), apply the three changes (or apply one manifest after pausing), then `kubectl rollout resume`; the Deployment rolls out once, creating a single new revision. Alternatively change all three in one manifest and apply once. Applied one by one without a pause, each change triggers its own rollout and gets its own revision number (three new ReplicaSets and three revisions, and three rollouts' worth of pod churn).
