# C15-L12 Troubleshooting Service and Gateway traffic: knowledge check answers

1. (1) Is the route attached? `kubectl -n <ns> describe httproute <name>` and read `Accepted` and its reason (`NoMatchingParent`, `NotAllowedByListeners`, `NoMatchingListenerHostname`). (2) If it is attached, does any rule match the request? Compare the `Host`, path (prefix boundaries) and headers with the `matches`.

2. (a) Selector typo or wrong namespace: `kubectl get svc -o wide` shows the selector, and `kubectl get pods -l <selector>` returns nothing while `--show-labels` shows a different label. (b) Pods exist but are not Ready: `get pods -l <selector>` returns pods with `READY 0/1`, and `describe pod` shows a failing readiness probe or crash. Distinguish by whether `get pods -l <selector>` returns pods at all.

3. Compare the Service's `targetPort` with the port the process listens on: `kubectl get svc <svc> -o jsonpath='{.spec.ports}'`, the pod's `containerPort`, and what the process binds (`ss -tln` inside, an ephemeral debug container, or `kubectl port-forward pod/<p> 9000:<port>` then `curl localhost:9000`). Fix `targetPort` (or the process), not `containerPort`.

4. The named `targetPort: http` cannot be resolved against the pods' port names, so the Service has no usable port: the EndpointSlice has an empty ports list and traffic fails. Fix by making the names match (`name: http` on the container port).

5. With `ndots:5`, `api.example.com` has two dots (fewer than five), so the resolver first tries it with each search suffix (for example `api.example.com.<ns>.svc.cluster.local`, then `...svc.cluster.local`, then `...cluster.local`), each producing NXDOMAIN, for both A and AAAA records, before the final absolute lookup. Fixes: use a trailing dot (`api.example.com.`); set a lower `ndots` in the pod's `dnsConfig.options`; add a node-local DNS cache so repeated failures are cheap.

6. The CoreDNS Corefile (the `coredns` ConfigMap in `kube-system`), especially the `kubernetes` plugin line and its domain: external names go through `forward` and still work, cluster names do not. Then the CoreDNS logs.

7. Good: the symptom changed, so the previous fault was removed and traffic now gets further (404 = not attached; 500 = bad backend ref). An unchanged symptom would mean the change was not the cause.

8. `Accepted: False` with reason `NoMatchingListenerHostname` (when the route's `hostnames` do not intersect the listener's hostname) on the route's parent status.

9. Symptom, Timeline, Causes, Fix, Prevention. Under Causes: each failing hop with the command run and the relevant line of output (the condition and reason, the empty EndpointSlice, the selector versus the labels, the mismatched port), not adjectives.

10. Restarting does not change a selector, a `targetPort` or a route, so the 503 returns; it also destroys evidence (events, logs) and can briefly make things worse. Read the endpoints first.
