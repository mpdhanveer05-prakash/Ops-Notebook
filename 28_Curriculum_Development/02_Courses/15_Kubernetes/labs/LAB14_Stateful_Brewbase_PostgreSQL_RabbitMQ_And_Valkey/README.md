# C15-LAB14: Stateful Brewbase - PostgreSQL, RabbitMQ and Valkey

## Objective

Run RabbitMQ and Valkey as StatefulSets and PostgreSQL through CloudNativePG with two instances; kill the primary and watch failover; do a partitioned update of RabbitMQ. Success: orders placed before and after failover are all present, and only pods above the partition were updated.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 5 GB free RAM. Time: 90-120 minutes. Single-node kind cluster `c15-lab14`.

## Prerequisites

C15-L14 and C15-L13.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, CloudNativePG v1.30.1 (release manifest, server-side apply), `rabbitmq:4`, `valkey/valkey:8-alpine` (upstream images; no Bitnami, DEP-27). The operator's default PostgreSQL image is used.

> Authoring note: written without Docker; **not run end to end**. Only `bash -n` and YAML parsing were run. Unverified: RabbitMQ classic peer-discovery settings and the Erlang cookie variable in the current image; failover timing.

## What you will build

```text
rabbitmq-0..2 (headless Service, PVC each)   valkey-0 (PVC)   brewbase-db-1 (primary) -> brewbase-db-2 (replica), Service brewbase-db-rw
```

## Steps

1. `chmod +x *.sh && ./setup.sh`.
2. Install CloudNativePG: `kubectl apply --server-side -f` the v1.30.1 release manifest; wait for `deployment/cnpg-controller-manager` in `cnpg-system`.
3. Apply `rabbitmq.yaml`, `valkey.yaml` and `cluster.yaml`. Watch pods appear in order. Check `kubectl -n brewbase get pods,pvc`.
4. Create an `orders` table on the primary (`kubectl -n brewbase get cluster brewbase-db -o jsonpath='{.status.currentPrimary}'`; `kubectl exec <pod> -c postgres -- psql -d brewbase`) and insert 10 rows. Save the primary name in `~/c15-lab14/first-primary.txt`.
5. Delete the primary pod with `--grace-period=1`; watch `currentPrimary` change; insert 10 more rows through the new primary; count 20.
6. In Valkey set a key, delete `valkey-0`, read the key.
7. Partition RabbitMQ: patch `partition: 2`, change the template (`kubectl set env sts/rabbitmq LAB_REVISION=2`), and show `controller-revision-hash` per pod. Leave it in that state.
8. Write `~/c15-lab14/stateful-report.md` (lesson assignment), run `./check.sh`. (`./solution.sh` does steps 2-7.)

## Validation

`./check.sh` checks: RabbitMQ 3 ready pods and PVCs `data-rabbitmq-0..2`, retention `Delete/Retain`; Valkey key persisted; CNPG 2 ready instances and a primary different from the first; 20 orders; revision hashes (pods 0 and 1 old, pod 2 new); the report.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| RabbitMQ pod 1 never starts | Pod 0 not Ready (OrderedReady) | `kubectl logs rabbitmq-0`; check cookie, node name and DNS |
| CNPG manifest apply fails: annotation too long | Client-side apply | Use `--server-side` |
| Cluster stays in `Setting up primary` | Image pull or PVC problem | `kubectl describe cluster,pod`; operator logs |
| `psql: FATAL role does not exist` | Connected as the wrong user | Use `kubectl exec <pod> -c postgres -- psql -d brewbase` (superuser via local socket) |
| Count is below 20 | Replica lagging or writes went to the old primary | Wait for Ready; write through the `-rw` Service or the new primary |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Add a `ScheduledBackup` and a Barman object store (needs an S3-compatible bucket; see C15-L15) and restore into a new cluster.
2. Set `partition: 0` and watch pods 1 then 0 update in reverse order.
3. Use `OnDelete` and update pods by deleting them.
