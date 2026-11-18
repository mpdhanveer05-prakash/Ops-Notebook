# C15-L33 Practical assignment: hints

<details>
<summary>Hint 1: VERSIONS.md</summary>

Collect with: `lsb_release -d`, `uname -r`, `containerd --version`, `runc --version | head -n1`, `kubeadm version -o short`, `kubelet --version`, `kubectl version --client`, and the CNI's version from its Pods' image tags (`kubectl -n kube-system get pods -o jsonpath='{..image}'`). Never write a version you have not printed.
</details>

<details>
<summary>Hint 2: rebuilding a worker</summary>

On the worker run `files/reset-node.sh`; on `cp1` run `kubectl delete node worker2` and `kubeadm token create --print-join-command`. Re-run `prep-node.sh` only if you also reset the OS. Join with your `JoinConfiguration` and watch `kubectl get nodes -w`.
</details>

<details>
<summary>Hint 3: a fourth smoke test</summary>

For example: create a NodePort Service for the `web` deployment and `curl http://<worker-ip>:<nodeport>` from `cp1`. To make it fail on purpose, block the port on a worker (`sudo ufw deny <port>/tcp` if ufw is active) or scale the Deployment to 0 and show the failure, then restore.
</details>

<details>
<summary>Hint 4: HA design page</summary>

Cover: three control planes with stacked etcd (justify with machine count) or external etcd (justify with isolation); HAProxy plus keepalived with a floating IP, or a cloud load balancer, health check `/readyz` over TCP 6443; `controlPlaneEndpoint: k8s-api.lab.example:6443`; `apiServer.certSANs` for the name, the VIP and each node IP; ports between nodes (6443, 2379-2380, 10250, 10257, 10259); and the change that matters most: your current endpoint is the single node's IP, so you must re-issue the API server certificate with the new SAN or build a new cluster.
</details>

<details>
<summary>Hint 5: quorum table</summary>

Quorum is `floor(n/2)+1`; tolerated failures are `n - quorum`. 3 members: quorum 2, tolerates 1. 5: quorum 3, tolerates 2. 7: quorum 4, tolerates 3. More members add write latency and operational cost; most clusters use 3, and 5 for the strictest availability needs.
</details>
