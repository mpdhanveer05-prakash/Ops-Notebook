# C15-L10 Swap the CNI and follow a packet: reference solution and marking notes

`labs/LAB10_Swap_The_CNI_And_Follow_A_Packet/solution.sh` performs the whole lab and writes a reference `packet-path.md`. The scripts passed `bash -n` but were **not run** against Docker during authoring; verify on your machine.

## Reference sequence

```bash
./setup.sh                                   # 3 nodes NotReady, empty /etc/cni/net.d
helm install cilium cilium/cilium --version 1.20.4 -n kube-system \
  --set ipam.mode=kubernetes --set routingMode=tunnel --set tunnelProtocol=vxlan --set hubble.enabled=true
kubectl apply -f pods.yaml                   # server on worker2, client on worker
# capture on worker: eth0 udp port 8472, cilium_vxlan tcp port 8080; request from client
kubectl -n kube-system exec <cilium pod on worker> -c cilium-agent -- hubble observe --from-pod default/client --last 10
kubectl apply -f deny.yaml                   # request must time out
kubectl delete -f deny.yaml                  # request works again
```

## What a good packet-path.md contains (marking guide)

| Item | Expected evidence |
|---|---|
| Address ranges | Node network (the Docker network, for example a `172.x` /16), one pod /24 per node inside `10.244.0.0/16`, service CIDR `10.96.0.0/12` |
| Hops from the client | pod `eth0`; host veth end (`lxc...`, found through `iflink`); Cilium eBPF/route decision; `cilium_vxlan`; node `eth0` |
| On the wire | UDP port 8472 from node A IP to node B IP; inner SYN to the server pod IP on 8080 visible in the decoded capture |
| Destination | node B `eth0`; `cilium_vxlan` unwrap; local delivery; host veth end; server `eth0` with the **client's pod IP as source** |
| Policy | deny policy blocked the request (timeout), removal restored it, therefore Cilium enforces policy |
| Recommendation | Overlay for a network you do not control; MTU = underlay MTU - 50 (for 1500: 1450), arithmetic shown |

Mark down answers that put pod IPs on the wire between nodes in the overlay case, that skip the veth hop, or that claim policy works without a test.

## Why the check is shaped this way

`check.sh` runs live tests (a request, a deny policy applied and removed) instead of trusting files, because the lesson's point is that a CNI's behaviour must be proved, not assumed. The only file check is that the learner named the real addresses and the tunnel device.
