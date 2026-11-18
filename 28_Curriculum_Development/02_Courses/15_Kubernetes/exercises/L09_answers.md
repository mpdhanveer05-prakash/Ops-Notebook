# C15-L09 Services, EndpointSlices and cluster DNS: knowledge check answers

1. **8443.** `port: 443` is the Service's virtual port (what clients connect to). `targetPort: 8443` is the port on the pod the traffic is forwarded to. The Service rewrites the destination port when NATing packets.

2. **No EndpointSlice is created automatically.** A selector-less Service has no pods to track. You must create an EndpointSlice object manually (and pair it with an Endpoints object for older clients) to route traffic anywhere. This pattern is used to route to external services by IP.

3. **Order of resolver attempts with `ndots:5`:** `postgres` has 0 dots (fewer than 5), so the resolver tries each search domain first:
   1. `postgres.brewbase.svc.cluster.local`
   2. `postgres.svc.cluster.local`
   3. `postgres.cluster.local`
   4. `postgres` (treated as an absolute name)
   The first attempt resolves because a Service named `postgres` exists in the `brewbase` namespace.

4. **ClusterIP Service vs headless Service:**
   - **ClusterIP Service:** CoreDNS returns a single A record pointing to the virtual ClusterIP. kube-proxy handles load distribution at the kernel level.
   - **Headless Service (`clusterIP: None`):** CoreDNS returns one A record per ready pod IP. There is no virtual IP; clients (or StatefulSet pods) connect directly to individual pod IPs.

5. **Traffic is dropped by that node.** The node has no ready local pod, so it cannot forward the connection anywhere. The cloud load balancer should health-check each node and stop routing there, but during transitions (pod terminating, pod not yet scheduled) packets arriving at that node are silently dropped. Set proper pod topology constraints and health check thresholds to minimise this window.

6. **Within seconds.** kube-proxy watches the EndpointSlice API for changes. When a pod is deleted, the endpoint controller marks its address as not-ready in the EndpointSlice almost immediately. kube-proxy sees this change and removes or disables the corresponding nftables DNAT rule. The kernel's conntrack module keeps existing connections alive until they close, but new connections are no longer routed to the deleted pod.

7. **A CNAME record pointing to `db.example.com`.** CoreDNS does not resolve the CNAME further; it returns it as-is. The pod's resolver then performs a fresh DNS lookup for `db.example.com` using external nameservers. The application sees the final A record from that lookup.

8. **What `sessionAffinity: ClientIP` guarantees:** Connections from the same source IP address are always forwarded to the same backend pod for the duration of `sessionAffinity.clientIP.timeoutSeconds` (default 10800 seconds). It does not guarantee stickiness across pod restarts or if the pod becomes not-ready; in those cases the affinity map is cleared and the client may be sent to a different pod on its next connection.
