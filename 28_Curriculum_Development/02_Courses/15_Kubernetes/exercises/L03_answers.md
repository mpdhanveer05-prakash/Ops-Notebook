# C15-L03 Working with the API: knowledge check answers

1. **c.** Jobs and CronJobs are in the `batch` group, version `v1`. `v1` is the core group (Pod, Service, ConfigMap), `apps/v1` holds Deployment, StatefulSet and DaemonSet, and `networking.k8s.io/v1` holds NetworkPolicy and Ingress.

2. **b.** Server dry-run sends the request through the API server's full pipeline (authentication, authorisation, admission, validation) and returns the would-be result without persisting it. Client dry-run only builds and prints the object on your machine, so it cannot detect a missing namespace or a rejected admission policy.

3. `spec` is the desired state that you declare; `status` is the observed state that controllers write. `kubectl apply` considers only what you declare (spec, metadata); a `status` block in your file is ignored (and it is a sign the file was exported with `-o yaml` and should be cleaned).

4. (1) **Drop the field** from your file so that you stop declaring it: right when another controller or person should own it (for example an autoscaler). (2) **Change your file to the other value**: right when the other manager's value is the new truth and your file was stale. (3) **`--force-conflicts`**: take the field back with your value: right when your declaration is the intended truth (for example the file in Git is authoritative and the manual scaling was a temporary incident action). Credit explaining that the choice is "who should own this field".

5. (a) `kubectl get pods -l 'app=web,env!=test' -o name`. (b) `kubectl get pod web-1 -o jsonpath='{.spec.nodeName}'`. (c) `kubectl get deploy -o custom-columns=NAME:.metadata.name,IMAGE:.spec.template.spec.containers[*].image`. Equivalent forms are accepted.

6. The `generation` (spec version) is 7 but the controller has processed only generation 6, so `status` describes the previous spec. Wait until `observedGeneration` equals `generation` (or use `kubectl rollout status deploy/web`) before trusting `status.readyReplicas`, conditions or availability.

7. Safeguards: a visible context in the shell prompt; separate kubeconfig files or credentials for production with read-only default access; always passing `--context` and `-n` explicitly in runbooks; a confirmation or policy that blocks destructive commands against production from laptops. First command: `kubectl config current-context` (and ideally `kubectl delete -f k8s/ --dry-run=server` or `kubectl diff` to see what would be removed).

8. ```yaml
   env:
     - name: FEATURE
       value: "yes"
   ```
   The list item needs `- `, a space after each colon, and the value must be quoted because an unquoted `yes` may be read as a boolean and Kubernetes expects a string for environment variable values.

9. A Deployment's `spec.selector` is immutable after creation. If it contains a version label, a new version needs a different selector, which the API rejects; it also makes old and new ReplicaSets compete over pods. Use stable labels (name, instance) in the selector and put the version in other labels or in the pod template only.

10. The `extensions/v1beta1` API group version for Ingress was deprecated and then **removed in v1.22**; beta versions are supported only for a limited period (at least nine months or three releases after deprecation) and then removed, so a manifest that "always worked" breaks at an upgrade. Find such manifests before the upgrade by reading `Warning:` output, by running `kubectl apply --dry-run=server -R -f manifests/` against a cluster at the target version, and by scanning with a deprecation scanner such as Pluto or kubent; then migrate the manifests to `networking.k8s.io/v1`.
