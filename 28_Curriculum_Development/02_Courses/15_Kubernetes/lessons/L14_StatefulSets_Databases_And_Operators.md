---
id: C15-L14
course: C15
module: C15-M4
title: StatefulSets, databases and operators
level: advanced
type: hands-on
estimated_minutes: 150
prerequisites: [C15-L13]
environment: local-k8s
cost: "Free. A single-node kind cluster; the lab installs the CloudNativePG operator from its release manifest."
tools: ["kind v0.33.0", "kubectl", "CloudNativePG v1.30.1", "RabbitMQ 4 and Valkey 8 upstream images", "psql inside the database pod"]
diagrams: [C15-D12]
labs: [C15-LAB14]
deprecations: [DEP-27]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# StatefulSets, databases and operators

## 1. Lesson introduction

Brewbase has three stateful components: PostgreSQL for orders and stock, RabbitMQ for the `order-processing` queue and Valkey for caching. Run them as Deployments and you meet the problems of C15-L13 at once: pods get random names, replicas share nothing, and a rescheduled pod cannot find its own data. These systems also have *identity needs* that stateless pods do not: a replica must know it is replica 1, other members must find it by a stable name, and the pod that is replaced must come back with the same disk.

The **StatefulSet** gives pods stable names, stable DNS and a private volume each, and performs ordered operations. It does not make a database highly available: it gives you the substrate. A database also needs to know who is the primary, replicate data, fail over safely, back up and upgrade. Doing that by hand with scripts in a StatefulSet is possible and risky. An **operator** encodes that operational knowledge in a controller, and for PostgreSQL the most widely used one is **CloudNativePG**.

In this lesson you build the identity model from a StatefulSet, do a controlled partitioned rolling update, then compare it with an operator that handles failover for you. You end by deciding the question that every team faces: should this database run in the cluster at all?

**The problem this lesson solves:** running stateful services on Kubernetes with the right primitive, understanding what it does and does not give you, and choosing between hand-built, operator-managed and managed cloud databases.

## 2. Prerequisites

- [C15-L13](L13_Volumes_PersistentVolumes_And_StorageClasses.md): PVCs, StorageClasses, reclaim policy and `fsGroup`.
- Deployments, Services and probes (C15-L05 to C15-L09).
- C26 owns replication theory (C26-L03 and C26-L13); here you use it only as far as the lab needs.

**Self-check:**

1. Why is a PVC created for a Deployment shared by all its replicas? (A Deployment's pod template names one claim, so all pods mount the same claim.)
2. What does a headless Service (`clusterIP: None`) return for a DNS lookup? (The IPs of the individual ready pods, not one virtual IP.)
3. What is a replica in database terms? (A copy of the data kept in sync with a primary.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy a StatefulSet with a headless Service and `volumeClaimTemplates` and explain stable identity and ordered operations.
2. Perform partitioned rolling updates and configure PVC retention on scale-down and delete.
3. Run PostgreSQL with an operator (CloudNativePG) and compare it with a hand-built StatefulSet for failover and backups.
4. Justify when a database should run in-cluster versus as a managed cloud service.

## 4. Conceptual explanation

### 4.1 What a StatefulSet guarantees

A StatefulSet looks like a Deployment but changes four things:

1. **Stable, ordinal names.** Pods are named `<set>-0`, `<set>-1`, ... `<set>-N-1`. A replaced pod keeps its name.
2. **Stable network identity.** A **headless Service** (`clusterIP: None`) named in `spec.serviceName` gives each pod a DNS record: `<pod>.<service>.<namespace>.svc.cluster.local`. Other members connect to `rabbitmq-0.rabbitmq-headless.brewbase.svc.cluster.local` and that name follows the pod across restarts and node moves, even though its IP changes.
3. **Stable storage.** `volumeClaimTemplates` creates one PVC per pod, named `<template>-<pod>` (`data-rabbitmq-0`). When a pod is replaced the new pod with the same ordinal mounts the same claim. Scaling down does not delete the claims by default.
4. **Ordered and graceful operations.** With the default `podManagementPolicy: OrderedReady`, pods are created in order 0, 1, 2 (each must be Ready before the next starts) and deleted in reverse. `podManagementPolicy: Parallel` launches and terminates all at once, which suits systems that do not need ordering (and speeds start-up).

What it does **not** provide: replication, leader election, failover, backups, safe upgrades of the software, or any knowledge of the application. If `rabbitmq-0` dies, Kubernetes recreates it. Whether the data on `rabbitmq-1` agrees is the application's business.

Also note a deliberate safety behaviour: if a node becomes unreachable, a StatefulSet does **not** immediately create a replacement pod elsewhere, because it cannot be sure the old pod is dead, and two pods with the same identity writing to the same volume would corrupt data (a Deployment accepts "at least" semantics; a StatefulSet aims for "at most one"). So recovery from a lost node is slower and sometimes needs administrator action (C15-L15).

### 4.2 A StatefulSet in YAML

```yaml
apiVersion: v1
kind: Service
metadata: {name: rabbitmq-headless, namespace: brewbase}
spec:
  clusterIP: None
  selector: {app: rabbitmq}
  ports: [{name: amqp, port: 5672}]
  publishNotReadyAddresses: true
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: rabbitmq, namespace: brewbase}
spec:
  serviceName: rabbitmq-headless
  replicas: 3
  podManagementPolicy: OrderedReady
  updateStrategy:
    type: RollingUpdate
    rollingUpdate: {partition: 0}
  persistentVolumeClaimRetentionPolicy:
    whenScaled: Delete
    whenDeleted: Retain
  selector: {matchLabels: {app: rabbitmq}}
  template:
    metadata: {labels: {app: rabbitmq}}
    spec:
      containers:
        - name: rabbitmq
          image: rabbitmq:4-alpine
          volumeMounts: [{name: data, mountPath: /var/lib/rabbitmq}]
  volumeClaimTemplates:
    - metadata: {name: data}
      spec:
        accessModes: [ReadWriteOnce]
        resources: {requests: {storage: 500Mi}}
```

Points to read carefully:

- `serviceName` must name the headless Service and the Service must exist; the pods' DNS names depend on it.
- `publishNotReadyAddresses: true` on the headless Service lets members find each other before they pass readiness, which clustering software often needs during start-up.
- `volumeClaimTemplates` cannot be edited after creation (an *immutable field*; C15-L19 returns to this). To change storage size you expand the PVCs individually (C15-L13), and to change the template you must recreate the StatefulSet (with `--cascade=orphan` to keep the pods and claims).

### 4.3 Updates: RollingUpdate, partition and OnDelete

The `updateStrategy` controls how pod template changes roll out.

- **`RollingUpdate`** (default): pods are updated one at a time in **reverse** ordinal order (N-1 first, 0 last), each waiting to be Ready before the next. A rolling update stops if the new pod does not become Ready, which protects the rest.
- **`partition: N`**: only pods with ordinal **greater than or equal to N** receive the new revision; pods below keep the old one, even if deleted and recreated. With 3 replicas and `partition: 2`, only pod 2 updates. This is the canary for stateful systems: update the highest ordinal, watch it, then lower the partition (to 1, then 0) to continue. Set `partition` equal to the number of replicas to hold all pods back.
- **`OnDelete`**: nothing updates until you delete a pod yourself, which then comes back with the new revision. It gives full manual control, at the cost of automation.

You can see revisions: pods carry the label `controller-revision-hash`, and `kubectl get sts rabbitmq -o jsonpath='{.status.currentRevision} {.status.updateRevision}'` shows the current and target revisions; while a partitioned update is in progress they differ.

### 4.4 PVC retention

By default, deleting a StatefulSet or scaling it down leaves the PVCs behind (safe, but they cost money and can hold old data that surprises a later scale-up). `persistentVolumeClaimRetentionPolicy` (generally available since Kubernetes v1.32) makes the choice explicit: `whenDeleted` and `whenScaled` each take `Retain` (default) or `Delete`. A common combination for a cache is both `Delete`; for a database, `whenDeleted: Retain` (so deleting the StatefulSet object never destroys data) and `whenScaled: Retain` or `Delete` depending on whether replicas can be rebuilt from the primary. The reclaim policy of the PV (C15-L13) still applies when a claim is deleted.

### 4.5 Operators: operational knowledge as code

An **operator** is a controller plus Custom Resource Definitions (CRDs) that automate the lifecycle of one application. You declare *what you want* in a custom resource, and the operator makes it so and keeps it so. (C15-L32 shows how to write one.) For databases, that means the operator knows how to bootstrap a cluster, set up replication, detect a failed primary, promote the best replica, reconfigure the others, take backups, rotate certificates and roll minor upgrades safely: the work a database administrator's runbook describes.

**CloudNativePG** (CNPG) manages PostgreSQL through a `Cluster` resource:

```yaml
apiVersion: postgresql.cnpg.io/v1
kind: Cluster
metadata: {name: brewbase-db, namespace: brewbase}
spec:
  instances: 2
  storage: {size: 1Gi}
  bootstrap:
    initdb: {database: brewbase, owner: brewbase}
```

What the operator creates from that: two pods (`brewbase-db-1`, `brewbase-db-2`) with their own PVCs; the first one becomes **primary** and the other a streaming **replica**; Services `brewbase-db-rw` (always the primary), `brewbase-db-ro` (replicas only) and `brewbase-db-r` (any instance); and a Secret `brewbase-db-app` with generated credentials for the application owner, so you do not invent a password. Notice that CNPG does not use a StatefulSet: it manages Pods and PVCs directly, because it needs finer control than ordinals allow (replacing one instance with a new one that is rebuilt from the primary, promoting any instance).

**Failover.** If the primary pod is lost, the operator detects it, promotes the most up-to-date replica, repoints the `-rw` Service at it, and later rebuilds the former primary as a replica. Clients that connect through `brewbase-db-rw` reconnect and continue. By default replication is **asynchronous**: a transaction acknowledged by the old primary might not have reached the replica when it failed, so a failover can lose the last few transactions (a nonzero RPO). Synchronous replication options exist and trade latency and availability for durability. Whether this is acceptable is a business decision, which is the RPO/RTO vocabulary of C16/C22.

**Backups** are built in: CNPG can continuously archive write-ahead logs and take base backups to **object storage** (an S3-compatible bucket, Azure Blob, Google Cloud Storage) and restore to a point in time. That needs an object store, which is the open question in C15-L15 now that the MinIO community edition is archived (DEP-55). Because replicas protect against a failed node but not against bad data (a mistaken `DELETE` replicates instantly), replication is not backup.

### 4.6 RabbitMQ and Valkey

**RabbitMQ.** A hand-built cluster is a StatefulSet with a headless Service and a configuration that lists peers by their stable DNS names (the classic peer-discovery backend) or uses the Kubernetes API for discovery; all members share an Erlang cookie that must be a Secret. Queues can be replicated (quorum queues). The **RabbitMQ Cluster Operator** (maintained by the RabbitMQ team) automates this with a `RabbitmqCluster` resource, and C15-L17 installs it with Helm.

**Valkey** (the open-source Redis-compatible store Brewbase uses for caching) can run as a single StatefulSet replica with persistence enabled (`--appendonly yes`) when the data is a cache that can be rebuilt, and with replication and sentinel or cluster modes when availability matters. For a cache, persistence is a convenience, not a requirement.

### 4.7 What changed: avoid unmaintained catalogues

For years the easiest way to run Redis, PostgreSQL or RabbitMQ on Kubernetes was a Bitnami Helm chart with Bitnami images. In 2025 the Bitnami catalogue changed (DEP-27): versioned images moved to an unpatched `bitnamilegacy` repository, and the free tier was limited to a hardened "latest" line. Old tutorials that install `bitnami/postgresql` or `bitnami/redis` with pinned tags are pointing at images that no longer receive security fixes. Prefer **upstream images** (the project's own Docker Official Images, or the images an operator provides) and **operators or upstream charts** maintained by the project. When you must evaluate a chart, check who maintains it, when it last released and where its images come from (C15-L17 gives the checklist).

### 4.8 In the cluster, or a managed service?

Running a database in Kubernetes is feasible and increasingly common, but it is a decision, not a default.

| Factor | In-cluster (operator) | Managed cloud database |
|---|---|---|
| Operations burden | You own upgrades, tuning, storage, backups, restores, on-call | Provider handles patching, failover, many backups |
| Failover | Operator automates; you own testing it | Built in, tested at scale |
| Backups and PITR | You configure and test; needs object storage | Built in, usually a checkbox |
| Cost | Compute and storage you already run; cheaper at scale | Premium for convenience, higher at small scale |
| Portability | Same on any cluster; no lock-in | Provider-specific features |
| Performance control | Full (local disks, tuning, extensions) | Within provider limits |
| Team skill needed | Kubernetes and database operations | Mostly application-level |

A practical rule: use a managed database when a mistake in operations would be costly and the team lacks database-operations depth; run in-cluster when portability, cost at scale, special extensions or air-gapped environments matter and the team has the skills to test restores. Many teams run **cache and queue in-cluster** (rebuildable or replicated) and **the system-of-record database managed**. C26 treats the data-layer trade-offs in depth.

## 5. Architecture and working principles

```mermaid
%% C15-D12 StatefulSet identity and per-pod volumes
%% Used in: C15-L14. Alt text: A headless Service gives each StatefulSet pod its own DNS name; pods rabbitmq-0, rabbitmq-1 and rabbitmq-2 each own a PersistentVolumeClaim created from the volumeClaimTemplate; when a pod is replaced it keeps its name and reattaches to the same claim; a separate read-write Service for PostgreSQL managed by an operator points at whichever instance is primary.
flowchart TB
    hs["Headless Service rabbitmq-headless: clusterIP None, DNS returns one record per pod"]
    subgraph sts["StatefulSet rabbitmq, replicas 3, podManagementPolicy OrderedReady"]
        p0["Pod rabbitmq-0"]
        p1["Pod rabbitmq-1"]
        p2["Pod rabbitmq-2"]
    end
    subgraph pvcs["PVCs from volumeClaimTemplates"]
        c0[("data-rabbitmq-0")]
        c1[("data-rabbitmq-1")]
        c2[("data-rabbitmq-2")]
    end
    hs -.-> p0
    hs -.-> p1
    hs -.-> p2
    p0 --- c0
    p1 --- c1
    p2 --- c2
    dns["DNS: rabbitmq-0.rabbitmq-headless.brewbase.svc, rabbitmq-1..., rabbitmq-2..."] --> hs
    note1["Update with partition 2: only rabbitmq-2 gets the new revision; 0 and 1 keep the old one"]
    p2 -.-> note1
    subgraph op["Operator-managed PostgreSQL (CloudNativePG)"]
        rw["Service brewbase-db-rw"]
        db1["Pod brewbase-db-1: primary"]
        db2["Pod brewbase-db-2: replica"]
        rw --> db1
        db1 -->|"streaming replication"| db2
    end
    note2["Failover: operator promotes db-2 and moves the rw Service selector; db-1 returns as a replica"]
    db2 -.-> note2
```

*Figure C15-D12: stable names and per-pod volumes in a StatefulSet, and the operator-managed PostgreSQL alternative.*

1. A headless Service has no virtual IP; its DNS name returns one record per pod, and each pod also gets its own name through `serviceName`.
2. The StatefulSet controller creates `rabbitmq-0`, waits for it to be Ready, then `rabbitmq-1`, then `rabbitmq-2`.
3. For each ordinal it creates a PVC from the template (`data-rabbitmq-0` and so on) and mounts it into that pod only.
4. If a pod is deleted or its node fails, the replacement has the same name and mounts the same PVC; its IP is new but its DNS name resolves to it.
5. A template change rolls out from the highest ordinal down, limited by `partition`: with `partition: 2` only `rabbitmq-2` takes the new revision.
6. In the operator model, a different controller owns the pods: it labels one instance primary, keeps the `-rw` Service pointing at it, and on failure promotes a replica and moves the Service.

*Alt text: A headless Service with DNS names for three StatefulSet pods, each with its own PVC; a note on partitioned updates; and a separate operator-managed PostgreSQL with a read-write Service following the primary and a failover note.*

### 5.1 What happens at failover, step by step

For CloudNativePG with two instances (primary 1, replica 2):

1. The primary pod stops (deleted, crashed, node lost). Its container's instance manager no longer reports healthy.
2. The operator's reconcile loop notices that the cluster's current primary is unhealthy.
3. It selects the replica with the most advanced replay position (least data loss) and **promotes** it.
4. It updates the `-rw` Service selector to the new primary and records `status.currentPrimary`.
5. When the old primary pod returns, the operator reconfigures it as a replica of the new primary (rewinding or rebuilding as needed).
6. Clients holding connections to the old primary lose them and must reconnect (application retry logic, C26-L13); new connections through the `-rw` Service reach the new primary.

The data guarantee at step 3 depends on replication mode: with asynchronous replication, transactions committed on the old primary but not yet received by the replica are lost. In the lab, you write orders, delete the primary pod, write more orders and count them all, which works because the writes before the kill had time to replicate; the lesson is *why* that is not guaranteed under a sudden crash with heavy write load.

### 5.2 Stateful sets under node failure

If a node dies, its pods go to `Unknown`/`Terminating` and a StatefulSet pod is **not** rescheduled automatically until the node is confirmed gone (deleted, or pods force-deleted, or the node-shutdown handling reports it). Forcing deletion of the pod object while the old pod may still be running on a partitioned node risks two writers. Treat `kubectl delete pod --force` on stateful pods as a last resort after you are certain the node is down. C15-L15 returns to this and to `VolumeAttachment` objects.

## 6. Real-world engineering examples

**A queue that lost its name.** A RabbitMQ deployed as a Deployment gets new random pod names after every update, so the cluster membership list (by node name) never matches, and queues become unreachable after rolling updates. Moving to a StatefulSet with stable names fixed membership; the operator version later removed the hand-written peer list.

**The canary replica.** A team upgrades a three-replica Valkey from one minor version to the next. They set `partition: 2`, update pod 2, watch replication lag and error rates for an hour, set `partition: 1`, then `0`. When the first step shows a configuration incompatibility, they set `partition: 3` to hold everything and roll the image back before pods 0 and 1 are touched.

**Failover drill.** The Brewbase platform team deletes the PostgreSQL primary pod every Friday in staging while an order generator runs. They record failover time (seconds), lost orders (usually zero, occasionally a few in-flight ones), and client reconnect behaviour. The drill found that one service pinned a connection pool to a single IP and never reconnected, a bug that would have caused an outage in production.

**The surprising bill.** A team scales a StatefulSet from 5 replicas to 3 for the weekend. The two PVCs remain and keep billing, and on Monday the scale-up reuses them with weeks-old data. Setting `whenScaled: Delete` (for a replica set that rebuilds from the primary) removes both the cost and the stale-data risk.

## 7. Technical demonstration

Shapes only; the lab scripts run these steps.

### 7.1 Stable identity

```bash
kubectl -n brewbase get pods -l app=rabbitmq -o wide
kubectl -n brewbase get pvc
kubectl -n brewbase delete pod rabbitmq-1
kubectl -n brewbase get pods -l app=rabbitmq -w      # rabbitmq-1 returns with the same name
kubectl -n brewbase exec rabbitmq-0 -- getent hosts rabbitmq-1.rabbitmq-headless.brewbase.svc.cluster.local
```

```text
NAME         READY   STATUS    ...
rabbitmq-0   1/1     Running
rabbitmq-1   1/1     Running
rabbitmq-2   1/1     Running
```

The recreated `rabbitmq-1` has a new IP but the same name and the same claim `data-rabbitmq-1`; the `getent` line resolves to the new IP.

### 7.2 A partitioned update

```bash
kubectl -n brewbase patch sts rabbitmq -p '{"spec":{"updateStrategy":{"rollingUpdate":{"partition":2}}}}'
kubectl -n brewbase set env sts/rabbitmq LAB_REVISION=2          # any template change creates a new revision
kubectl -n brewbase rollout status sts/rabbitmq --timeout=120s   # waits only for pods at or above the partition
kubectl -n brewbase get pods -L controller-revision-hash
kubectl -n brewbase get sts rabbitmq -o jsonpath='{.status.currentRevision}{"  "}{.status.updateRevision}{"\n"}'
```

Only `rabbitmq-2` shows the new `controller-revision-hash`; `currentRevision` and `updateRevision` differ. Lower the partition to continue:

```bash
kubectl -n brewbase patch sts rabbitmq -p '{"spec":{"updateStrategy":{"rollingUpdate":{"partition":0}}}}'
```

### 7.3 CloudNativePG failover

```bash
kubectl apply --server-side -f https://github.com/cloudnative-pg/cloudnative-pg/releases/download/v1.30.1/cnpg-1.30.1.yaml
kubectl -n cnpg-system rollout status deployment/cnpg-controller-manager
kubectl apply -f cluster.yaml                       # the Cluster resource from section 4.5
kubectl -n brewbase get cluster brewbase-db
kubectl -n brewbase get cluster brewbase-db -o jsonpath='{.status.currentPrimary}{"\n"}'
```

`--server-side` is used because the CRDs are large; client-side apply can exceed the annotation size limit. Write data on the primary, then fail it:

```bash
P=$(kubectl -n brewbase get cluster brewbase-db -o jsonpath='{.status.currentPrimary}')
kubectl -n brewbase exec "$P" -c postgres -- psql -d brewbase -c "INSERT INTO orders(item) SELECT 'latte' FROM generate_series(1,10)"
kubectl -n brewbase delete pod "$P" --grace-period=1
kubectl -n brewbase get cluster brewbase-db -w
```

The `currentPrimary` changes to the other instance within seconds to a minute; the cluster shows `Cluster in healthy state` when the old primary has rejoined as a replica. Then count rows through the new primary pod: they must equal what you wrote.

### 7.4 Common errors

| Symptom | Cause | Fix |
|---|---|---|
| StatefulSet pods stuck `Pending` | PVC cannot bind (no class, WaitForFirstConsumer misread) | `kubectl describe pvc` (C15-L13) |
| Pod 1 never created | Pod 0 not Ready under `OrderedReady` | Fix pod 0, or use `Parallel` if ordering is unneeded |
| `forbidden: updates to statefulset spec for fields other than ... are forbidden` | Editing an immutable field (`volumeClaimTemplates`, `serviceName`) | Recreate with `--cascade=orphan` or use a new set |
| Partitioned update seems stuck | Partition equals or exceeds replica count | Lower the partition |
| CNPG `Cluster` shows `Setting up primary` for long | Image pull or PVC issue | `kubectl describe cluster`, pod events, operator logs in `cnpg-system` |
| `kubectl apply` of CNPG manifest fails with "metadata.annotations: Too long" | Client-side apply of large CRDs | Use `--server-side` |
| Application cannot connect after failover | Pinned to an instance IP, or pool without retry | Connect via the `-rw` Service; add reconnect logic |

## 8. Hands-on lab

**C15-LAB14: Stateful Brewbase - PostgreSQL, RabbitMQ and Valkey** (local-k8s, free, 90-120 minutes). Folder: `labs/LAB14_Stateful_Brewbase_PostgreSQL_RabbitMQ_And_Valkey/`.

You will run RabbitMQ (three replicas, classic peer discovery) and Valkey (one replica, append-only persistence) as StatefulSets, and PostgreSQL through CloudNativePG with two instances. You place 10 orders, kill the primary, watch the operator promote the replica, place 10 more orders and confirm all 20 are present, then perform a partitioned update of RabbitMQ and confirm that only pods above the partition were updated. All images are upstream (DEP-27). The scripts were written without Docker and have not been run end to end. **SIM-K8S** simulations will cover StatefulSet ordering on the website.

## 9. Common mistakes and troubleshooting

| Mistake | Effect | Remedy |
|---|---|---|
| Using a Deployment for a clustered database | Random names, shared claim | StatefulSet or an operator |
| Forgetting the headless Service or a wrong `serviceName` | No stable DNS | Create it first; match the name |
| Assuming a StatefulSet replicates data | Replicas diverge | Application-level replication or an operator |
| Deleting PVCs "to clean up" under a Delete class | Data lost | Reclaim policy Retain; backups |
| Force-deleting stateful pods on a lost node | Possible split brain | Confirm the node is down first |
| Editing `volumeClaimTemplates` in place | Rejected | `--cascade=orphan` recreate; expand PVCs individually |
| Treating replication as backup | A bad delete replicates | Backups to object storage and test restores |
| Pinning Bitnami images or charts | Unpatched images | Upstream images, operators |
| Skipping the failover drill | Surprises in production | Rehearse failover in staging |

## 10. Best practices

- Use an operator for databases and clustered brokers unless the team can own the runbook.
- Use `volumeClaimTemplates` with an explicit StorageClass, set `persistentVolumeClaimRetentionPolicy` deliberately, and keep reclaim policy Retain for data of record.
- Use `partition` for staged updates of stateful sets; update the highest ordinal first and watch before continuing.
- Connect applications through the operator's read-write Service and implement reconnect with backoff.
- Spread replicas across nodes and zones (anti-affinity, topology spread; C15-L23).
- Test failover and restore regularly; record the observed RPO and RTO.
- Take backups to object storage and verify them by restoring; do not count replicas or snapshots as backups.
- Use upstream or operator-provided images, pinned by version or digest, and track security releases.
- Decide in-cluster versus managed explicitly and document the reasons.

## 11. Knowledge check

1. Name the four guarantees a StatefulSet adds over a Deployment.
2. A StatefulSet named `valkey` in namespace `brewbase` with `serviceName: valkey-headless` has three replicas. What is the DNS name of pod 2, and what happens to that name when the pod is rescheduled onto another node?
3. What is the PVC name for pod `rabbitmq-1` created from a template named `data`? What happens to that PVC when the StatefulSet is scaled from 3 to 2 with default retention? What changes with `whenScaled: Delete`?
4. A StatefulSet has 5 replicas, `updateStrategy.rollingUpdate.partition: 3`, and you change the image. Which pods update, in which order, and what do you do to finish the rollout?
5. Compare `OrderedReady` and `Parallel`. Give one system for each.
6. (Scenario) A node holding `db-0` loses power. The StatefulSet does not start `db-0` elsewhere. Why not, and what must you establish before forcing it?
7. In CloudNativePG, what are the `-rw`, `-ro` and `-r` Services for, and which one should the application use for writes?
8. Why can a failover with asynchronous replication lose data? Which two numbers describe what the business accepts?
9. Why is a replica not a backup? Give an example.
10. List three factors that favour a managed cloud database and three that favour an in-cluster one for Brewbase's orders database.
11. Why should you avoid pinning `bitnami/postgresql` in a new chart, and what do you use instead?

Answers: `exercises/L14_answers.md`.

## 12. Practical assignment

**Scenario.** Brewbase wants its stateful tier on Kubernetes for the dev platform. Show that it survives a database primary failure and a controlled queue upgrade, then recommend where the production database should run.

**Task.** Complete C15-LAB14 and write `stateful-report.md` with: (1) the identity evidence (pod names, PVC names, DNS names); (2) failover evidence: old and new primary, seconds to recovery, row counts before and after; (3) partitioned update evidence: `controller-revision-hash` per pod at the partition step and the commands; (4) a half-page recommendation for the production orders database (in-cluster operator versus managed), covering operations burden, failover, backups, cost, and the RPO you would accept.

**Acceptance criteria** (`check.sh`): RabbitMQ StatefulSet has 3 ready pods with PVCs `data-rabbitmq-0..2`; Valkey data survives pod deletion; the CNPG cluster has 2 ready instances and the primary has changed from the first one; 20 orders are present; the RabbitMQ revision hashes show pods 0 and 1 on the old revision and pod 2 on the new one while the partition is 2 (the script holds this state); `stateful-report.md` exists. Hints and solution: `exercises/L14_hints.md`, `exercises/L14_solution.md`.

## 13. Lesson summary

- A StatefulSet gives stable names, stable DNS through a headless Service, a PVC per pod and ordered operations; it does not replicate or fail over.
- `partition` stages rolling updates from the highest ordinal down; `OnDelete` hands control to you.
- `persistentVolumeClaimRetentionPolicy` sets what happens to PVCs on scale-down and delete.
- Operators encode operations: CloudNativePG creates instances, services and secrets, fails over, and backs up to object storage.
- Asynchronous replication can lose the last transactions at failover; replication is not backup.
- Avoid unmaintained Bitnami images and charts (DEP-27); use upstream images and project-maintained operators.
- In-cluster or managed is a decision about operations burden, failover, backups, cost and skills.

## 14. Further learning

Optional.

- **Kubernetes documentation** (Kubernetes project): https://kubernetes.io/docs/home/ - the StatefulSet concept and tutorial pages.
- **Kubernetes Patterns, 2nd Edition** (free e-book, Ibryam and Huss): https://www.redhat.com/rhdc/managed-files/cl-oreilly-kubernetes-patterns-ebook-399085-202306-en.pdf - the Stateful Service and Operator patterns.
- **Kubernetes Failure Stories** (community): https://k8s.af/ - search for storage and database incidents.
