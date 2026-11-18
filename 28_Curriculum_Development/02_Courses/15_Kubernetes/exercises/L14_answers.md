# C15-L14 StatefulSets, databases and operators: knowledge check answers

1. Stable ordinal pod names; stable network identity (per-pod DNS through a headless Service); stable per-pod storage (`volumeClaimTemplates`, claims reattached to the same ordinal); ordered, graceful creation, update and deletion (OrderedReady, reverse order on delete and update).

2. `valkey-2.valkey-headless.brewbase.svc.cluster.local`. When the pod is rescheduled the name stays the same and resolves to its new IP; the pod also reattaches to the same PVC `data-valkey-2`.

3. `data-rabbitmq-1` (template name, pod name). With default retention the PVC is **kept** after scaling to 2 (and a later scale-up reuses it, with its old data). With `whenScaled: Delete` the claim of the removed pod (`data-rabbitmq-2`) is deleted when the pod is removed (the PV then follows its own reclaim policy).

4. Only pods with ordinal >= 3: pod 4 first, then pod 3 (reverse order, waiting for Ready). Pods 0-2 stay on the old revision. To finish, lower the partition to 2, 1, then 0 (watching between steps); each step updates the pods at or above it.

5. `OrderedReady` creates and deletes one pod at a time in order and waits for Ready: for systems with a bootstrap order or leader (a primary database, ZooKeeper-style ensembles). `Parallel` starts and stops all pods at once: for peers that need identity and storage but not ordering (many caches, some sharded stores) and for faster scaling.

6. The control plane cannot tell whether the node is dead or only unreachable; starting `db-0` elsewhere while the old one might still write to the same volume risks two writers (split brain and corruption). StatefulSets favour "at most one". Before forcing (deleting the pod or node object, force-delete), establish that the node is really powered off or fenced and that the volume cannot be attached or written from the old node.

7. `-rw`: always the primary (writes and consistent reads); `-ro`: replicas only (read scaling, may lag); `-r`: any instance. The application uses `-rw` for writes.

8. Asynchronous replication acknowledges a commit once the primary has it, before replicas do. If the primary fails before sending recent WAL, the promoted replica lacks those transactions. The business-accepted numbers are RPO (how much data may be lost, in time or transactions) and RTO (how long recovery may take).

9. A replica applies every change from the primary, including mistakes: a wrong `DROP TABLE` or `DELETE` replicates within moments, so both copies are damaged. A backup is an independent, point-in-time copy (with archived WAL for PITR) you can restore from.

10. Favouring managed: small team without database-operations skills; need for built-in backups and point-in-time recovery with little effort; regulated or high-value data where provider-tested failover is attractive; no spare on-call capacity. Favouring in-cluster: cost at scale; portability across clouds or on-premises; need for specific extensions or tuning and local disks; air-gapped or sovereign environments; a team that already operates Kubernetes and tests restores. (Any three each, with reasons.)

11. The Bitnami catalogue changed in 2025 (DEP-27): versioned images moved to an unpatched legacy repository and the free tier is limited, so pinned old charts and images stop receiving security fixes. Use the upstream project's images, an operator such as CloudNativePG or the RabbitMQ Cluster Operator, or upstream-maintained charts, and check maintainers, release cadence and image sources.
