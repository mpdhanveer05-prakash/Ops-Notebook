# C15-L15 The database will not come back: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: first look</summary>

`kubectl -n brewbase get pods,pvc`, `kubectl get pv`, `kubectl get storageclass`, then `kubectl -n brewbase describe pvc data-postgres-0`. Read the event text exactly.
</details>

<details>
<summary>Hint 2: the postgres claim</summary>

The claim has no class and no default exists. Before fixing that, look at `kubectl get pv`: a volume in `Released` state holds the old orders. Think about what happens if you only restore the default class.
</details>

<details>
<summary>Hint 3: reusing the old volume</summary>

Delete the empty Pending claim (and the StatefulSet), remove `spec.claimRef` from the Released PV, and create a PVC named `data-postgres-0` with `volumeName: <pv>` and the PV's class. Recreate the StatefulSet; it adopts the claim.
</details>

<details>
<summary>Hint 4: orders-api</summary>

`kubectl -n brewbase logs deploy/orders-api` says permission denied. The pod runs as a non-root uid; look at the Secret volume's `defaultMode` and the pod's `securityContext`.
</details>

<details>
<summary>Hint 5: reports</summary>

First the claim is Pending because the class name is wrong (it cannot be edited, so recreate it). Then the container fails writing 20 MiB: `describe` the pod and look at the `emptyDir` definition.
</details>

<details>
<summary>Hint 6: the drill</summary>

`pg_dump -Fc` from inside the pod to a host file; delete the namespace; apply your manifests; wait for postgres; `pg_restore --clean --if-exists` from the dump; count rows.
</details>
