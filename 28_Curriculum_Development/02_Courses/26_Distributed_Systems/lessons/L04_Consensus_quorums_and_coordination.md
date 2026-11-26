---
id: C26-L04
title: "Consensus, quorums and coordination"
course: C26
module: C26-M1
lesson_number: 4
status: draft
validated_on: null
level: specialist
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Consensus is the problem of getting a group of processes to agree on a value even when some of them fail. It is the hardest problem in distributed systems theory — and the most practically important. Every time Kubernetes elects a new leader for a controller, or RabbitMQ elects a quorum queue leader, or Kafka's KRaft controller elects a partition leader, a consensus protocol runs. This lesson teaches Raft — the most readable consensus algorithm — and makes it concrete through etcd, which powers Kubernetes' entire control plane.

## 2. Prerequisites

- C26-L03: Replication and consistency models

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain Raft leader election, log replication, and commit rules
2. Calculate fault tolerance for a quorum of a given size and explain why even-sized clusters are a poor choice
3. Diagnose quorum loss and leader churn in an etcd cluster
4. Design leader election with leases and fencing tokens to prevent split brain

## 4. Conceptual explanation

### Why consensus is needed

**Leader election:** who is currently the primary for a quorum queue? For a Kafka partition? For a controller?

**Configuration management:** a cluster needs agreement on which nodes are members, what the current configuration is, and which version of the configuration is active.

**Distributed locking:** only one job scheduler should run a given cron job at a time.

Without consensus, two nodes can each believe they are the leader, leading to split brain — both accept writes independently and their state diverges with no way to merge.

### Raft fundamentals

Raft (Ongaro & Ousterhout, 2014) is a consensus algorithm designed to be understandable. A Raft cluster has N nodes. At any time, one node is the **leader** and the rest are **followers** (or one may be a **candidate** during election).

**Terms:** Raft divides time into terms. Each term begins with an election. Terms are monotonically increasing integers. A higher term always wins a conflict.

**Leader election:**
1. Followers wait for heartbeats. If no heartbeat for `election_timeout` (150–300ms), the follower becomes a candidate.
2. The candidate increments its term and sends `RequestVote` RPCs to all other nodes.
3. A node votes for a candidate if: (a) the candidate's term is ≥ its own, (b) the candidate's log is at least as up-to-date as its own, (c) it hasn't already voted in this term.
4. The candidate wins if it receives votes from a majority (quorum): `floor(N/2) + 1`.
5. The new leader immediately sends heartbeats to prevent new elections.

**Log replication:**
1. The leader appends the client's request to its log.
2. The leader sends `AppendEntries` RPCs to all followers.
3. When a majority of nodes have appended the entry, the leader **commits** it.
4. The leader applies the committed entry to the state machine and responds to the client.
5. The leader notifies followers of the commit; they apply it too.

**Safety:** A log entry is only committed when it has been replicated to a quorum. A new leader is only elected if its log is at least as up-to-date as a quorum's logs. Therefore, a committed entry is never lost on failover.

### Quorum arithmetic

A cluster of N nodes can tolerate `f = floor((N-1)/2)` failures:

| N | Quorum needed | Max failures tolerated |
|---|---|---|
| 1 | 1 | 0 |
| 2 | 2 | 0 (both must be available) |
| 3 | 2 | 1 |
| 4 | 3 | 1 |
| 5 | 3 | 2 |
| 7 | 4 | 3 |

**Why even-sized clusters are a poor choice:** An N=4 cluster requires quorum=3, so it tolerates only 1 failure — the same as N=3. But N=4 has the additional risk of a 2-2 split vote during elections, potentially causing prolonged leader churn. The extra node provides no additional fault tolerance. Always use odd-sized clusters.

### etcd as Kubernetes' source of truth

etcd is a distributed key-value store that implements Raft. Kubernetes stores all cluster state in etcd: pods, deployments, configmaps, secrets, namespaces, service accounts, RBAC rules, and more.

```bash
# Inspect etcd members
etcdctl member list --write-out=table

# Check health of all members
etcdctl endpoint health --cluster

# Watch key changes
etcdctl watch /registry/pods/brewbase/ --prefix

# Read a key
etcdctl get /registry/namespaces/brewbase --print-value-only | strings
```

### Kubernetes Lease objects and controller leader election

Kubernetes uses Lease objects (in the `coordination.k8s.io/v1` API) for controller leader election. Each controller (kube-controller-manager, scheduler, custom operators) holds a Lease on a specific key. The leader updates the lease `renewTime` every few seconds. If the leader fails to renew, another instance acquires the lease after `leaseDurationSeconds`.

```yaml
apiVersion: coordination.k8s.io/v1
kind: Lease
metadata:
  name: kube-controller-manager
  namespace: kube-system
spec:
  holderIdentity: "controller-manager-pod-abc123"
  leaseDurationSeconds: 15
  renewTime: "2026-01-15T14:03:21.000000Z"
```

**Split brain prevention with fencing tokens:** A new leader must include a monotonically increasing fencing token (e.g., the Raft term or the Lease resource version) in every write. The storage system rejects writes with outdated tokens. This ensures that a stale leader (which still believes it is the leader) cannot corrupt state after a new leader has been elected.

### Kafka KRaft controllers

Apache Kafka 4.0 removed ZooKeeper. KRaft (Kafka Raft) uses Raft for all Kafka coordination:
- Cluster metadata (partition assignments, topic configs)
- Controller election (one broker acts as the active controller)
- Broker registration and liveness

KRaft controller quorum is a subset of brokers designated as `controller` or `combined` role nodes.

### RabbitMQ quorum queues

RabbitMQ quorum queues (the production-recommended queue type since RabbitMQ 3.8) use Raft for replication. Each quorum queue has a leader and 1+ followers. All writes go through the leader. The queue is available as long as a majority of its members are up.

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant L as Leader (term 3)
    participant F1 as Follower 1
    participant F2 as Follower 2

    L->>F1: AppendEntries(term=3, entry="write x=5")
    L->>F2: AppendEntries(term=3, entry="write x=5")
    F1-->>L: success
    F2-->>L: success
    Note over L: quorum reached (2 of 3)<br/>COMMIT entry
    L->>L: apply to state machine
    L->>F1: notify commit
    L->>F2: notify commit
    L-->>Client: OK (x=5 written)
```

## 6. Real-world engineering examples

**The Kubernetes etcd split brain (hypothetical, illustrative):** If etcd is deployed as a 2-node cluster (which some guides incorrectly suggest for "simplicity"), any network partition between the two nodes causes both to lose quorum simultaneously. Neither can accept writes. Kubernetes cannot schedule pods, update deployments, or process any state change. The cluster becomes completely read-only. With a 3-node etcd cluster, one node can be lost (network partition, crash, maintenance) and the remaining 2 nodes have quorum and continue operating. This is why etcd documentation strongly recommends 3, 5, or 7 nodes.

**The RabbitMQ classic queue to quorum queue migration:** A financial services company was running RabbitMQ classic queues (mirrored queues in pre-3.8 terminology). Classic mirrored queues do not use Raft — they mirror asynchronously and can lose messages on network partition. During a maintenance window, two nodes were briefly isolated from the cluster. When they rejoined, the classic queue's "promoted" copy had diverged, and messages from the isolated period were lost. After migrating to quorum queues (Raft-based), the same maintenance scenario caused the queue to pause (leader not elected) but no messages were lost.

## 7. Technical demonstration

```bash
# Run a 3-node etcd cluster locally (not executed — lab reference)
# docker compose -f etcd-cluster.yml up -d

# Check cluster health
# docker exec etcd0 etcdctl --endpoints=localhost:2379,localhost:2380,localhost:2381 \
#   endpoint health --cluster

# Watch leader election
# docker exec etcd0 etcdctl endpoint status --cluster --write-out=table

# Kill the leader and observe election
# docker stop etcd1  # (if etcd1 is the leader)
# Watch: docker exec etcd0 etcdctl endpoint status --cluster

# Lose quorum (stop 2 of 3 nodes) and observe writes failing
# docker stop etcd1 etcd2
# docker exec etcd0 etcdctl put /test/key value  # should fail
# ETCDCTL_API: Error: context deadline exceeded

# Restore quorum
# docker start etcd1
# docker exec etcd0 etcdctl put /test/key value  # should succeed now

# Inspect Kubernetes controller Lease
# kubectl get lease kube-controller-manager -n kube-system -o yaml
```

## 8. Hands-on lab

**Lab C26-LAB04: Break an etcd cluster on purpose**

1. Start a 3-node etcd cluster using the provided Docker Compose file. Verify all three nodes are healthy using `etcdctl endpoint health --cluster`.
2. Use `etcdctl endpoint status --cluster --write-out=table` to identify which node is the current leader.
3. Kill the leader with `docker stop`. Observe: (a) how long does the election take? (b) which node becomes the new leader? (c) are writes available during the election window? Measure the write unavailability duration.
4. Put Toxiproxy between etcd0 and etcd1 (partition one member). Observe: (a) can the remaining two nodes (etcd1, etcd2) still elect a leader and serve writes? (b) what does etcd0 report when you try to write to it? This demonstrates that the minority partition (etcd0) correctly refuses to serve writes.
5. Lose quorum: stop two of the three etcd nodes. Attempt a write to the remaining node. Record the error message. Restore both nodes. Observe how long it takes for the cluster to recover.
6. Install kind with 3 worker nodes. Inspect the Kubernetes Lease object for `kube-controller-manager` in the `kube-system` namespace. Find the `holderIdentity`, `leaseDurationSeconds`, and `renewTime`. Explain what happens to leader election if the holder's pod is killed.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Running etcd with 2 nodes | Zero fault tolerance; either node failure = quorum loss | Always use 3, 5, or 7 nodes |
| Running etcd with 4 nodes | Same fault tolerance as 3 nodes (tolerates 1 failure); extra risk of 2-2 split vote | Use 5 nodes if 2 failure tolerance is needed |
| Short `election_timeout` (< 150ms) | Frequent spurious elections; leader churn | Use Raft's recommended 150–300ms election timeout; much longer than heartbeat interval |
| No fencing tokens on distributed locks | Stale leader writes after new leader is elected (split brain) | Include the Lease resource version as a write precondition; storage rejects outdated tokens |
| Storing large values in etcd | etcd is designed for small keys (< 1MB); large values degrade performance | Store large data in object storage or the database; store only references in etcd |

## 10. Best practices

1. **Use odd-sized clusters** — N=3, 5, or 7; never 2 or 4; the extra node in an even-sized cluster adds no fault tolerance and can cause split-vote delays.
2. **Distribute etcd nodes across failure domains** — place each etcd node in a different availability zone; losing one zone must not lose quorum.
3. **Back up etcd regularly** — `etcdctl snapshot save`; test restore procedures; losing the etcd data is equivalent to losing the entire Kubernetes cluster state.
4. **Monitor election frequency** — frequent elections (more than once per hour in production) indicate network instability, overloaded nodes, or misconfigured timeouts; alert on `etcd_server_leader_changes_seen_total` rate.
5. **Use quorum queues for all production RabbitMQ queues** — classic mirrored queues are deprecated; quorum queues provide Raft-based durability with correct behavior on network partitions.

## 11. Knowledge check

1. A Raft cluster of 5 nodes can tolerate how many simultaneous node failures?

   a) 1
   b) 2 — with 5 nodes, the quorum required is floor(5/2)+1 = 3; a quorum of 3 out of 5 means the cluster can function with any 3 nodes available; therefore it can tolerate 5−3=2 simultaneous failures; this is why production etcd clusters typically use 5 nodes (tolerate 2 failures) rather than 3 (tolerates only 1); for safety-critical systems, 7 nodes (tolerates 3 failures) may be used, but the write latency increases as more nodes must acknowledge each write
   c) 3
   d) 4

2. Why does Raft require the new leader's log to be at least as up-to-date as a quorum's logs before it can be elected?

   a) To ensure the new leader has a higher term number than any previous leader
   b) This safety requirement prevents a node with a stale log from being elected leader; if a node with a shorter log was elected, it might overwrite committed log entries that it does not have; since committed entries were replicated to a quorum before being committed, and the new leader must receive votes from a quorum, any node that received votes from a quorum must have the latest committed entries; the "at least as up-to-date" check compares the log's last term and length; this guarantees that all committed entries are present in the new leader before it starts accepting new writes
   c) To prevent two nodes from having the same term number simultaneously
   d) To allow the new leader to calculate the correct quorum size

3. The purpose of a fencing token in distributed leader election is:

   a) To encrypt leader heartbeat messages to prevent man-in-the-middle attacks
   b) To prevent a stale leader from corrupting state after a new leader has been elected — after a network partition heals, the old leader (which was partitioned away and missed its own demotion) may still believe it is the leader and attempt writes; without a fencing token, the storage system cannot distinguish old-leader writes from new-leader writes; the fencing token is a monotonically increasing number (the Raft term, the Lease resource version, or a ZooKeeper epoch) that the storage system validates on every write; the old leader's token is lower than the new leader's token, so the storage system rejects the stale writes
   c) To identify the leader to external clients for routing purposes
   d) To prevent followers from sending `RequestVote` messages to other followers

4. Kafka 4.0's KRaft mode differs from ZooKeeper-based Kafka in that:

   a) KRaft uses a separate etcd cluster for metadata storage instead of ZooKeeper
   b) KRaft embeds the Raft consensus protocol directly into Kafka brokers for cluster metadata management, eliminating the need for a separate ZooKeeper ensemble; the KRaft controller quorum is a designated set of broker nodes (or dedicated controller nodes) that run Raft for metadata topics (topic configs, partition assignments, broker registrations); this simplifies operations (one fewer component), improves startup time, and allows Kafka to scale to millions of partitions without ZooKeeper bottlenecks; ZooKeeper was removed entirely in Kafka 4.0 (earlier versions had a migration path)
   c) KRaft stores all Kafka data in a PostgreSQL database instead of log files
   d) KRaft uses a single coordinator node instead of a quorum, making it faster but less fault-tolerant

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the etcd lab environment, measure election time by: (a) establishing a baseline write latency, (b) killing the leader and measuring time until writes succeed again (using a write loop), (c) plotting the write latency over time around the leader failure event. Repeat 5 times and report mean election time.
2. Implement a distributed lock using etcd in Python: (a) write a `DistributedLock` class that acquires a lease, renews it in a background thread, and releases it on exit; (b) implement fencing tokens by including the etcd revision number in writes; (c) demonstrate that two lock holders cannot hold the lock simultaneously by running two Python processes.
3. Research etcd's watch mechanism. How does `etcdctl watch --prefix /registry/pods/` work internally? What is a watch response? How does the Kubernetes API server use watches to implement the informer pattern? Why is this more efficient than polling the API server every second?

## 13. Lesson summary

Consensus allows distributed processes to agree on a value even when some fail. Raft divides time into terms; a leader is elected with a quorum majority; log entries are committed when replicated to a quorum; committed entries are never lost because new leaders must have a quorum's latest log. Quorum arithmetic: N=3 tolerates 1 failure, N=5 tolerates 2. Always use odd-sized clusters — even-sized clusters have the same fault tolerance as the smaller odd size with added split-vote risk. etcd implements Raft and stores all Kubernetes cluster state; losing quorum makes Kubernetes unable to process state changes. Kubernetes uses Lease objects for controller leader election, with monotonically increasing resource versions as fencing tokens. Kafka 4.0 removed ZooKeeper entirely; KRaft embeds Raft directly in brokers.

## 14. Further learning

- [Raft paper — Ongaro & Ousterhout (2014)](https://raft.github.io/raft.pdf)
- [Raft visualization — raft.github.io](https://raft.github.io/)
- [etcd operations guide](https://etcd.io/docs/v3.5/op-guide/)
- [KRaft architecture — Apache Kafka](https://kafka.apache.org/documentation/#kraft)
