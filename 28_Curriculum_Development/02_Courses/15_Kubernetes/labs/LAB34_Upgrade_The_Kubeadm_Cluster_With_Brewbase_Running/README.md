# C15-LAB34: Upgrade the kubeadm cluster with Brewbase running

## Objective

Upgrade the LAB33 cluster by one minor version (1.36 to 1.37) node by node while a load loop proves Brewbase never fails, take an etcd snapshot first, check and renew certificates, and submit an upgrade runbook.

## Environment and cost

Free. The three-VM kubeadm cluster from LAB33 at Kubernetes 1.36.x (`cp1`, `worker1`, `worker2`), internet access to pkgs.k8s.io, and your host machine (for the load loop). Time: 2 to 3 hours. **Automation: partial** (see `lab.yaml`). Snapshot the VMs before you start if your hypervisor supports it; kubeadm downgrades are not possible.

## Prerequisites

Lesson C15-L34; the LAB33 cluster healthy (`./check.sh` from LAB33 passes).

## Tools and versions

kubeadm, kubelet, kubectl 1.36.5 to 1.37.1 (adjust to the latest patches on kubernetes.io/releases); kubent or pluto (download from the projects' release pages; record versions); `etcdctl` and `etcdutl` (inside the etcd Pod); curl.

## What you will build

```text
host: load-loop.sh -> any node:30080 -> Service web (3 replicas, PDB minAvailable 2)
cp1 -> worker1 -> worker2 upgraded in that order, one at a time
```

## Steps

1. **Deploy Brewbase:** `kubectl apply -f files/brewbase.yaml`; wait for 3 ready Pods; from your host `curl http://<any-node-ip>:30080/` returns the NGINX page.
2. **Scan for deprecated APIs.** `kubectl get --raw /metrics | grep apiserver_requested_deprecated_apis`; run kubent or pluto with target 1.37.0. Record the result.
3. **Check PDBs and certificates.** `kubectl get pdb -A`; `sudo kubeadm certs check-expiration`. Record both.
4. **Snapshot etcd** on `cp1`: `sudo ./files/etcd-snapshot.sh /var/backups/etcd-pre-upgrade.db`; copy the file to your host (`scp`).
5. **Start the load loop** on your host in its own terminal: `./files/load-loop.sh <cp1-ip> <worker1-ip> <worker2-ip>`. Leave it running until step 10.
6. **Upgrade `cp1`:** `./files/upgrade-control-plane.sh 1.37 1.37.1` (read the script first; it follows lesson section 4.3). Expected: `kubectl get nodes` shows `cp1 v1.37.1`, workers `v1.36.5`.
7. **Upgrade `worker1`:** copy `admin.conf` from `cp1` to the worker for the lab (`~/admin.conf`), run `./files/upgrade-worker.sh 1.37 1.37.1`, delete the copy afterwards. Watch the Pods move (`kubectl -n brewbase get pods -o wide -w`) and the loop counter.
8. **Upgrade `worker2`** the same way once `worker1` is Ready and uncordoned.
9. **Upgrade add-ons:** check CoreDNS and kube-proxy Pod versions; upgrade your CNI according to its documentation for the new minor.
10. **Certificates.** `sudo kubeadm certs check-expiration` (about a year left after `upgrade apply`). Then do the drill: `sudo kubeadm certs renew apiserver`, restart the kube-apiserver static Pod (move its manifest out and back after the Pod stops), compare `openssl x509 -enddate -noout -in /etc/kubernetes/pki/apiserver.crt`.
11. **Stop the load loop** (Ctrl+C). It writes `load.summary`: `failed` must be 0.
12. **Write your runbook** from `files/RUNBOOK_template.md` as `RUNBOOK.md`.

## Validation

On `cp1`: `./check.sh 1.37 /path/to/load.summary /path/to/RUNBOOK.md` (copy the summary file from your host). It checks every node's kubelet version, node readiness and no cordon, the API server minor, three ready Brewbase replicas, the load summary (more than 100 requests, 0 failed), a fresh API server certificate and the six runbook headings.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Drain hangs | PDB with too few replicas, or a bare Pod | `kubectl get pdb -A`; check Pods without owners |
| Load loop shows failures | A node went away and no other node answered, or Pods lacked readiness/preStop | Check the failure timestamps against drain times; confirm 3 replicas spread over 2 workers |
| `upgrade apply` says target not available | Repository not switched or `apt update` not run | Check `/etc/apt/sources.list.d/kubernetes.list` |
| Worker NotReady after restart | CNI or kubelet issue | `journalctl -u kubelet -e`; CNI Pod logs |
| `kubectl` fails after cert renewal | Old `admin.conf` copy | Copy the new `/etc/kubernetes/admin.conf` |

## Cleanup

Keep the cluster for LAB35. To remove the lab workload only: `kubectl delete namespace brewbase`. To restore the pre-upgrade state, use your VM snapshots.

## Stretch goals

1. Script the whole upgrade with Ansible (C14).
2. Add an alert on certificate expiry using `apiserver_client_certificate_expiration_seconds`.
3. Repeat with `serverTLSBootstrap: true` and an approval step for kubelet-serving CSRs.
