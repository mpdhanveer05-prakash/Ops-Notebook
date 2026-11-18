# C15-L14 Stateful Brewbase: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: RabbitMQ pods do not come up</summary>

Under `OrderedReady`, pod 1 waits for pod 0. Read `kubectl -n brewbase logs rabbitmq-0`. Common causes: a wrong node name (must be `rabbit@<pod>.rabbitmq-headless.brewbase.svc.cluster.local` with long names enabled), a missing cookie Secret, or the readiness probe failing too early (increase `initialDelaySeconds`).
</details>

<details>
<summary>Hint 2: finding the primary</summary>

`kubectl -n brewbase get cluster brewbase-db -o jsonpath='{.status.currentPrimary}'`. Run `psql` inside that pod with `-c postgres` (the container name) and `-d brewbase`.
</details>

<details>
<summary>Hint 3: simulating failure</summary>

Delete the primary pod with a short grace period: `kubectl -n brewbase delete pod <primary> --grace-period=1`. Watch with `kubectl -n brewbase get cluster brewbase-db -w`.
</details>

<details>
<summary>Hint 4: row counts below 20</summary>

Wait until the cluster is Ready again, and make sure the second batch was written to the **new** primary. Check the count on the primary pod itself.
</details>

<details>
<summary>Hint 5: the partitioned update changes nothing</summary>

A rollout only happens when the pod template changes (`kubectl set env` works). Check `status.currentRevision` against `status.updateRevision`, and that the partition is lower than the replica count but above the ordinals you want to hold.
</details>

<details>
<summary>Hint 6: the recommendation</summary>

Cover operations burden, failover, backups (object storage and tested restores), cost, and the RPO you would accept with asynchronous replication.
</details>
