# C15-L34 Practical assignment: hints

<details>
<summary>Hint 1: the runbook</summary>

Start from `files/RUNBOOK_template.md`. Make each step a row: node, command, expected result. Use `<target>` placeholders for versions that do not exist yet (for example `1.38.x`) and say how you will look up the real patch (`apt-cache madison kubeadm` after switching the repository).
</details>

<details>
<summary>Hint 2: the skew table</summary>

Rows: kube-apiserver, controller-manager, scheduler, kube-proxy, kubelet on each node, kubectl. Columns: now, after control-plane upgrade, after each worker. Apply the rules: kubelet and kube-proxy not newer than the API server and up to three minors older; controller manager and scheduler up to one minor older; kubectl within one minor.
</details>

<details>
<summary>Hint 3: the pre-check evidence</summary>

PDBs: `kubectl get pdb -A` and `kubectl get deploy -A` to list workloads that have none. Certificates: `sudo kubeadm certs check-expiration`. Snapshot: run `etcd-snapshot.sh` and keep the table from `etcdutl snapshot status`.
</details>

<details>
<summary>Hint 4: the certificate drill</summary>

After `sudo kubeadm certs renew apiserver`, restart the API server static Pod: `sudo mv /etc/kubernetes/manifests/kube-apiserver.yaml /tmp/`, wait until `sudo crictl ps | grep kube-apiserver` shows nothing, then move it back. Compare the `-enddate` before and after.
</details>

<details>
<summary>Hint 5: the alerts</summary>

Certificate expiry: `apiserver_client_certificate_expiration_seconds` (a histogram: use its bucket counts) or the blackbox/ssl exporter's days-remaining metric, alert when under 30 days. Kubelet skew: compare the `kubelet_version` label of `kube_node_info` with the API server version, alert when the minor differs by more than one (and always when it differs by three).
</details>
