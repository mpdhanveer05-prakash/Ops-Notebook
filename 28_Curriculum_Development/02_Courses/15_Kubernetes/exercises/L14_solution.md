# C15-L14 Stateful Brewbase: reference solution and marking notes

`labs/LAB14_Stateful_Brewbase_PostgreSQL_RabbitMQ_And_Valkey/solution.sh` performs the lab and writes a reference `stateful-report.md`. The scripts passed `bash -n` but were **not run** against Docker during authoring.

## Reference sequence

```bash
kubectl apply --server-side -f https://github.com/cloudnative-pg/cloudnative-pg/releases/download/v1.30.1/cnpg-1.30.1.yaml
kubectl apply -f rabbitmq.yaml -f valkey.yaml -f cluster.yaml
# insert 10 orders on the primary; kubectl delete pod <primary> --grace-period=1; insert 10 on the new primary; count = 20
# valkey-cli set / delete pod valkey-0 / get
kubectl -n brewbase patch sts rabbitmq -p '{"spec":{"updateStrategy":{"rollingUpdate":{"partition":2}}}}'
kubectl -n brewbase set env sts/rabbitmq LAB_REVISION=2     # only rabbitmq-2 updates
```

## Marking guide

| Criterion | Evidence |
|---|---|
| Identity | pod names, PVC names (`data-rabbitmq-N`), DNS names through the headless Service |
| Failover | old and new primary names, time to recovery, 10 + 10 = 20 rows |
| Partitioned update | `controller-revision-hash` per pod; `currentRevision` differs from `updateRevision`; pod 2 only |
| Retention | `whenScaled: Delete`, `whenDeleted: Retain` explained |
| Recommendation | Operator vs managed with operations burden, failover, backups to object storage and tested restores, cost, RPO stated; upstream images, no Bitnami |

Mark down: calling replication a backup, claiming the StatefulSet replicates data, force-deleting pods as the first failover step, or recommending in-cluster without a restore-test plan.
