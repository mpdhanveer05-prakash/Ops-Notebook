# C15-L34 Practical assignment: reference solution and marking notes

## Reference solution (key content)

**Skew table (single control plane, 1.37 to 1.38):**

| Component | Now | After control plane | After worker1 | After worker2 | Rule |
|---|---|---|---|---|---|
| kube-apiserver | 1.37 | 1.38 | 1.38 | 1.38 | upgraded first |
| controller-manager, scheduler | 1.37 | 1.38 | 1.38 | 1.38 | may be one minor older, never newer |
| kubelet cp1 | 1.37 | 1.38 | 1.38 | 1.38 | not newer than API; up to 3 older |
| kubelet worker1/2 | 1.37 | 1.37 | 1.38 / 1.37 | 1.38 | allowed throughout |
| kube-proxy | 1.37 | 1.38 | 1.38 | 1.38 | up to 3 older than API |
| kubectl | 1.37 | 1.38 | 1.38 | 1.38 | within one minor |

**Runbook:** the six sections of the template with commands from lesson 4.3 and 4.4 (`kubeadm upgrade plan`, `apply v1.38.<patch>`, per-worker drain, package switch, `upgrade node`, restart, uncordon), pre-checks with expected outputs, a verification block (versions, pods, load loop `failed=0`, `certs check-expiration`), and rollback limits: "A worker can be left at the old version between steps; after `kubeadm upgrade apply` completes the control-plane minor cannot be undone; the snapshot `/var/backups/etcd-pre-upgrade.db` (copied off-node) restores the old data only with old binaries; decision point: if the API server is not healthy 10 minutes after `apply`, stop and restore manifests from `/etc/kubernetes/tmp/kubeadm-backup-manifests-*`."

**Certificate drill:** before: `notAfter` some date; `sudo kubeadm certs renew apiserver`; restart the static Pod; after: `notAfter` about a year ahead of the renewal date; `kubectl get nodes` works.

**Alerts:** (1) `min(apiserver_client_certificate_expiration_seconds_bucket ...)`-style expression or the exporter metric `< 30*24*3600` for 10 minutes; (2) `count by (kubelet_version) (kube_node_info)` compared with the API server version, alert when a node's minor is more than one behind (page at three).

## Marking notes

- **Core:** correct skew table; runbook complete with copy-pasteable commands, states no downgrades and names the snapshot as the safety net; evidence for three pre-checks and the drill; alert specification names real metrics.
- **Quality:** honest placeholders for unknown future patches; rollback limits are concrete with a decision point; capacity and PDB assumptions stated.
- **Common errors:** putting kubelet upgrades before the API server; claiming `certs renew` needs no restart; omitting `--ignore-daemonsets` in the drain; no snapshot; a runbook that says "upgrade the cluster" without commands.
- **Stretch:** a rehearsal log from an actual run; Ansible playbook.
