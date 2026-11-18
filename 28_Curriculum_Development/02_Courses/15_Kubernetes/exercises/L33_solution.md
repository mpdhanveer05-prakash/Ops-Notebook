# C15-L33 Practical assignment: reference solution and marking notes

## Reference solution (outline)

- **Files:** `prep-node.sh`, `kubeadm-init.yaml` and `kubeadm-join.yaml` as in the lab, with real addresses and the printed patch version; `VERSIONS.md` listing the output of each version command per node.
- **Worker rebuild:** `reset-node.sh` on the worker, `kubectl delete node <worker>`, new token, `sudo kubeadm join --config kubeadm-join.yaml`; `kubectl get nodes` shows `Ready` within a few minutes.
- **Fourth smoke test (example):**

```bash
kubectl -n c15-smoke expose deployment web --name web-np --type NodePort --port 80 --target-port 8080
PORT=$(kubectl -n c15-smoke get svc web-np -o jsonpath='{.spec.ports[0].nodePort}')
curl -fsS --max-time 5 "http://<worker-ip>:$PORT" >/dev/null && echo "PASS NodePort reachable" || echo "FAIL NodePort not reachable"
```

  Controlled failure: scale `web` to 0 (the EndpointSlice empties and the connection is refused or reset) or block the port, show `FAIL`, then restore and show `PASS`.
- **HA design (key points):** stacked etcd on three control-plane nodes; HAProxy on two small VMs with keepalived managing a virtual IP, TCP mode, `option httpchk GET /readyz` with TLS check or plain TCP health check on 6443; `controlPlaneEndpoint: k8s-api.lab.example:6443`; `apiServer.certSANs: [k8s-api.lab.example, <VIP>, <each node IP>, 127.0.0.1]`; open 6443 from workers and clients, 2379-2380 between control-plane nodes, 10250 from control plane to all nodes; changes needed: the current cluster was initialised with the single node's IP as endpoint, so adding control-plane nodes behind a load balancer requires re-issuing the API server certificate with the new SANs and updating kubeconfigs, or (simpler in a lab) rebuilding with the endpoint set first. Also: `kubeadm init --upload-certs` for joining control-plane nodes.
- **Quorum:** 3 tolerates 1, 5 tolerates 2, 7 tolerates 3; choose 3 for Brewbase (small cluster, one-failure tolerance, cheaper and faster writes) and revisit if the availability target requires surviving two simultaneous failures.

## Marking notes

- **Core:** rebuild works from files; every version recorded from real output; a passing and a failing run of the new smoke test; HA design includes endpoint, SANs, health check and a correct quorum table.
- **Quality:** the candidate recognised that the load balancer needs redundancy; explained the cgroup/sandbox checks; noted that `ca.key` handling matters for HA.
- **Common errors:** quorum arithmetic mistakes (two members); forgetting that `controlPlaneEndpoint` was fixed at init; putting the Pod CIDR in the VM network range; guessing versions.
- **Stretch:** a working HAProxy configuration; a second control plane actually joined.
