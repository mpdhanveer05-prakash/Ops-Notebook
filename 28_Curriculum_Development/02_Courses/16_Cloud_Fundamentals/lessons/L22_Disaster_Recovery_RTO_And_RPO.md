---
id: C16-L22
course: C16
module: C16-M6
title: Disaster recovery, RTO and RPO
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C16-L21]
environment: local
cost: "Free"
tools: ["Bash (Linux, macOS, or Git Bash on Windows)", "Python 3.9 or newer (standard library only; recorded with CPython 3.13.17)", "A Mermaid-capable Markdown viewer (optional, for the diagram)"]
diagrams: [C16-D17]
labs: [C16-LAB22]
browser: {runtime: drill, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Disaster recovery, RTO and RPO

## 1. Lesson introduction

Brewbase now survives the loss of a zone (C16-L21). On a Thursday afternoon a developer cleaning up test data runs one SQL statement against the wrong database and deletes the orders of a whole shop. Within a second the replica in the other zone has faithfully deleted them too. The two-zone design did exactly what it was built to do, and it made the mistake twice as fast.

Later the same quarter, a different question arrives from the owner: "If the whole region were unavailable for a day, how long until we take orders again, and how much would we have lost?" Nobody can answer. There is a backup job, someone believes it runs every night, and no one has ever restored from it.

**Disaster recovery** (DR) is the discipline behind those two questions. High availability keeps a service running through the failures you expect. DR gets it running again after the failures that high availability cannot absorb: a whole region lost, data deleted or corrupted, an attacker encrypting everything they can reach. DR starts with two numbers that the *business* chooses, **how long** it can be without the service and **how much recent data** it can afford to lose, and then picks the cheapest design that achieves them.

In this lesson you derive those numbers from a business impact analysis, compare the four standard DR strategies by what they cost and what they recover, learn why replication is not a backup, and practise the one habit that separates a plan from a hope: a timed restore. The lab models a backup schedule, a log archive and a point-in-time restore on your own machine and lets you measure what you promised.

**The problem this lesson solves:** a backup you have never restored, with recovery targets nobody chose, gives a false sense of safety; you need targets derived from business impact, a strategy matched to them, and a measured restore to prove it.

## 2. Prerequisites

- C16-L21: failure domains, replicas, promotion, and the idea that availability and recovery are different questions.
- C16-L13 and C16-L14: object storage (buckets, versioning) and what a database backup and a replica are.
- Arithmetic with minutes and percentages; reading JSON and CSV. Python is used for the lab's model and the checker.

**Self-check.** Try these before reading on.

1. A replica applies every change from the primary within a second. Can it protect you from a mistaken `DELETE`? (Answer: no, it replays the delete too.)
2. What does the "retention" of a backup mean? (Answer: how long backups are kept before they are deleted; it limits how far back you can recover.)
3. If the primary database has asynchronous replication to a replica and the primary is lost, what can be lost? (Answer: the writes acknowledged but not yet replicated, the replication lag.)

## 3. Learning objectives

After this lesson you will be able to:

1. Derive RTO and RPO targets for Brewbase services from a business impact analysis.
2. Compare backup-and-restore, pilot light, warm standby and active-active strategies by RTO, RPO and cost.
3. Explain why replication is not a backup and how immutability protects against ransomware.
4. Perform a timed backup and restore and compare the measured RTO and RPO with the targets.

**How you will know:** you can give each Brewbase service a tier and a pair of targets with a business reason, choose a strategy for each, and show a measured restore next to the target it must meet.

## 4. Conceptual explanation

### 4.1 Failure, disaster, and why high availability is not enough

C16-L21 dealt with **failures**: a process crashes, an instance dies, a zone loses power. The design absorbs them, and the service continues or pauses briefly. A **disaster** is an event that your normal redundancy does not absorb, so that service stays down or data is gone until you actively recover. Four kinds matter for Brewbase:

| Kind of disaster | Example | Why redundancy does not help |
|---|---|---|
| Loss of a site | A region is unavailable for hours or days; a fire, flood or a long regional outage | Both zones are inside the lost region |
| Loss of data by mistake | A wrong `DELETE`, a faulty migration, a buggy release that corrupts rows | The mistake is copied to every replica, immediately and correctly |
| Loss of data by malice | Ransomware, a compromised administrator deleting buckets and backups | The attacker uses the same credentials that production uses |
| Loss of control | An account suspended, credentials lost, the infrastructure deleted by an automation error | The recovery tools themselves may be unreachable |

The practical rule: **high availability protects against failures of components; disaster recovery protects against loss of data and of whole environments.** You need both, and they cost different things. HA is about keeping going; DR is about getting back.

### 4.2 Business impact analysis and criticality tiers

You cannot choose recovery targets from a technical mood. You choose them from what an outage costs, and that is the job of a **business impact analysis** (BIA): for each service, what does the business lose per hour down, and what does it lose per unit of data lost?

For Brewbase, take invented but realistic figures: 150,000 orders a month at an average of 240 INR, shops open 12 hours a day for 30 days (360 hours). That is about 420 orders an hour while open, or about 100,000 INR of sales per open hour on average, and about 144,000 INR at the lunch peak (600 orders an hour). Walk through the services:

| Service | What an outage or data loss means | Tier |
|---|---|---|
| `orders-db` (orders and payments state) | No orders; every acknowledged order that is lost is a sale to remake or refund | 1 |
| `orders-api` | No orders can be taken | 1 |
| `inventory-api` and its data | Shops can sell on stale stock figures for hours; staff correct it by hand | 2 |
| `web` (menu and site) | A cached menu is enough for hours | 2 |
| `worker` (notifications) | Messages arrive late; no sales lost | 3 |
| Reporting and analytics | Managers wait until tomorrow; data can be rebuilt from orders | 3 |

A **criticality tier** groups services by how much recovery effort and money they deserve. Tier 1 is the business stopping; tier 3 is an inconvenience. The tiers give you something to say to finance: "We will pay for fast recovery of the two tier-1 services and accept a day for tier 3."

Two traps. Do not make everything tier 1: it makes the plan unaffordable and so it never gets built. And do not let engineers choose the tiers alone: the business must say that the loyalty ledger can wait four hours; engineers can say what that costs.

### 4.3 RTO and RPO

Two numbers describe every recovery target, and they answer two different questions.

- **Recovery time objective (RTO):** the longest the service may be unavailable after a disaster. "We must take orders again within 90 minutes." It is measured from the moment the disaster starts (not the moment someone notices) until the service works for customers.
- **Recovery point objective (RPO):** the most data, measured as time, the business accepts losing. "We can lose at most the last 5 minutes of orders." It is measured backward from the disaster to the newest data that survived.

```text
        last surviving data          disaster          service back
 ----------|------------------------------|----------------|-------------> time
           |<-------- data lost ---------->|<--- downtime -->|
           |   (what RPO limits)           |  (what RTO limits)
```

Three ideas that beginners mix up:

1. **RTO and RPO are independent.** A design can recover in 5 minutes and lose a day of data (a quick failover to a stale copy), or lose nothing and take 8 hours (a perfect backup and a slow rebuild).
2. **They are targets, set by the business, until you measure them.** The *measured* values from a drill are the truth; if they exceed the targets, the design does not meet them, whatever the diagram says.
3. **RTO has many parts.** Time to *detect* the disaster, to *decide* to declare it, to *provision* a new environment, to *restore* data, to *validate* that it works, and to *switch* users over. Teams that estimate only "restore time" are routinely off by a factor of several, because the human parts dominate.

A realistic RTO budget for a Brewbase database restore, in minutes:

| Step | Estimate | Note |
|---|---|---|
| Detect | 5 | monitoring and an alert |
| Decide | 10 | two independent checks, then someone with authority declares |
| Provision | 20 | create network and host from code |
| Restore data | about 10 | 50 GB at about 100 MB/s (an assumption) is 500 seconds, about 8.3 minutes, plus log replay |
| Validate | 10 | row counts, a test order, newest order time |
| Switch | 5 | repoint the application, lower DNS TTL in advance |
| **Total** | **about 60** | the data restore is a minority of the time |

### 4.4 The four DR strategies

Cloud providers' DR guidance describes four strategies that sit on one scale: the more of the environment you keep running *before* a disaster, the faster you recover and the more you pay every month. The names below are the common ones (for example in AWS's published disaster-recovery whitepaper; Azure and Google Cloud describe the same ideas with their own wording).

| Strategy | What exists before the disaster | Typical RTO | Typical RPO | Relative monthly cost |
|---|---|---|---|---|
| **Backup and restore** | Only backups (and the code that builds the environment) in another region | Hours | The backup interval | Lowest: storage plus occasional tests |
| **Pilot light** | A running copy of the data (a small database replica); everything else defined but switched off | Tens of minutes to hours | Minutes | Low: the database, not the servers |
| **Warm standby** | A complete but scaled-down environment, running and receiving data | Minutes | Seconds to minutes | Medium: a fraction of production |
| **Multi-site active-active** | Full capacity in two or more sites, both serving customers | Near zero | Near zero | Highest: two environments, plus the complexity of keeping data consistent |

The figures are orders of magnitude, not promises. Your own design and testing decide the real numbers. For the lab, a rubric uses illustrative values: backup-and-restore 240 minutes and 60 minutes, pilot light 60 and 15, warm standby 15 and 5, active-active 1 and 0, at roughly 5 to 10, 15 to 25, 40 to 60 and 100 to 200 percent of the cost of one production environment. They are for practice in choosing, not for quoting to a customer.

**How to choose:** list the targets for each service, pick the *cheapest* strategy whose RTO and RPO meet them, and write down what you accepted. The common mistake is to pick the strategy for the most critical service and apply it to everything. Brewbase would use warm standby for the order path, backup-and-restore for reporting, and a pilot light for a ledger that needs a short RPO but a long RTO.

**The cost is not only servers.** Active-active needs data replication across regions with conflict handling; it is expensive in engineering time as well as in money. Backup-and-restore is cheap to run and expensive when it fails to work on the day, because nobody practised.

### 4.5 Backups versus replication

A **replica** is a live copy that follows the primary. A **backup** is a point-in-time copy that does *not* follow it. They answer different questions, and confusing them is one of the most expensive mistakes in operations.

| | Replica (replication) | Backup |
|---|---|---|
| Purpose | Availability: take over quickly if the primary dies | Recovery: go back to a known good moment |
| Freshness | Seconds behind the primary | As old as the last backup, plus any shipped change log |
| A mistaken `DELETE` or a corrupting bug | Copied to the replica at once | Stays out of the backup taken before the mistake |
| Ransomware that encrypts the database | Encrypted copy replicated | An earlier backup is still clean, if the attacker could not touch it |
| Cost of recovering from a bad change | Cannot | Restore to just before the change |

So: **corruption and deletion replicate too.** The replica is faithful by design, and that faithfulness is the problem when the thing being faithfully copied is a mistake.

**Point-in-time recovery (PITR)** is how a backup becomes precise. You take a periodic **base backup** (a full copy), and you continuously ship the database's **change log** (in PostgreSQL, the write-ahead log, WAL) to storage outside the server. To recover, you restore the newest base backup before the moment you want, then **replay** the shipped log up to that moment. The base backup interval controls how much log must be replayed (part of RTO) and how much storage you use. The log shipping interval controls how much recent data can be lost if the server and its disk vanish (the RPO), because changes not yet shipped exist only on the lost machine. The lab models exactly this and lets you change both numbers.

A backup is also only as good as its last **restore test**. The rule that experienced teams repeat is: *a backup you have not restored is a hope, not a backup.* Corrupted archives, missing log segments, a lost encryption key, and a restore that takes three times as long as estimated are discovered only by restoring.

### 4.6 3-2-1, immutability and ransomware

The classic rule for keeping backups safe is **3-2-1**: keep at least **three** copies of the data, on **two** different kinds of media or storage systems, with **one** copy somewhere else (another region or account). In a cloud setting the "one elsewhere" is usually a copy in a second region and, better, in a second account with separate credentials. (Engineering depth, including key management and verification, is in C24.)

Ransomware changes the problem. An attacker with administrator rights in your cloud account does not stop at encrypting the database: they look for the backups and delete or encrypt those too. The defence is an **immutable** backup: one that nobody, not even an administrator, can alter or delete until a retention period expires. Object storage services provide this under names that differ by provider (S3 Object Lock on AWS, immutable blob storage on Azure, bucket retention policies and Bucket Lock on Google Cloud; check each provider's current documentation, because modes and options change). The related controls are **versioning** (overwrites and deletes keep the earlier version), a **separate account** for backups so that production credentials cannot reach them, and **write-only credentials** for the backup job (it may add objects and may not delete them).

The test of a ransomware defence is a question: "If an attacker had every credential production has, which backup could they still not destroy?" If the answer is "none", you do not have a backup, you have a copy.

### 4.7 Cross-region copies and what they cost

A backup in the same region as the database protects against many things and not against the loss of the region. DR for a regional disaster needs a copy in another region, and that has three costs.

- **Storage** in the second region (you pay for each gigabyte-month, and for versions and retention).
- **Transfer**: moving data between regions is normally charged, and the daily volume of the change log plus periodic base backups adds up.
- **Compliance**: where the data may legally live. For Brewbase's customer data, the DR region must be in the same country (assume India); a region in another country can be forbidden, whatever the price.

A rough monthly bill for the backup path, with **invented prices** to show the arithmetic: a 50 GB base backup kept 30 days with daily copies is 50 GB x 30 = 1,500 GB-months of base backups if you keep every daily one (compression and incrementals reduce this a lot); 5 GB of log per day for 30 days is 150 GB; at a made-up 0.02 per GB-month that is (1,500 + 150) x 0.02 = 33 per month, plus transfer. Always check how a provider charges for retrieval and for cross-region transfer, because those lines, not storage, are the surprise (C16-L24 and C16-L25).

### 4.8 Runbooks and DR tests

A plan is a document plus a rehearsed team. A **runbook** is the written procedure for a specific disaster: who declares it, the numbered steps with commands, who does each step, where the credentials for recovery live (separate from the thing being recovered), and how you know you are done. Write it for the person on call at 3 a.m. who has never done it.

A **DR test** is a drill of the runbook. Levels of ambition:

1. **Restore test:** restore the latest backup into a scratch environment, validate it, and time it. Do this at least quarterly, and automatically if you can.
2. **Tabletop:** talk through a disaster scenario with the team and find gaps ("who has the key to the backup account?").
3. **Game day:** cause a real failure in a controlled way and recover (C22 covers game days and chaos engineering).

Measure the results against RTO and RPO and write down the gap. A DR test that always passes is probably not testing anything difficult.

## 5. Architecture and working principles

### 5.1 The strategies on one picture

```mermaid
%% C16-D17 DR strategies on the RTO RPO and cost axes
%% Used in: C16-L22. Alt text: Four disaster recovery strategies ordered from cheapest and slowest to most expensive and fastest: backup and restore with recovery in hours and loss up to the backup interval, pilot light with the database running and the rest switched off, warm standby with a scaled-down running copy, and multi-site active-active with full capacity in both sites; arrows show cost rising and RTO and RPO falling, and a note says the figures are illustrative and depend on the design.
flowchart LR
    A["Backup and restore<br/>RTO: hours<br/>RPO: backup interval<br/>Cost: lowest<br/>Only backups exist"] --> B["Pilot light<br/>RTO: tens of minutes to hours<br/>RPO: minutes<br/>Cost: low<br/>Data copy runs, rest is off"]
    B --> C["Warm standby<br/>RTO: minutes<br/>RPO: seconds to minutes<br/>Cost: medium<br/>Scaled-down copy runs"]
    C --> D["Multi-site active-active<br/>RTO: near zero<br/>RPO: near zero<br/>Cost: highest<br/>Full capacity in both sites"]
    N["Cost rises left to right;<br/>RTO and RPO fall.<br/>Figures are illustrative and depend on the design."] -.-> A
    N -.-> D
```

*Figure C16-D17. DR strategies on the RTO, RPO and cost axes.*

1. **Backup and restore** is the leftmost box: only backups exist outside the failed region. Everything else (network, servers, database) is rebuilt from code and data after the disaster. Cheapest, slowest.
2. **Pilot light** keeps the part that cannot be rebuilt quickly (the data, in a small running database that receives changes) alive in the recovery region. Application servers are defined but off; at disaster time you start them and scale up.
3. **Warm standby** keeps a complete environment running at reduced size and receiving data. At disaster time you scale it up and switch traffic.
4. **Active-active** runs full environments in two sites, both serving customers. There is no recovery step for a site loss, only a reduction in capacity.
5. **Reading the arrows:** moving right, monthly cost rises while RTO and RPO fall. The note reminds you that the figures are illustrative.

*Alt text:* Four strategies in a row from backup-and-restore to active-active; cost rises to the right while recovery time and data loss fall.

### 5.2 How RPO and RTO come out of a schedule

For a database protected by a base backup and a shipped change log, two numbers follow from two settings.

```text
RPO (worst case)  ≈  log shipping interval  (+ the time a shipment takes)
RTO               ≈  detect + decide + provision + (database size / restore speed)
                     + (log to replay / replay speed) + validate + switch
```

The shipping interval is the dominant term of the RPO: if you ship every 5 minutes, the newest 5 minutes may exist only on the lost machine. The base-backup interval does not change the RPO; it changes how much log is replayed, so it enters the RTO. The restore speed term is the one that grows with the data: a 50 GB database at 100 MB/s needs 500 seconds, but a 5 TB database needs 50,000 seconds (about 14 hours) at the same speed, which is why very large databases move to different designs (replicas, snapshots, or pilot light) rather than restoring from backup.

### 5.3 What each failure needs

| Disaster | HA alone | Backup and restore | Replica or standby | Immutable cross-account backup |
|---|---|---|---|---|
| Instance or zone failure | Handles it | Not needed | Handles it | Not needed |
| Region lost | Does not help | Recovers (hours) | Handles it if the replica is in another region | Provides the copy to rebuild from |
| Mistaken delete or corruption | Spreads it | Recovers via PITR | Spreads it | Recovers if a clean version exists |
| Ransomware with admin rights | Spreads it | Only if backups survive | Spreads it | The only thing that survives |
| Loss of the cloud account | Does not help | Not if backups are in the same account | Not if in the same account | Recovers if held in a separate account or provider |

The columns are cumulative in cost and independent in purpose. A mature design uses several.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

**The replica that deleted the evidence.** A team runs a two-zone database with a synchronous replica and considers itself safe. An engineer applies a migration that corrupts a column. The corruption replicates in milliseconds. The team recovers only because it also had nightly base backups and a shipped log; it restores to a time just before the migration and replays the log. The lesson was not that replication is bad, but that it solves a different problem.

**The backup nobody restored.** A shop chain's nightly job reports "success" every night for two years. When a disk fails, the restore fails: the job had been archiving an empty directory since a path was changed. The only evidence of the failure would have been a restore test. After the incident, the team adds an automated weekly restore into a scratch database and an alert when the restored row count differs from production by more than a threshold.

**The ransomware that found the backups.** An attacker obtains a developer's cloud access key with broad permissions. They encrypt the database and delete the backup bucket in the same account. A second company with the same attack had a backup bucket with object lock in a separate account, written by a role that could not delete; its recovery cost a day and no data. The difference was not budget; it was one architecture decision made in advance.

**The RTO that was really a list of people.** A team promised a four-hour RTO from a backup test that took 40 minutes. In a real drill the clock ran 5 hours: the on-call engineer could not reach the person who held the key to the backup account, the infrastructure-as-code repository was in the region that was down, and nobody had permission to create a database in the recovery account. The 40-minute number was real; it was one line of the budget.

**The pilot light that became too cold.** A company keeps a small replica and "off" servers in a second region. Two years later a scripted start fails: the machine images were deleted by a clean-up policy, and the infrastructure code refers to an instance type that is no longer available there. Pilot light and warm standby need regular drills precisely because the parts that are switched off drift.

## 7. Technical demonstration

All outputs below were produced by running the lab model on the author's machine (Windows, Git Bash, CPython 3.13). Timings of the restore steps differ on your machine. The model is not PostgreSQL: it uses SQLite, a JSON-lines change log and a folder as the object store, and it uses virtual time for the trading day so that a run takes seconds.

### 7.1 The disaster, with the starter schedule

The starter schedule takes a base backup every 4 hours and ships the log every 30 minutes:

```bash
cd ~/c16-lab22
cat schedule.json
bash run.sh volume-loss
```

```text
{"base_backup_every_s": 14400, "wal_ship_every_s": 1800}
INCIDENT t=12599.75: the database volume and its replica are gone
simulated 25199 orders; 1 base backups, 6 shipped log segments; 3600 records only in the lost local log
restored from base 0.0 + 21599 log records in 0.290 s (base fetch 0.023 s, replay 0.267 s)
{"scenario": "volume-loss", "orders_expected": 25199, "orders_missing": 3600, "last_restored_order_t": 10799.5, "shop7_rows_in_restore": 1800, "measured_rpo_s": 1800.25, ...}
```

Reading it: the volume and its replica were lost at t=12,599.75 s. The last shipment was at 10,800 s, so the newest recovered order is at 10,799.5 s: the measured RPO is 1,800.25 seconds (30 minutes) and 3,600 orders are gone. The 30-minute shipping interval is the cause. The restore used the only base backup (taken at t=0, empty) and replayed 21,599 log records, which is fast in the model but is a long replay in real life.

### 7.2 Tune the schedule and measure again

A base backup every hour and the log shipped every minute:

```bash
echo '{"base_backup_every_s": 3600, "wal_ship_every_s": 60}' > schedule.json
bash run.sh volume-loss
```

```text
restored from base 10800.0 + 3480 log records in 0.422 s (base fetch 0.041 s, replay 0.381 s)
{"scenario": "volume-loss", "orders_expected": 25199, "orders_missing": 120, "last_restored_order_t": 12539.5, "measured_rpo_s": 60.25, "orders_lost_at_disaster": 120, ...}
```

The measured RPO fell from 1,800 s to 60 s, almost exactly the shipping interval, and the number of records replayed fell from 21,599 to 3,480 because the newest base backup is now less than an hour old. Two different settings, two different effects: shipping sets the RPO, base backups set the replay (and so part of the RTO).

Try a few more schedules and read the pattern (measured in this model with the disaster at t=12,599.75 s, just before a shipment for each of these intervals):

| Base backup every | Log shipped every | Measured RPO | Orders lost | Log records replayed | Replay time |
|---|---|---|---|---|---|
| 14,400 s | 1,800 s | 1,800.25 s | 3,600 | 21,599 | 0.27 s |
| 3,600 s | 120 s | 120.25 s | 240 | 3,360 | 0.24 s |
| 3,600 s | 60 s | 60.25 s | 120 | 3,480 | 0.38 s |
| 21,600 s | 60 s | 60.25 s | 120 | 25,079 | 2.25 s |
| 1,800 s | 300 s | 300.25 s | 600 | 3,000 | 0.12 s |

The RPO column is the shipping interval (a quarter of a second less than it in this run); the replay columns follow the base-backup interval. The 21,600-second row recovers the same data as the 3,600-second row but replays seven times as many records and takes about six times as long to replay: a base backup taken less often is cheaper to store and slower to recover from. (The replay times are real-clock timings on one machine and vary from run to run.)

### 7.3 Extrapolate the RTO, honestly

The lab's database is 4 MB, not 50 GB, so its restore time says little by itself. `verify` scales the base-restore step to a 50 GB database at the lower of the measured speed and an assumed 100 MB/s, then adds your detect, decide, provision and validate estimates. With estimates of 5, 10, 20 and 10 minutes, the result of one run is:

```text
estimated RTO 55.2 min (steps 45 + restore 10.2 + replay 0.01)
```

(The restore term varies from about 8 to 16 minutes between runs on the author's machine, because the model's fetch of a 4 MB file is timed by the real clock; that variation is itself a lesson about trusting a single timing.) The point is the structure: 45 of the 55 minutes are decisions and provisioning, not data transfer.

### 7.4 Replication is not a backup

```bash
bash run.sh bad-delete 8999.5
cat audit.log
```

```text
INCIDENT: at t=9000.0 someone deleted shop 7's orders; noticed at t=9300.0 (see audit.log)
restored from base 7200.0 + 3600 log records in 0.399 s (base fetch 0.041 s, replay 0.358 s)
{"scenario": "bad-delete", "orders_expected": 17999, "orders_missing": 0, "last_restored_order_t": 8999.5, "shop7_rows_in_restore": 1500, "shop7_rows_in_replica": 50, "restore_target_before_bad_change": true, ...}
t=9000.0 operator ran: DELETE FROM orders WHERE shop = 7   (meant to be a test-shop clean-up)
```

The restore to 8,999.5 s (half a second before the delete) recovers every order: 1,500 of shop 7's orders. The replica, which applied the delete at once, holds only the 50 orders placed after it. Restoring to a time *after* the delete shows the opposite:

```bash
bash run.sh bad-delete 9100
```

```text
{"scenario": "bad-delete", "orders_expected": 18200, "orders_missing": 1500, ..., "shop7_rows_in_restore": 17, "restore_target_before_bad_change": false, ...}
```

At 9,100 s the restore faithfully reproduces the deleted state: 1,500 orders missing. **A point-in-time restore is only as good as the time you choose**, and finding that time is detective work (audit logs, application logs, the moment of the complaint).

### 7.5 The same ideas in PostgreSQL (illustration, not run here)

These lines show how the model's ideas appear in PostgreSQL 16 or 17 configuration. I did not execute them for this lesson; check the current PostgreSQL documentation before using them.

```text
# postgresql.conf on the primary (continuous archiving)
wal_level = replica
archive_mode = on
archive_command = 'test ! -f /backup/wal/%f && cp %p /backup/wal/%f'   # in real life: a tool that writes to object storage
archive_timeout = 60          # force a segment switch at least every 60 s, so the RPO is bounded

# take a base backup (as a user with the REPLICATION privilege)
pg_basebackup -D /backup/base/2026-11-13 -Ft -z -P

# restore to a point in time: restore the base backup into an empty data directory, then in postgresql.conf
restore_command = 'cp /backup/wal/%f %p'
recovery_target_time = '2026-11-13 09:00:00+05:30'
recovery_target_action = 'promote'
# and create an empty file named recovery.signal in the data directory, then start the server
```

In the model, `wal_ship_every_s` plays the part of `archive_timeout`, the base backup is `pg_basebackup`, and `restore --to` is `recovery_target_time`. Managed database services offer the same ideas as settings (automated backups, a retention period and "restore to a point in time"; names differ by provider).

## 8. Hands-on lab

**Lab C16-LAB22: Timed backup and restore against RTO and RPO targets** (about 150 minutes, `full` automation, free, no cloud account).

Deviation from the syllabus, stated honestly: the syllabus describes PostgreSQL dumps and WAL archiving to a local object store. This version models those ideas with `files/drlab.py` (a SQLite database, a JSON-lines change log shipped to a folder that stands for the bucket, and a replica that applies every change at once). It teaches the logic and the RTO/RPO arithmetic, not PostgreSQL commands; restore speeds are not PostgreSQL speeds. It needs only Bash and Python 3.9 or newer.

You will:

1. Write a business impact analysis `bia.csv` for six Brewbase services, with tiers, RTO and RPO and a reason in business terms.
2. Set `targets.json` for the orders database from your BIA.
3. Run the volume-loss disaster with the starter schedule, see the RPO miss, and tune `schedule.json` until the measured RPO meets your target.
4. Give honest estimates for detect, decide, provision and validate in `runbook.json`; the checker adds the extrapolated restore and compares the estimated RTO with your target.
5. Run the bad-delete scenario and prove that a point-in-time restore recovers what the replica lost.
6. Choose the cheapest strategy for three business scenarios in `strategies.csv`.
7. Write `runbook.md` with Trigger, Steps, Measured results and Gaps.

`bash check.sh` fails at the start and passes when everything is consistent. I ran `setup.sh`, `solution.sh`, `check.sh` and `cleanup.sh` on Windows (Git Bash, CPython 3.13); I have not run them on Ubuntu 24.04. Full instructions, expected output, troubleshooting and cleanup are in `labs/LAB22_Timed_Backup_And_Restore_Against_RTO_And_RPO_Targets/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Treating a replica as a backup | It looks like a second copy | Keep point-in-time backups too; remember that deletes and corruption replicate |
| Never restoring a backup | The job says "success" | Restore on a schedule into a scratch environment and compare row counts; alert on failure |
| An RTO that counts only the restore | The human steps are forgotten | Budget detect, decide, provision, restore, validate and switch separately |
| One RTO and RPO for every service | It is simpler | Tier the services from a business impact analysis; pay for speed only where it earns its cost |
| Backups in the same account and region as production | It is the default and the cheapest | A second region (for site loss) and a separate account with write-only, immutable storage (for malice) |
| The backup job can delete its own backups | One broad role is easy | Give the job write-only permission; deletion only by retention policy |
| Encryption keys stored only with the data | Convenient | Keep the recovery keys and credentials elsewhere, tested, and known to two people |
| Log shipping interval chosen by habit | "Every hour" sounds normal | The interval is the RPO: choose it from the target, then measure |
| A pilot light or standby never started | It costs nothing to ignore | Drill it regularly; parts that are off drift (images deleted, instance types gone) |
| Restoring to a time after the damage | The time of the mistake is not known | Keep audit logs; look for the first bad change, then restore to just before it |
| Treating a lab or test number as production truth | One timing on one machine | Repeat the test, use ranges, and say which parts were assumed |

**Reading a failed lab check.** If `check.sh` reports a measured RPO over target, look at `wal_ship_every_s` first. If the estimated RTO is over target, look at your four estimates before the data restore: they are usually the larger part. If the point-in-time restore is missing orders, check that your restore time is before the time in `audit.log`.

## 10. Best practices

- **Let the business choose RTO and RPO** from a business impact analysis, per service and tier, and write down who agreed.
- **Pick the cheapest strategy that meets each target**, not the strongest one for everything.
- **Keep point-in-time backups and a shipped change log** in addition to replicas, in another region and ideally another account.
- **Make at least one copy immutable** (object lock, retention policy or equivalent) and give the backup job write-only access.
- **Follow 3-2-1** as a minimum: three copies, two kinds of storage, one elsewhere.
- **Keep recovery credentials, keys and runbooks outside the thing being recovered.**
- **Restore on a schedule** (at least quarterly, better automatically), time it, and compare with the targets.
- **Write the runbook for the person on call at night**, numbered, with owners and the signs that a step worked.
- **Measure, don't assume:** report measured RTO and RPO and the gap to target after every test.
- **Know the bill:** storage, retention, cross-region transfer and retrieval fees belong in the DR plan (C16-L24).

## 11. Knowledge check

Answers are in `exercises/L22_answers.md`.

1. **Multiple choice.** Brewbase's database is replicated to a standby in another zone. An engineer runs a `DELETE` without a `WHERE` clause. What recovers the data? (a) The standby, by promoting it. (b) A point-in-time restore from a base backup and shipped log, to just before the statement. (c) Restarting the primary. (d) Nothing, the data is lost.
2. **Calculation.** The log is shipped every 5 minutes and the volume is lost just before the next shipment. What is the worst-case RPO, and how many orders are lost at 2 orders per second?
3. **Calculation.** A 200 GB database is restored from object storage at 100 MB/s. How long does the data transfer take, in minutes? (Use 1 GB = 1,000 MB.) Is that the whole RTO?
4. **Conceptual.** Explain the difference between RTO and RPO in two sentences, and say which one a longer log shipping interval worsens.
5. **Scenario.** Match each service to a strategy and justify it: (a) the order-taking path, RTO 30 minutes and RPO 5 minutes; (b) a manager's reporting dashboard, RTO 24 hours and RPO 24 hours; (c) a loyalty ledger, RTO 4 hours and RPO 15 minutes. Use the lab rubric (backup-and-restore 240 and 60, pilot light 60 and 15, warm standby 15 and 5, active-active 1 and 0 minutes).
6. **Conceptual.** Why is replication not a backup? Give two failures a replica does not protect against.
7. **Scenario.** An attacker with all of production's credentials deleted the database, its snapshots and the backup bucket in the same account. Name three controls that would have left a clean backup behind.
8. **Practical.** Your restore test of a 50 GB database took 12 minutes. The business wants a 60-minute RTO. List the parts of the RTO besides the restore, give a plausible minute estimate for each, and say whether the 60 minutes is met.
9. **Scenario.** The audit log shows the bad change at 09:00:00. Which time do you choose for the restore target and why? What happens if you choose 09:05?

## 12. Practical assignment

**Assignment: the backup bill, the ransomware tabletop and a schedule defence.**

Brewbase's orders database is 50 GB and produces 5 GB of change log a day. Backups are kept 30 days. The invented prices are: storage 0.02 per GB-month in the primary region and 0.025 in the recovery region, and 0.02 per GB for transfer between regions. Assume a full 50 GB base backup is taken and copied every day, the log is copied daily, and each daily base backup is kept 30 days (no incrementals, no compression).

1. Compute the stored volume and the monthly cost of (a) keeping backups only in the primary region and (b) keeping them in the primary region **and** copying everything to the recovery region (storage in both, plus transfer). Show the arithmetic. State the ratio of (b) to (a).
2. Write a one-page **ransomware tabletop**: assume an attacker holds every credential that production has. For five backup copies you invent (for example: snapshot in the same account, bucket in the same account, versioned bucket in the same account, copy in a second region in the same account, copy in a second account with object lock and a write-only role), say whether each survives, and why. Then name the two changes that matter most.
3. Using the lab, test **three** schedules (choose them yourself) and record, for each, the measured RPO, the orders lost and the log records replayed. Choose one for Brewbase's orders database (RPO target 5 minutes) and defend it in three sentences, including what it costs in storage and replay.
4. State what your tabletop and your numbers **assume** that could be false.

**Acceptance criteria (testable):**

- The arithmetic in part 1 is shown and the totals are reproducible from the stated prices.
- The tabletop covers at least five copies and names an immutable, separate-account copy as the survivor, with the reason.
- The three lab schedules each have a measured RPO within 1 second of the shipping interval and a record count; the chosen schedule meets the 5-minute target.
- The defence mentions both RPO (shipping) and replay (base backup) effects.
- At least one assumption is stated, and no provider claim appears without "check the current documentation".

Hints are in `exercises/L22_hints.md`; the reference solution is in `exercises/L22_solution.md`.

## 13. Lesson summary

- High availability keeps a service running through component failures; disaster recovery restores it after losses that redundancy does not absorb: a lost region, deleted or corrupted data, malice, lost control.
- A business impact analysis turns "how important is this?" into money per hour and a tier; the business, not engineers, picks the targets.
- RTO is how long you can be down, RPO is how much data you can lose, and they are independent. RTO has many parts, and the human steps usually dominate.
- The four strategies (backup and restore, pilot light, warm standby, active-active) trade monthly cost for faster recovery and less data loss; choose the cheapest one that meets each target.
- A replica is not a backup: deletes and corruption replicate. Point-in-time recovery needs a base backup plus a shipped change log; the shipping interval sets the RPO and the base-backup interval sets the replay time.
- 3-2-1, versioning, a separate account and immutability keep a clean copy when an attacker holds production's credentials.
- Cross-region copies cost storage and transfer, and may be restricted by where data may live.
- A restore you have not timed is a hope. Write the runbook, drill it, and report measured RTO and RPO against the target.

## 14. Further learning

Optional. This lesson is complete without these.

- [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) (Amazon Web Services): the clearest published description of backup and restore, pilot light, warm standby and multi-site strategies; the ideas apply to any cloud.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the reliability pillar covers recovery objectives and testing recovery.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): disaster recovery planning guidance and reference architectures.
