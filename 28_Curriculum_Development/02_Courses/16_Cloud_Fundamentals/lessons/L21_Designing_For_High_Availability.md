---
id: C16-L21
course: C16
module: C16-M6
title: Designing for high availability
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C16-L20, C16-L14]
environment: local
cost: "Free"
tools: ["Bash (Linux, macOS, or Git Bash on Windows) and curl", "Python 3.9 or newer (standard library only; recorded with CPython 3.13.17)", "A Mermaid-capable Markdown viewer (optional, for the diagram)"]
diagrams: [C16-D16]
labs: [C16-LAB21]
browser: {runtime: simulation, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Designing for high availability

## 1. Lesson introduction

Brewbase now runs on a single virtual machine in one availability zone. It works, and on most days nobody thinks about it. Then one Saturday at 08:40, when the morning queue is longest in every shop, the zone has a power problem. The VM, the database on it and the load balancer's only backend all disappear together. Orders stop for 50 minutes. The owner asks a fair question: "Could we have kept taking orders?"

The honest answer is: yes, but not by buying a bigger machine. A bigger machine fails in exactly the same way. Keeping a service up when parts of it fail is a different discipline, called **high availability** (HA): you assume that every component will fail sooner or later, and you arrange the system so that one failure does not become an outage. The tools are simple to name (copies in more than one place, health checks that notice a failure, a way to switch over) and hard to get right (the copies must really be independent, the switch must be tested, and the data must come along).

In this lesson you learn to put numbers on availability, so that "highly available" means something you can calculate and check. You find the **single points of failure** in Brewbase and remove them across two zones. You learn why some designs recover by themselves in seconds while others wait for a human. Then, in the lab, you build two small "zones" on your own machine, kill one while orders are flowing, promote the database replica in the other, and measure what customers would have seen.

**The problem this lesson solves:** a design with one copy of anything important turns every hardware fault, bad day in a data centre or botched deployment into a full outage; you need a method to find those weak points, remove them, and prove the result with a failure you caused on purpose.

## 2. Prerequisites

- C16-L20: you know what a load balancer does, how a health check removes a backend, and why stateless application servers scale out easily.
- C16-L14: you know what a primary and a replica are, that replication can be synchronous or asynchronous, and what a failover is.
- C16-L03: regions, availability zones and the idea that zones fail independently (mostly).
- Basic Bash and the ability to read JSON. Python is used only for arithmetic and for the lab's helper programs.

**Self-check.** Try these before reading on.

1. Why can a load balancer not make a single database highly available? (Answer: it spreads requests across copies of a stateless tier; a database holds the one authoritative copy of the data, so it needs replication and a promotion step.)
2. What is the difference between asynchronous and synchronous replication in one sentence each? (Answer: asynchronous acknowledges a write before the replica has it, so a failure can lose the latest writes; synchronous waits for the replica, so nothing acknowledged is lost, at the price of latency and of blocking if the replica is unreachable.)
3. What does an availability zone give you that a second VM in the same zone does not? (Answer: separate power, cooling and often network, so a fault in one zone is less likely to hit the other; a second VM in the same zone shares those.)

## 3. Learning objectives

After this lesson you will be able to:

1. Calculate the availability of serial and parallel components and translate nines into allowed downtime.
2. Identify single points of failure in an architecture and remove them across zones.
3. Demonstrate a zone failure on a two-zone local Brewbase deployment and explain the observed behaviour.
4. Explain static stability and graceful degradation with a Brewbase example.

**How you will know:** you can take a drawing of a system, list its single points of failure, calculate its availability before and after your changes, run the failure and show the measured outage next to the target you set.

## 4. Conceptual explanation

### 4.1 Availability is a ratio, and "nines" are a shorthand

**Availability** is the fraction of time a service does its job. If Brewbase can take orders for 43,757 minutes of a 43,800-minute month, its availability is 43,757 / 43,800 = 0.99902, or 99.902 percent. Engineers speak of "nines": three nines is 99.9 percent, four nines is 99.99 percent. Each extra nine divides the allowed downtime by ten.

A month of 730 hours is 43,800 minutes, which is the figure this course uses. The arithmetic is `downtime = (1 - availability) x period`.

| Availability | Allowed downtime per 730-hour month | Per year (8,760 hours) |
|---|---|---|
| 99% (two nines) | 7.3 hours (438 minutes) | 87.6 hours |
| 99.9% (three nines) | 43.8 minutes | 8.76 hours |
| 99.95% | 21.9 minutes | 4.38 hours |
| 99.99% (four nines) | 4.38 minutes | 52.6 minutes |
| 99.999% (five nines) | 26.3 seconds | 5.26 minutes |

Two points matter more than the table. First, a number without a definition is worthless: *what counts as down?* For Brewbase it is "a customer cannot place an order", measured at the load balancer, not "the VM answers a ping". Second, each nine costs much more than the one before. Going from 99.9 to 99.99 percent means that a single human response to an alarm (a pager wakes someone, they log in, they decide) already uses the whole monthly budget. Five nines almost always needs automatic recovery and a design in which no failure is ever noticed by a customer.

### 4.2 Components in a chain: serial availability

A customer order passes through several components, and it succeeds only if all of them work at that moment. Components that must all work are in **series**, and their availabilities **multiply**.

Suppose Brewbase's request path has a load balancer at 99.99 percent, one application instance at 99.5 percent and one database at 99.9 percent. These figures are **exercise assumptions**, not provider promises. Then:

```text
A = 0.9999 x 0.995 x 0.999 = 0.993906   (99.39 percent)
downtime = (1 - 0.993906) x 43,800 = 266.9 minutes per month
```

Notice that the result is lower than the weakest part. A chain is always worse than its worst link, and the more links, the worse it gets: five services at 99.9 percent each in a row give 0.999^5 = 0.995010, which is 218.6 minutes of downtime a month, five times the budget of any one of them. This is why a long chain of microservices, each "three nines", is not three nines.

### 4.3 Copies in parallel: redundancy

If you run two independent copies and the service works when **at least one** copy works, the copies are in **parallel**. The system fails only if all copies fail at once. For `n` independent copies of a component with availability `a`:

```text
A_parallel = 1 - (1 - a)^n
```

Two application instances at 99.5 percent each fail together with probability 0.005 x 0.005 = 0.000025, so the pair is 99.9975 percent available. The 0.5 percent weak point nearly disappears. Apply this to the whole path (load balancer once, two application instances, a database with a standby), and the design of the lab is:

```text
A = 0.9999 x (1 - 0.005^2) x (1 - 0.001^2) = 0.999874   (99.987 percent)
downtime = 5.5 minutes per month
```

Compare the three stages of Brewbase:

| Design | Availability | Downtime per 730-hour month |
|---|---|---|
| One zone, one of everything | 0.993906 | 266.9 minutes |
| Two zones, application doubled, **one** database | 0.998875 | 49.3 minutes |
| Two zones, application doubled, database with a standby | 0.999874 | 5.5 minutes |

The middle row is the lesson: doubling the application tier left the database as the dominant weakness, because the weakest series component decides the result. Always redundantise the weakest link first.

**What the formula assumes, and what it hides.** The parallel formula assumes the copies fail *independently*, and that failover from one to the other is instantaneous and perfect. Neither is true in practice. Two copies in one zone share a power feed, so one event takes both. Two copies running the same release share the same bug, so one bad deployment takes both. A standby that is promoted by a human takes minutes, not zero. Treat the calculated number as a ceiling that a real design can only approach, and spend your effort on the assumptions: put copies in different zones, deploy to one zone at a time, and automate the promotion or measure how long it takes.

The measured figure for Brewbase's two-zone lab appears in section 7 and is not 99.987 percent: the standby in the lab is promoted by a script after a short delay, and the measured outage is the honest version of the formula's "perfect failover".

### 4.4 Failure domains: what fails together

A **failure domain** is a set of things that can fail together because they share something. Naming the domains is the heart of HA design, because redundancy only helps if the copies sit in *different* domains.

| Failure domain | What can fail together | Typical protection |
|---|---|---|
| Process | One program crashes or hangs | Restart policy, several processes, health checks |
| Instance (VM) | The VM, its disk, its host hardware | Several instances behind a load balancer, replacement from an image |
| Availability zone | Power, cooling, network of one data-centre group | Copies in two or more zones |
| Region | A natural disaster, a regional network or control-plane problem | A second region (disaster recovery, C16-L22) |
| Provider | An account suspension, a global service outage, a billing or identity failure | A second provider (rarely worth it; discussed in C20) |
| Change | A bad release, a bad configuration, a deleted resource: it follows your deployment, not your geography | Staged rollouts, one zone at a time, fast rollback |

The last row is the one beginners forget. Many large outages are caused not by hardware but by a change pushed to every copy at once. Two zones do not help against a bug you deployed to both. High availability and safe deployment are one subject.

### 4.5 Single points of failure in Brewbase

A **single point of failure** (SPOF) is a component whose failure alone stops the service. To find them, walk the path of one order and ask of every component: "what if only this disappears?"

| Component on the order path | One copy today | Removed by |
|---|---|---|
| DNS | Managed DNS is usually already spread over many sites | Use the managed service; keep the TTL sensible |
| Load balancer | A managed regional load balancer can span zones | Configure it with subnets in two zones |
| `orders-api` | One VM | Two instances, one per zone, behind the load balancer |
| `inventory-api` | One VM | Two instances; and a fallback when it is unavailable (section 4.7) |
| PostgreSQL primary | One VM | A replica in the second zone and a promotion procedure (or a managed multi-zone database) |
| Cache | One node | A cache is rebuildable: let the application run without it, more slowly |
| NAT gateway or other outbound path | One per network | One per zone, so zone B does not depend on zone A for outbound traffic |
| The person who knows how to fail over | One engineer | A runbook, practised |

The last row is not a joke. A procedure that exists only in one person's head is a single point of failure with a holiday schedule.

### 4.6 Redundancy across zones: load balancer, health checks, data

The standard HA pattern for a web application has three parts.

1. **A load balancer that spans zones**, so that clients have one address no matter which zone is alive.
2. **Application instances in at least two zones**, each able to serve any request alone, which is why the application tier is kept stateless (C16-L20): a request can go to any instance.
3. **A health check** that decides which instances receive traffic. This is the only part of the system that *notices* the failure, so its design decides the outage length. The time to detect a failed instance is `probe interval x consecutive failures needed`. A 30-second interval with 3 failures needed means 90 seconds of failed requests before anything happens; 0.5 seconds with 3 failures means 1.5 seconds. Faster is not free (more probe traffic, more false alarms on a brief hiccup), so you choose.

The health check must test the right thing. A **liveness** check ("the process is running") says nothing about whether the instance can serve; a **readiness** check ("this instance can do its job now", for example it can reach its database) is the right input to a load balancer. C16-L23 shows what happens when this is wrong.

**Data is the hard part.** Stateless copies are easy: start another. A database is the one authoritative copy of the orders, so it needs a **replica** in the other zone that receives every change. If the primary's zone fails, you **promote** the replica, which means "stop following, accept writes", and then point the application at it. Two things decide how that feels:

- **Asynchronous replication** acknowledges a write when the primary has it; the replica follows a moment later (the **replication lag**). After a failure, writes that were acknowledged but not yet replicated are *lost*. The lag is therefore the data-loss window (the RPO, C16-L22).
- **Synchronous replication** acknowledges only after the replica has the write, so nothing acknowledged is lost, but every write waits for the other zone, and if the replica is down the primary may block writes unless you relax the setting.

Managed database services typically offer a "multi-zone" or "high availability" option that provides the standby, replication and promotion for you (names and the exact consistency behaviour differ by provider and edition; check the current documentation of the one you use). In PostgreSQL itself the building blocks are streaming replication, the `synchronous_commit` and `synchronous_standby_names` settings, and promotion by `pg_ctl promote` or the SQL function `pg_promote()`. These are illustrations: they are not run in this lab, whose database is a small stand-in.

**Caches and queues** follow the same logic with a different loss tolerance. A cache can be lost and rebuilt, so run one per zone or accept a cold start. A queue holds work that must not be lost, so use a managed multi-zone queue or replicate it like a database.

### 4.7 Static stability and graceful degradation

There are two ways to survive a failure.

**Reactive recovery** means the system notices a failure and then *creates* what is missing: start a new instance, restore a database, add capacity. It is cheaper, because you pay only for what runs, but it needs the control plane (the provider's API and your automation) to work at the worst possible moment, and it takes time. If everyone in a region reacts to the same zone failure by asking for new capacity at once, the capacity may not be there.

**Static stability** means the system already has the capacity it needs to survive the failure *before* it happens, so it needs no new resources and no control-plane calls to keep serving. In Brewbase's two-zone design, each zone is sized so that one zone alone can carry the whole peak load. When zone A dies, nothing has to be created: the load balancer simply stops using zone A. The cost is that you pay for roughly twice the capacity you use on a normal day (with three zones, 50 percent extra). That is the price of not depending on a rescue.

**Graceful degradation** is the complementary idea: when a part fails, the service gets *less* capable, not *dead*. Brewbase examples:

- `inventory-api` is down. Instead of rejecting every order, `orders-api` accepts the order and marks the stock reservation "pending", to be confirmed when inventory returns. Shops can still sell; a rare oversell is cheaper than no sales.
- The menu comes from `web` or `inventory-api`. If it is unreachable, serve the last good copy from a cache, with a banner "prices as of 07:30".
- The recommendation widget or the loyalty-points display fails. Hide it, log the error, and keep the checkout working.

The test of a graceful design is a question to ask about every dependency: "If this is down for an hour, what do customers lose, and is that worse than what they would lose if we returned an error for everything?" Each answer is a decision the business should make on purpose, not a surprise found in an outage.

### 4.8 Provider SLAs and what they actually compensate

Cloud providers publish **service level agreements** (SLAs) with an availability percentage per service. The exact figures, conditions and definitions differ by provider, service and configuration, so read the current SLA page of each service you rely on. Three things are worth understanding:

1. **An SLA is a financial promise, not a technical guarantee.** If the provider misses it, the usual remedy is a **service credit**: a share of that service's monthly charge. It is not compensation for your lost orders, and it is usually not automatic: you typically file a claim with evidence within a stated period.
2. **The definitions are narrow.** "Downtime" is usually defined as the provider's own measurement of that one service, with exclusions (scheduled maintenance, your misconfiguration, problems outside the service). A zone event that makes your *application* unusable may not count as downtime for the SLA.
3. **The SLA often assumes you used the redundant configuration.** A multi-zone SLA applies when your instances really are in several zones; single-instance SLAs are typically lower.

Use SLAs as *inputs* to your own availability calculation (they are better than guesses), and set your own target from the business, not from the provider's page. A provider promising 99.99 percent for each of five services in your chain still leaves your whole chain below 99.99.

## 5. Architecture and working principles

### 5.1 Brewbase across two zones

Here is the design you build in the lab, and the one that C16-L27 extends into the capstone.

```mermaid
%% C16-D16 Brewbase across two availability zones
%% Used in: C16-L21. Alt text: Customers reach a single load balancer that health-checks and spreads traffic over an orders-api instance in zone A and one in zone B; both talk to the PostgreSQL primary in zone A, which replicates to a replica in zone B; when zone A fails the load balancer stops sending traffic to it, the replica in zone B is promoted and orders-api in zone B continues to serve, with a note that orders written but not yet replicated are the data at risk.
flowchart TB
    C((Customers)) --> LB["Load balancer<br/>probes /readyz every 0.5 s<br/>3 failures = out of rotation"]
    subgraph ZA["Zone A"]
        APIA["orders-api A"]
        DBA[("PostgreSQL primary")]
    end
    subgraph ZB["Zone B"]
        APIB["orders-api B"]
        DBB[("PostgreSQL replica")]
    end
    LB -->|"health-checked"| APIA
    LB -->|"health-checked"| APIB
    APIA --> DBA
    APIB --> DBA
    DBA -. "asynchronous replication<br/>(lag = data at risk)" .-> DBB
    FAIL{{"Zone A fails"}} -.-> ZA
    FAIL --> P["1. LB removes A<br/>2. Promote replica<br/>3. Point orders-api at it"]
    P --> DBB
    P --> APIB
```

*Figure C16-D16. Brewbase across two availability zones, and what happens when zone A fails.*

1. **One entry point.** Customers talk only to the load balancer; they neither know nor care which zone answers.
2. **Two health-checked application instances**, one per zone. The load balancer probes `/readyz` and keeps only ready instances in rotation.
3. **One primary database**, in zone A, written to by both instances. Writes from zone B cross the zone boundary (a small latency and, in real clouds, a small cross-zone data charge, C16-L24).
4. **An asynchronous replica** in zone B, following the primary with a short lag.
5. **When zone A fails**, three things must happen in order: the load balancer notices and stops sending traffic to zone A; the replica is promoted to primary; the application is pointed at the new primary. Only then can zone B serve orders. In the lab you do step 2 and 3 with a script after a delay you choose; in a managed database it is automatic.
6. **Data at risk** is whatever the primary acknowledged but had not yet shipped to the replica when it died.

*Alt text:* Customers reach a single load balancer that health-checks and spreads traffic over an orders-api instance in each of two zones. Both instances use the primary database in zone A, which replicates asynchronously to a replica in zone B. When zone A fails, the load balancer drops it, the replica is promoted, and zone B serves alone.

### 5.2 Why the sequence matters: detection, decision, switch

An outage during a failover has three parts, and each is a number you can reduce.

| Part | What happens | What sets its length | Brewbase lab setting |
|---|---|---|---|
| **Detection** | A health check fails often enough to be believed | probe interval x failures needed | 0.5 s x 3 = 1.5 s |
| **Decision** | Something decides to promote the replica (a person, or automation that is sure the primary is gone, not just slow) | Alert delay, human response time, or automatic timeout | 5 s (adjustable in the lab) |
| **Switch** | The replica is promoted and clients reconnect to it | Promotion time, DNS or endpoint change, connection retry | under 1 s in the model; seconds to minutes with real systems |

The decision is the dangerous part. If automation promotes the replica when the primary is merely slow, you can end up with two primaries accepting writes (a "split brain"), and the data diverges. That is why a person is often kept in the loop for database promotion in simple designs, and why managed services use leases and fencing (making sure the old primary can no longer write) before promoting. The lab shows the cost of a slower decision: you will run it with a 5-second and a 20-second decision time and compare.

### 5.3 What each design survives

| Failure | One zone, one of everything | Two zones, no standby | Two zones with standby |
|---|---|---|---|
| One application process crashes | Down until restarted | Other instance serves | Other instance serves |
| One VM dies | Down | Other instance serves | Other instance serves |
| The database VM dies | Down | Down (single database) | Brief outage, then replica promoted |
| Zone A fails | Down | Down if the database was in A | Outage of seconds to minutes, then up |
| Region fails | Down | Down | Down (needs C16-L22) |
| A bad release to every instance | Down | Down | Down (needs staged rollout) |

Read the table as a list of what each added cost buys. Two zones with a standby is the first design that survives the loss of a zone; none of the three survives a regional failure or a bad release, which is why those have their own lessons and controls.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

**A single database that undid a two-zone design.** A team spreads its web servers across two zones and proudly reports "highly available". The database stays on one machine in zone A. A zone A fault takes it down, and both web tiers return errors. The availability calculation would have shown it in a minute: the database, at 99.9 percent, was the weakest series component, and the web redundancy only improved a link that was not the weakest. The fix was a replica in zone B and a rehearsed promotion.

**A health check that checked the wrong thing.** A load balancer probes the home page. During a database outage the home page still loads from a cache, so every instance stays "healthy" while every order fails. Customers see a working menu and an error at checkout. Switching to a readiness endpoint that checks the database fixes it, and C16-L23 is built around exactly this class of fault.

**The capacity that was not there.** A team relies on reactive recovery: when a zone fails, automation launches replacement instances in the surviving zone. During a large zone event, many customers of the same provider ask for the same capacity at the same time, and some requests are delayed or refused. The team that pre-provisioned half its fleet in each zone, so that either half could carry the load alone, simply kept serving. That is static stability.

**A degradation decision made in advance.** A food-delivery service decides, in a design review rather than in an incident, that when its stock service is slow for more than 300 ms it will accept orders and reconcile stock later, and that when its payment provider is down it will queue card orders for up to 20 minutes and tell the customer. When the stock service fails, the incident is a Slack message, not a headline.

**An SLA read too late.** A company discovers after an outage that the provider's SLA credit for the month was a small fraction of one service's bill, claimed within a deadline it missed, and that the outage's cause (a misconfigured route table of its own) was excluded anyway. The SLA was never an insurance policy for its business.

## 7. Technical demonstration

The commands below work on Linux, macOS and Git Bash on Windows with Python 3.9 or newer. All outputs shown were produced by running the code on the author's machine (Windows, Git Bash, CPython 3.13); your timings in part 3 will differ a little.

### 7.1 Do the availability arithmetic in code

Save this as `avail.py`. It is the whole of section 4 in 25 lines.

```python
"""Availability arithmetic for Brewbase (Python 3.9+, standard library only)."""
MONTH_MIN = 730 * 60            # a 730-hour month in minutes

def serial(*a):
    p = 1.0
    for x in a:
        p *= x
    return p

def parallel(a, n=2):
    return 1 - (1 - a) ** n

def downtime_min(avail):
    return (1 - avail) * MONTH_MIN

print("nines -> allowed downtime")
for label, a in (("99%", .99), ("99.9%", .999), ("99.95%", .9995), ("99.99%", .9999), ("99.999%", .99999)):
    m = downtime_min(a)
    print(f"{label:8} {m:9.2f} min/month  {m*12/60:8.2f} h/year" if m >= 1 else f"{label:8} {m*60:9.1f} s/month")

lb, api, db = 0.9999, 0.995, 0.999
one = serial(lb, api, db)
two_manual = serial(lb, parallel(api), db)
two_standby = serial(lb, parallel(api), parallel(db))
print()
for name, a in (("one zone", one), ("two zones, single database", two_manual), ("two zones, database with standby", two_standby)):
    print(f"{name:34} {a:.6f}  {downtime_min(a):7.2f} min/month")
print()
print("five services in a row at 99.9% each:", f"{serial(*[0.999]*5):.6f}", f"{downtime_min(serial(*[0.999]*5)):.1f} min/month")
```

```bash
python3 avail.py        # on Windows Git Bash use: python avail.py
```

```text
nines -> allowed downtime
99%         438.00 min/month     87.60 h/year
99.9%        43.80 min/month      8.76 h/year
99.95%       21.90 min/month      4.38 h/year
99.99%        4.38 min/month      0.88 h/year
99.999%       26.3 s/month

one zone                           0.993906   266.93 min/month
two zones, single database         0.998875    49.27 min/month
two zones, database with standby   0.999874     5.52 min/month

five services in a row at 99.9% each: 0.995010 218.6 min/month
```

Read it with the table in section 4.3 beside you: the middle design is the lesson (the single database still costs 49 minutes a month), and the last line is the reminder that chains erode availability. (The per-year column for 99.99 percent shows 0.88 hours, which is the 52.6 minutes of the table.)

### 7.2 Look at the running two-zone system

After `bash setup.sh` of the lab (section 8), these commands show the design from section 5 running as small local programs:

```bash
curl -s localhost:18000/lb/status
curl -s -X POST -d '{"item":"latte"}' localhost:18000/orders; echo
curl -s localhost:18101/status; curl -s localhost:18102/status
```

```text
{"backends": {"api-a": {"zone": "A", "healthy": true, ...}, "api-b": {"zone": "B", "healthy": true, ...}}, "window_s": 5, ...}
{"id": "0c3e5d8a91", "status": "CONFIRMED"}
{"role": "primary", "count": 1, "lag_s": 0.3}
{"role": "replica", "count": 1, "lag_s": 0.0}
```

(The order id is random and the other fields are shortened here.) Both zones are in rotation, the order was accepted, and the database in zone A is the primary with a replica in zone B.

### 7.3 Kill a zone while orders flow

`bash drill.sh` in the lab's working folder places 8 orders per second for 40 seconds, kills zone A at 8 seconds, waits for your decision time, then promotes the replica. This is the output from a run with a 5-second decision time:

```text
drill: 40 s at 8 orders/s; zone A dies at t=8 s; promotion after 5 s
t=8s   KILL zone A (api-a, db-a)
t=13s  promote db-b
promoted db-b; cluster.json now points at http://127.0.0.1:18102
acknowledged orders: 237   lost at failover (replication lag): 2
load result: {"total": 320, "failed": 91, "stale_reads": 0, "failed_pct": 28.44, "first_bad_s": 8, "last_bad_s": 19, "outage_window_s": 12}
```

How to read it:

- **Outage window 12 seconds, 28 percent of requests failed.** From t=8 s to t=19 s something failed in every second. The load balancer detected the loss in about 1.5 seconds, but the surviving `api-b` also reports "not ready" because its database (the primary) is gone, so the load balancer had no healthy backend until the promotion at t=13 s plus two good probes. The total is detection plus decision plus switch (section 5.2), with the decision time the dominant part.
- **Orders lost: 2 of 237 acknowledged.** The replica was 0.3 seconds behind. At 8 orders per second that is about 2 to 3 orders in flight, which matches. This is asynchronous replication's data-loss window, measured.
- **Static stability showed:** nobody had to create an instance. `api-b` was already running and sized to carry the load.

The same drill with a decision time of 20 seconds (`PROMOTE_AFTER=20 bash drill.sh`), run on the same machine:

```text
load result: {"total": 320, "failed": 194, "stale_reads": 0, "failed_pct": 60.62, "first_bad_s": 8, "last_bad_s": 32, "outage_window_s": 25}
```

The outage grew from 12 to 25 seconds, and the failed share from 28 to 61 percent. The kill, the health check and the replication were unchanged; only the time a human (or an automation) took to decide changed. This is why "automatic promotion with safe fencing" is the usual goal for databases that must stay highly available.

**Compare with the formula.** The formula said 99.987 percent for this design, about 5.5 minutes a month. One zone failure with a 5-second decision time costs 12 seconds of outage in this model. If zones failed once a month, that would use 12 s of a 5.5-minute budget; the real budget is consumed by slower decisions, real promotion times (minutes in many setups) and failures the model does not include (a bad release, a regional event). The model is useful for reasoning, not for promising a number.

## 8. Hands-on lab

**Lab C16-LAB21: Lose a zone, keep taking orders** (about 135 minutes, `full` automation, free, no cloud account). The lab runs on your own machine.

Deviation from the syllabus, stated honestly: the syllabus describes two Compose projects. This version uses standard-library Python stand-ins (`files/minicloud.py`): small local processes that model the Brewbase `orders-api`, a database with a primary and a lagging replica, a health-checking load balancer and a load generator. Killing a process models a zone failure; it does not model a real data-centre fault. It needs only Bash, curl and Python 3.9 or newer.

You will:

1. Calculate the availability of a one-zone and a two-zone design from given component figures and write it to `availability.json`.
2. Start the stack and inspect both zones.
3. Set your own outage and failed-request targets in `targets.json` **before** measuring.
4. Run the drill (`bash drill.sh`): kill zone A at 8 seconds under load, promote the replica, record the failed percentage, the outage window and the orders lost.
5. Repeat with a slower decision (`PROMOTE_AFTER=20`) and compare.
6. Explain what you observed in `explanation.txt`.

`bash check.sh` recomputes your availability numbers, compares the measured outage with your target, and confirms that zone B serves and its database is the primary. Instructions, expected output, troubleshooting and cleanup are in `labs/LAB21_Lose_A_Zone_Keep_Taking_Orders/README.md`. I ran `setup.sh`, `solution.sh`, `check.sh` and `cleanup.sh` for this lab on Windows (Git Bash, CPython 3.13); I have not run them on Ubuntu 24.04.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Calling a design "highly available" because it has two web servers | The database or another series component is still single | Walk the order path and mark every single copy; calculate before and after |
| Putting both copies in the same zone | The cheapest placement is the default | Spread across at least two zones; verify with the provider's console, not your memory |
| Treating the calculated availability as a promise | The formula assumes independence and instant failover | Treat it as a ceiling; measure a real failover |
| A health check on the home page or a TCP port | It proves the process is up, not that it can serve | Probe a readiness endpoint that checks what an order needs |
| A health check with a long interval and a high failure count | Detection takes minutes | Compute interval x failures and write the result next to the setting |
| Promoting a replica without making sure the old primary stopped | The old primary may still accept writes (split brain) | Fence the old primary first, or use a managed service that does |
| Never testing the failover | It works on paper | Run the failure on purpose, in a test environment first, and keep the evidence |
| Sizing each zone for half the load | A zone failure then overloads the survivor | Size each zone to carry the peak alone (static stability), or accept and document the degradation |
| Same release to every zone at once | A bad change is a failure domain of its own | Roll out one zone at a time with a way back |
| Ignoring replication lag in the data-loss estimate | It is invisible until a failure | Measure the lag; say it out loud as the RPO |

**Reading a failed drill.** If `check.sh` says the measured outage is over your target, look at the three parts in section 5.2 in turn: did the load balancer take long to remove zone A (interval times failures), did the promotion start late (decision), or did clients keep using a dead address afterwards (switch)?

## 10. Best practices

- **Set the availability target from the business** (what an hour of downtime costs), then design to it. Do not pay for nines the business does not need.
- **Define "down" precisely** and measure it where the customer experiences it.
- **Remove single points of failure from the weakest component first.**
- **Spread copies across zones, and deploy to one zone at a time.**
- **Make every instance stateless**, and put state in managed or replicated stores.
- **Health-check for readiness, and compute detection time** (interval times failures) as part of every health-check review.
- **Prefer static stability for the critical path:** capacity that already exists beats capacity you hope to create during an incident.
- **Decide your degradation behaviour in advance** for each dependency, and test it.
- **Write down the data-loss window** of every replica and the person who owns the promotion decision.
- **Run failure drills regularly** (game days, C22) and treat a drill that finds a problem as a success.

## 11. Knowledge check

Answers are in `exercises/L21_answers.md`.

1. **Multiple choice.** A request passes through a load balancer (99.99 percent), an application server (99.9 percent) and a database (99.9 percent), each with one copy. What is the availability of the chain, to three decimals? (a) 0.999 (b) 0.998 (c) 0.9989 (d) 0.9999
2. **Calculation.** A service has an availability of 99.95 percent. How many minutes of downtime a 730-hour month does it allow? Give the arithmetic.
3. **Calculation.** Two independent application instances each have an availability of 99 percent, and the service works if at least one instance works. What is the availability of the pair, and what assumption makes the answer optimistic?
4. **Conceptual.** Name three failure domains that sit above "instance" and say what each is protected by. Then say why two instances in different zones do not protect you from a bad release.
5. **Scenario.** Brewbase has two `orders-api` instances in two zones behind a load balancer, and one PostgreSQL VM in zone A. Zone A fails. What do customers see, and which single change would remove the problem?
6. **Scenario.** A load balancer probes `/` on each instance every 30 seconds and removes an instance after 3 consecutive failures. How long can a failed instance receive traffic, at most, after it fails? What would you change, and what does the faster setting cost?
7. **Conceptual.** Explain the difference between static stability and reactive recovery. Give one cost and one risk of each.
8. **Scenario.** `inventory-api` is down for an hour in the afternoon. Describe one graceful-degradation behaviour for `orders-api` and one risk of it, and say who should accept the risk.
9. **Practical.** In the lab, the 5-second drill gave an outage window of 12 seconds and the 20-second drill 25 seconds. Which of the three parts of a failover (detection, decision, switch) changed, and what evidence in the output supports your answer?

## 12. Practical assignment

**Assignment: two zones or three? The capacity and availability trade-off.**

Brewbase's peak load is 80 requests per second. One `orders-api` instance handles 20 requests per second and costs 0.05 per hour (an invented price, so that you can compare designs). A month is 730 hours. Assume each zone is available 99.9 percent of the time, independently, and that an instance in a working zone works.

1. Write `ha_review.md` with a table of the single points of failure of the **current** one-zone, one-VM design (at least six components, including one that is a person or a process).
2. Statically stable designs: compute how many instances are needed **per zone** and in total so that the service can carry the peak after the loss of any one zone, for (a) two zones and (b) three zones. Show the arithmetic.
3. Compute the monthly instance cost of (a) and (b).
4. Compute the availability of the application tier of (a) and (b) from the zone figure (the tier works if the surviving zones can carry the peak), and the downtime in minutes per 730-hour month. Use a short Python script and include it.
5. Add the cost of one NAT gateway per zone at 0.045 per hour and say which design you recommend and why. State one assumption the numbers make that real systems violate.
6. Add two sentences on graceful degradation for `inventory-api` (what the shop sees and what you accept).

**Acceptance criteria (testable):**

- The SPOF table lists at least six components and for each says what removes it.
- The instance counts are shown with the arithmetic and are the smallest integers that satisfy the rule.
- Costs, availabilities and downtimes are computed by a script that runs and prints them; the numbers in the document match the script output.
- The recommendation names a trade-off and an assumption that could be false (for example independence of zones, or perfect failover).
- No claim about a real provider's SLA or price appears without "check the current documentation".

Hints are in `exercises/L21_hints.md`; the reference solution is in `exercises/L21_solution.md`.

## 13. Lesson summary

- Availability is the fraction of time the service does its job; each extra nine divides the allowed downtime by ten (99.9 percent is 43.8 minutes in a 730-hour month).
- Components in series multiply, so a chain is worse than its weakest link; copies in parallel give 1 minus (1 minus a) to the n, so redundancy fixes the weakest link first.
- The formulas assume independent failures and instant failover; real systems fall short of them, so measure a failover.
- A failure domain is whatever fails together: process, instance, zone, region, provider and, easily forgotten, a change you deploy.
- To find single points of failure, walk an order through every component and ask what happens if only this one disappears.
- The health check is the sensor of the system: its detection time is the probe interval times the failures needed, and it must probe readiness, not just liveness.
- Databases need a replica and a promotion; asynchronous replication loses the lag window, synchronous replication loses speed.
- Static stability means the capacity already exists when the failure comes; graceful degradation means a failure makes the service weaker, not dead.
- Provider SLAs give service credits, not your lost revenue, and use narrow definitions.
- The outage in a failover is detection plus decision plus switch; the decision is usually the long part.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the reliability pillar covers failure domains, failover and testing recovery.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): reliability guidance and design patterns for redundancy and health monitoring.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reference architectures for resilient and multi-zone workloads.
