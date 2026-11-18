# C15-L13 Persistent storage on kind: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: the claim stays Pending</summary>

`kubectl describe pvc <name>`: if it says it is waiting for a first consumer, create the pod. If it names a missing StorageClass, correct `storageClassName`.
</details>

<details>
<summary>Hint 2: PostgreSQL will not start</summary>

Read `kubectl logs <pod>`. `directory exists but is not empty` means set `PGDATA` to a subdirectory (`/var/lib/postgresql/data/pgdata`). `permission denied` means add `fsGroup: 999` to the pod security context.
</details>

<details>
<summary>Hint 3: re-binding the retained PV</summary>

After the claim is deleted the PV is `Released` and still points at the deleted claim. Remove that pointer: `kubectl patch pv <name> --type=json -p='[{"op":"remove","path":"/spec/claimRef"}]'`. Then create a PVC with the same class and `volumeName: <name>`.
</details>

<details>
<summary>Hint 4: snapshots do nothing</summary>

You need the three CRDs and the snapshot controller (external-snapshotter) as well as the driver. `kubectl get crd | grep snapshot` and `kubectl -n kube-system get pods | grep snapshot`.
</details>

<details>
<summary>Hint 5: comparing the data</summary>

Mount both claims read-only in one pod and run `sha256sum` on `orders.txt` in each. Equal sums prove the restore.
</details>

<details>
<summary>Hint 6: the recommendation</summary>

Tie the class to the data's value: data you cannot regenerate wants Retain (or Delete plus tested backups), `WaitForFirstConsumer`, expansion enabled, and backups off the cluster.
</details>
