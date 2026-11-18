# C15-L10 The pod network - CNI plugins under the hood: knowledge check answers

1. **(c).** Pods get cluster-internal addresses, not public ones; reaching the internet is a matter of NAT at the node edge. (a), (b) and (d) are the three promises of the model.

2. The **CNI configuration** is missing: no network plugin has written a file to `/etc/cni/net.d`, so the container runtime reports the network as not ready and the kubelet keeps the node `NotReady`. Install a CNI (for kubeadm, one whose pod range matches `--pod-network-cidr`); the nodes become `Ready` and CoreDNS can schedule. Restarting kubelets or nodes does not help.

3. 2^(24 - 20) = **16 nodes** get a `/24` range. The 17th node gets no range: its Node object has no `podCIDR`, the CNI cannot allocate pod addresses for it, and pods there stay without networking (the controller logs that the CIDR range is exhausted). The fix is a larger cluster CIDR chosen at build time.

4. VXLAN overhead is 20 (outer IP) + 8 (UDP) + 8 (VXLAN) + 14 (inner Ethernet) = 50 bytes. Pod MTU = 1500 - 50 = **1450**. With a 1400 underlay: 1400 - 50 = **1350**. Larger pod packets would not fit after wrapping.

5. Flannel by itself does not implement NetworkPolicy. The API server stores any valid policy object, but no component translates it into packet filtering, so nothing is enforced. Fixes: replace or supplement with a policy-capable CNI (Calico, Cilium, or Flannel plus a policy engine such as Calico's policy-only mode), or enforce isolation another way in the meantime (separate clusters or node pools). Always test with a deny policy.

6. It is an **overlay (VXLAN)** data plane. The underlay sees the node IPs and UDP port 8472 (and the packet sizes and timing). It does **not** see the pod IPs, the inner TCP port or the payload: they are inside the encapsulated packet (tcpdump decodes them only because it understands the VXLAN header).

7. Overlay: choose it when you do not control the network (laptops, mixed environments, clouds where pod routes cannot be advertised), because only node-to-node reachability is needed. Native routing: choose it when you control routing (BGP fabric, cloud route tables, one L2 segment), for lower overhead, no MTU loss and real pod IPs on the wire. Credit one reason each.

8. Inside the pod: `cat /sys/class/net/eth0/iflink` (or `ip link`, which shows `eth0@ifN`) gives the peer's interface index N. On the node: `ip -o link | grep '^N:'` (or `ip -o link | awk -F': ' '$1 == N'`) shows the host end (`lxc...` for Cilium).

9. A Service IP is not assigned to any interface; it exists only as a match in translation rules (kube-proxy or eBPF maps) that rewrite packets sent to a Service *port*. ICMP echo to the bare IP matches no rule and nothing replies, while TCP to `<ClusterIP>:<port>` is rewritten to a pod.

10. **Hubble** (`hubble observe`, for example with `--verdict DROPPED` or `--from-pod`). It reports the flow with source and destination pod names and security identities and the verdict with the drop reason or policy that matched. `tcpdump` shows packets and addresses but cannot say which policy dropped a flow, and on an overlay it shows pod identities only after the unwrap point.
