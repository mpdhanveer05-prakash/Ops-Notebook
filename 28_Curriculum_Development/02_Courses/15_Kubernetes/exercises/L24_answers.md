# C15-L24 Autoscaling pods: knowledge check answers

1. **(c) 5.** `ceil(3 * 80 / 50) = ceil(4.8) = 5`.

2. Any three: metrics-server missing or unhealthy (`kubectl top pods`; `kubectl -n kube-system logs deploy/metrics-server`); no `requests.cpu` on the container (`kubectl get deploy -o yaml`, fix by setting requests); Pods not Ready or too new (`kubectl get pods`, wait); wrong target reference or API problems (`kubectl describe hpa` conditions and `FailedGetResourceMetric` event); the metrics API not registered (`kubectl get apiservice v1beta1.metrics.k8s.io`).

3. The HPA keeps the recommendations of the last 300 seconds and, for scale down, uses the **highest**, so it reduces replicas only if the load has been low for the whole window. A brief dip therefore does not remove Pods that will be needed again a minute later, which is what causes flapping.

4. Ratio `63/70 = 0.9`, which is within the default 10 percent tolerance of 1.0, so the HPA makes no change and stays at 10 replicas (without the tolerance it would want `ceil(10 * 0.9) = 9`).

5. Argo CD (or Helm) re-applies `replicas: 2` on every sync, overwriting the HPA's decision and causing scale flapping or losing capacity during load. Omit `spec.replicas` (or configure the GitOps tool to ignore the field) so the HPA is the single owner.

6. `Off`: compute recommendations only. `Initial`: set requests when Pods are created, never touch running ones. `Recreate`: evict Pods to apply new requests. `InPlaceOrRecreate`: try to resize running Pods in place and fall back to eviction (needs a recent Kubernetes and VPA). Use `Off` first.

7. HPA utilisation is a percentage of the request; VPA changes the request. When load rises the HPA adds replicas, VPA raises requests, utilisation falls and the HPA scales down, so the two oscillate. Avoid it by running VPA in `Off` mode for advice only, or by driving the HPA from a different metric (custom or external, for example requests per second or queue depth) while VPA manages requests.

8. `ceil(47 / 10) = 5` replicas (below the maximum of 8). When the queue is empty the HPA reduces replicas, respecting the `behavior`, and after `cooldownPeriod` KEDA scales the Deployment to zero because `minReplicaCount: 0`.

9. metrics-server provides current CPU and memory only, in memory, through `metrics.k8s.io`, for autoscaling and `kubectl top`; it keeps no history. Prometheus stores time series for monitoring and alerting. The HPA reads only Kubernetes metrics APIs, so Prometheus data reaches it only through an adapter (Prometheus Adapter or KEDA) that serves the custom or external metrics API.
