# C15-L37 A production-style Kubernetes environment and readiness review: knowledge check answers

1. **PDB with `minAvailable: 3` on a 3-replica Deployment, node drained:** The drain is blocked indefinitely. Evicting one pod would leave 2 available, which violates the `minAvailable: 3` constraint. The `kubectl drain` command will hang until the constraint is relaxed. Fix: scale the Deployment to 4 replicas before draining (then `minAvailable: 3` allows 1 eviction), or temporarily reduce `minAvailable` to 2 during the maintenance window and restore it after.

2. **Fixing PSA `restricted` failure with `allowPrivilegeEscalation: true`:** Add `allowPrivilegeEscalation: false` to the container's `securityContext` in the pod spec. Under the `restricted` profile, this field must be `false`. Also add `runAsNonRoot: true`, `seccompProfile.type: RuntimeDefault`, and ensure no `capabilities.add` entries are present. The fix goes in the pod template of the Deployment, not in the namespace labels (the namespace labels control the enforcement mode; the pod spec controls what the pod actually does).

3. **HPA not scaling out at 95% CPU:** The likely cause is that the CPU request is set too low compared to the CPU limit. The HPA uses the ratio of actual CPU usage to the CPU request, not to the limit. If the limit is 500m but the request is 50m, a container throttled at 500m has an HPA metric of 1000% — well above 70%. But if the container is throttled at the limit, the kernel prevents it from using more CPU, so the actual usage reported to the metrics server is capped at the limit. When the request is very low, the HPA may scale out aggressively; when both are low, the container may be throttled before reaching the target. Fix: set resource requests to 50–80% of the expected steady-state CPU usage based on profiling.

4. **Gateway still serves old certificate after cert-manager renewal:** The Gateway controller has not reloaded the Secret. cert-manager writes the new certificate to the Secret automatically, but the Gateway controller (e.g., Envoy-based) must watch for Secret changes and reload the TLS configuration. Check whether the Gateway controller supports Secret watching (Envoy Gateway does via the `BackendTLSPolicy` controller; some older implementations require a pod restart). Also verify that the Secret name and namespace in the Gateway's `tls.certificateRefs` match exactly what cert-manager created.

5. **Right-sizing after 8% CPU efficiency:** Set `requests.cpu` to approximately 2–3× the observed P95 CPU usage (not the average), to cover traffic spikes. Never drop requests to the average in one step: the HPA uses requests as the target denominator, and very low requests cause unstable scaling behaviour. Apply changes over multiple deploy cycles: reduce by 30% per deploy, observe for 48 hours, reduce again if still over-provisioned. The P95 is safer than the mean because it covers most traffic patterns without over-provisioning for rare spikes.

6. **Argo CD cannot sync after default-deny NetworkPolicy:** Argo CD's application controller runs in the `argocd` namespace. The default-deny-all NetworkPolicy in `brewbase` blocks all ingress traffic to pods in that namespace, including from the `argocd` namespace. Add an ingress NetworkPolicy in the `brewbase` namespace that allows traffic from the `argocd` namespace on the specific ports each workload listens on:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-argocd-ingress
  namespace: brewbase
spec:
  podSelector: {}
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: argocd
```

7. **Readiness vs liveness probes — why both matter:** A readiness probe controls whether the pod appears in the Service's EndpointSlice (whether it receives traffic). A liveness probe controls whether the container is restarted when it deadlocks or hangs. A pod can pass its liveness probe (not restarted) while failing its readiness probe (removed from traffic) during a slow startup. Conversely, a deadlocked pod that still responds on the health port passes liveness but should not receive new connections — the readiness probe handles this. Missing readiness causes 502/503 errors during rolling deploys (new pods receive traffic before they are ready). Missing liveness allows deadlocked pods to accumulate silently.

8. **Classifying a readiness review finding:**
   - **Critical:** immediate production risk; could cause data loss, a full service outage, or a security breach if exploited now. Example: `etcd` has no backup configured.
   - **High:** likely to cause an incident within days or weeks under normal load. Example: no PDB on the orders-api Deployment.
   - **Medium:** operational debt that reduces reliability but is not immediately critical. Example: resource limits absent on worker containers.
   - **Low:** improvement with minimal near-term risk; typically a best-practice gap. Example: `app.kubernetes.io/version` label missing on pods.
