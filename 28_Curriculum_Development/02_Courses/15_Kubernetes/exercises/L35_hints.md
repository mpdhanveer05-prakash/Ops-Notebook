# C15-L35 assignment hints

Open one hint at a time, after a real attempt.

<details>
<summary>Hint 1: writing the backup script</summary>

The script needs three parts: (1) run `etcdctl snapshot save` with the correct certificate flags, (2) run `etcdutl snapshot status` on the saved file and check for a non-zero `totalKey` count, (3) print `PASS` if the status shows keys or `FAIL` if it does not. Store the certificates path in variables at the top of the script for readability. The certificates on a kubeadm cluster are at `/etc/kubernetes/pki/etcd/ca.crt`, `/etc/kubernetes/pki/etcd/peer.crt`, and `/etc/kubernetes/pki/etcd/peer.key`.
</details>

<details>
<summary>Hint 2: testing the restore procedure safely</summary>

Do not restore to the live data directory while etcd is running. The safe sequence: (1) copy the backup file off-node to a local path; (2) stop etcd by moving its static pod manifest out of `/etc/kubernetes/manifests/`; (3) rename (do not delete) the existing data directory; (4) run `etcdutl snapshot restore` to a new directory; (5) update the `--data-dir` flag in the etcd manifest to point at the restored directory; (6) move the etcd manifest back; (7) wait for the kubelet to recreate the etcd static pod; (8) verify with `kubectl get nodes`.
</details>

<details>
<summary>Hint 3: writing the runbook</summary>

The runbook must be usable when the cluster is down — do not store it only in the cluster. It belongs in the GitOps repository (committed as a Markdown file in `docs/runbooks/`). The runbook must include the exact certificate paths, the exact `--initial-cluster` value (copy it from the manifest, not from memory), the step to stop and restart etcd, and the GitOps reconciliation command to replay changes after the restore. Number every step; do not use prose paragraphs for procedural content.
</details>

<details>
<summary>Hint 4: corrupting the data directory safely for the lab</summary>

Rename the data directory rather than deleting it: `mv /var/lib/etcd /var/lib/etcd-corrupt`. This preserves a fallback. After the restore, verify the control plane with `kubectl get nodes` and `kubectl get pods -n brewbase`. If the restore fails, rename back to investigate without having lost the original data. When you are satisfied the restore works, you may delete the corrupt backup copy.
</details>
