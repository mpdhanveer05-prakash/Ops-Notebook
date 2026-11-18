# C15-L28 Troubleshooting the platform - DNS, policy, access, admission and nodes: knowledge check answers

1. **Multiple services reporting `Temporary failure in name resolution`:** Check in this order: (1) `kubectl get pods -n kube-system -l k8s-app=kube-dns` — are CoreDNS pods Running and Ready? (2) `kubectl get endpointslices -n kube-system -l kubernetes.io/service-name=kube-dns` — does the kube-dns Service have ready endpoints? (3) `kubectl logs -n kube-system -l k8s-app=kube-dns` — look for errors about upstream resolvers or Corefile syntax. A single result confirming the cause: an empty EndpointSlice for `kube-dns` (all CoreDNS pods are not-ready) explains all DNS failures simultaneously.

2. **`failed calling webhook "x": ... service "y" not found`:** The webhook's Service was deleted, so the API server cannot reach the webhook server. Existing pods are unaffected because they are not being created or mutated. **Contain it:** (a) delete or disable the ValidatingWebhookConfiguration or MutatingWebhookConfiguration temporarily (`kubectl delete validatingwebhookconfiguration x`); (b) add the `failurePolicy: Ignore` annotation to allow operations to proceed while the Service is restored. **Prevent it:** (a) add a `namespaceSelector` to exclude system namespaces from the webhook scope; (b) add monitoring for webhook Service health; (c) test webhook deletion in pre-prod to validate `failurePolicy`.

3. **Pod can reach another pod's IP but not the Service IP:** Suspect kube-proxy or its programming of iptables/nftables. Confirm: (a) `kubectl get pods -n kube-system -l k8s-app=kube-proxy` — is kube-proxy running on that node? (b) `docker exec <node> nft list table ip kube-proxy` (or `iptables-save`) — is there a DNAT rule for the Service's ClusterIP? (c) `kubectl get endpointslices -l kubernetes.io/service-name=<svc>` — are there ready endpoints? If the EndpointSlice is empty, the problem is upstream (pod readiness or selector mismatch), not kube-proxy.

4. **Node is `NotReady` — four causes and first commands:**
   - Kubelet stopped: `systemctl status kubelet` on the node.
   - Disk pressure: `kubectl describe node <name>` for `DiskPressure` condition; `df -h` on the node.
   - Certificate expiry: `kubeadm certs check-expiration` on the control-plane node; `openssl x509 -in /var/lib/kubelet/pki/kubelet-client-current.pem -noout -dates` on the worker.
   - Container runtime failure: `systemctl status containerd`; `crictl ps` to see if containers are visible.

5. **Distinguishing error types from the message:**
   - **Pod Security Admission:** message contains `violates PodSecurity` and names a specific policy (e.g., `restricted`, `baseline`); usually comes from a namespace admission controller.
   - **RBAC denial:** HTTP 403 with message `forbidden: User "<user>" cannot <verb> <resource> in namespace "<ns>"`; always a 403 from the authorization layer.
   - **Webhook failure:** message contains `failed calling webhook` and names the webhook; can be a 500 (error calling the webhook server) or 400/403 (the webhook explicitly denied the request).

6. **Expired certificates — symptoms, diagnosis, repair:**
   - Symptoms: `kubectl` returns `x509: certificate has expired or is not yet valid`; API server pods crash-loop with TLS errors in logs; kubelet reports `certificate expired` in `journalctl -u kubelet`.
   - Confirm: `kubeadm certs check-expiration` on the control-plane node.
   - Repair: `kubeadm certs renew all` (renews all kubeadm-managed certificates); then restart the control-plane static pods by moving and restoring their manifests, or `crictl stop <id>`. Worker node certificates renew automatically if the kubelet has certificate rotation enabled.

7. **`ndots:5` and slow/failing lookups:** `ndots:5` means: if a DNS name has fewer than 5 dots, try each search domain before treating it as absolute. A query for `api.example.com` (2 dots) triggers three failed lookups (`api.example.com.brewbase.svc.cluster.local`, `api.example.com.svc.cluster.local`, `api.example.com.cluster.local`) before the final external lookup succeeds. This adds ~15–30 ms per query. Fix: append a trailing dot to make names absolute (`api.example.com.`), or set `dnsConfig.options ndots: 1` on latency-sensitive pods.

8. **Priority in a multi-fault incident (DNS + webhook + degraded node):** Fix DNS first. DNS is a shared foundation: without DNS, every pod-to-pod call fails, every service discovery breaks, and many diagnostic commands also fail. DNS restoration immediately restores the most workloads. The webhook blocks new deployments but does not affect running workloads; fix it second. The degraded node is a capacity problem; address it third (or in parallel with the webhook fix if resources allow). The incident commander should: assign one operator per fault, write a shared timeline, post a status update every 10 minutes, and ensure engineers do not duplicate work.

9. **Five headings of a blameless postmortem (webhook scenario):**
   1. **Summary** — what broke, for how long, and the user impact.
   2. **Timeline** — ordered list of events, detections, actions, and resolutions with times.
   3. **Root causes** — the underlying technical and process causes (not "human error").
   4. **What went well and what did not** — what detection and response worked, what failed.
   5. **Action items** — specific, owned, time-bound tasks to prevent recurrence.
   Example action item: "Add a PodMonitor for the webhook server pod and an alert on `kube_pod_container_status_ready=0` for the `webhook` label selector — owner: platform team, due: 2026-12-01."
