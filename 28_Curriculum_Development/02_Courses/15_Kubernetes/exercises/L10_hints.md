# C15-L10 Swap the CNI and follow a packet: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the nodes are NotReady and I do not know why</summary>

`kubectl describe node <name>` and read the `Ready` condition message: it names the CNI. Then look at `/etc/cni/net.d` on the node with `docker exec <node> ls /etc/cni/net.d`. Empty means no CNI has configured the node.
</details>

<details>
<summary>Hint 2: Cilium is installed but nodes are still NotReady</summary>

Wait for the DaemonSet (`kubectl -n kube-system rollout status ds/cilium`). If pods are not Running, `describe` one and read the events: image pulls are the usual cause. Then `kubectl -n kube-system logs ds/cilium -c cilium-agent --tail=50`.
</details>

<details>
<summary>Hint 3: forcing the pods onto different nodes</summary>

Use `nodeSelector` with `kubernetes.io/hostname: <node name>` (the node names are the kind container names, such as `c15-lab10-worker`). Check with `kubectl get pods -o wide`.
</details>

<details>
<summary>Hint 4: the capture shows nothing</summary>

Start tcpdump first, wait a few seconds, then send the request, and capture on the node that hosts the **client** (the packet leaves from there). Port 8472 on `eth0` is the wrapped traffic; use `cilium_vxlan` with `tcp port 8080` for the unwrapped packets. If `tcpdump` is not found, install it inside the node container.
</details>

<details>
<summary>Hint 5: naming every hop</summary>

Write the path as a numbered list from the client's `eth0` to the server's `eth0`, and give each hop an interface name or an address from your own output. For the veth, read `/sys/class/net/eth0/iflink` in the pod and match the index on the node with `ip -o link`.
</details>

<details>
<summary>Hint 6: the recommendation paragraph</summary>

State who controls the network, then pick overlay or native routing, then give the MTU as `underlay MTU - 50` for VXLAN with the arithmetic shown.
</details>
