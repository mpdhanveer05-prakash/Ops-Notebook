---
id: C16-L27
course: C16
module: C16-M7
title: Choosing a provider and the Brewbase capstone design
level: intermediate
type: mixed
estimated_minutes: 180
prerequisites: [C16-L26]
environment: local
cost: "Free"
tools: ["A text editor and a Mermaid-capable Markdown viewer (optional)", "Python 3.9 or newer for the lab checker and small helper scripts (recorded with CPython 3.13.17)", "Bash (Linux, macOS, or Git Bash on Windows)", "A web browser to read the current documentation of the providers you compare"]
diagrams: [C16-D19, C16-D20]
labs: [C16-LAB27]
deprecations: [DEP-68, DEP-12, DEP-18]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Choosing a provider and the Brewbase capstone design

## 1. Lesson introduction

Over twenty-six lessons you have taken Brewbase from a server in a back office to a design with a virtual network, identity and policies, monitoring, two zones, a disaster-recovery plan and a cost estimate. Along the way you used three providers' vocabulary without committing to any: a "virtual machine", a "private network", a "managed PostgreSQL database". Now two questions arrive together. The first is personal: "Which cloud should I learn first?" The second is the owner's: "Can you show me, on a few pages, what production Brewbase should look like?"

The two questions have the same shape. Both ask you to decide between options using criteria, to write the decision down, and to defend it. A choice of provider made by habit ("everyone uses it") or by fear ("what if I choose wrong?") is a bad decision even if it turns out well. A choice made against stated criteria (where you will work, what the employer already runs, which regions you need) can be defended, revisited and changed when the facts change.

This lesson has two halves. First you compare Amazon Web Services (AWS), Microsoft Azure and Google Cloud on services, regions, ecosystem, pricing model and job-market demand, learn the service names that map between them, and understand where lock-in matters. Second you apply everything in the course to produce the **Brewbase capstone**: a vendor-neutral architecture package covering the network, the identity model, the high-availability design with its availability calculation, the DR plan with RTO and RPO, the monitoring plan, a cost estimate and a review, plus a justified first-cloud choice. The package is the deliverable that C17 (AWS), C18 (Azure) and C19 (Google Cloud) later implement.

**The problem this lesson solves:** knowing the concepts is not the same as being able to choose and design with them; you need a method for choosing a provider that you can defend, and a complete architecture package that shows the concepts working together.

## 2. Prerequisites

- C16-L26: the well-architected review method, risk registers and architecture decision records. The capstone ends with a review that uses them.
- The whole of C16 in outline, in particular: shared responsibility (L02), regions and zones (L03), CIDR planning and the three-tier network (L06 to L10), identity and policies (L16 to L18), observability (L19), HA and DR (L21, L22), and cost (L24, L25).
- Bash and Python at a beginner level; the lab's checker is a Python program.

**Self-check.** Try these before reading on.

1. What does "stateful filtering" mean for a firewall rule on a request and its reply? (Answer: the reply to an allowed request is allowed automatically, so you write a rule for one direction only.)
2. What is the composite availability of two independent components in series with 99.9 percent each? (Answer: 0.999 x 0.999 = 0.998001.)
3. Name the four DR strategies from cheapest to most expensive. (Answer: backup and restore, pilot light, warm standby, multi-site active-active.)

## 3. Learning objectives

After this lesson you will be able to:

1. Compare AWS, Azure and Google Cloud on services, regions, ecosystem, pricing model and job-market demand.
2. Map Brewbase's building blocks to equivalent services in each provider.
3. Design a vendor-neutral architecture that takes Brewbase from one VM to a highly available, monitored, cost-controlled deployment.
4. Justify a first-cloud choice for a stated career goal and employer type.

**How you will know:** you can hand a reviewer a package of files that passes the course rubric (the lab's checker and a human review) and defend each decision in it; and you can write a short choice of first cloud that names your goal, your employer type, the trade-offs and what would change your mind.

## 4. Conceptual explanation

### 4.1 What a provider choice is, and what it is not

Choosing a provider is a decision about **where to start and where to run**, and the two are different decisions.

- **Where to start learning.** For a person, the first cloud is the one whose skills open the doors you want. Cloud concepts transfer: after one provider you can read the others' documentation in a fraction of the time, because a virtual network, an identity policy and a managed database mean the same thing under different names. The choice is reversible at the cost of relearning names and consoles, not concepts.
- **Where to run a workload.** For an organisation, the choice is about services needed, regions and compliance, existing contracts and licences, the skills of the team, and the cost of moving later. It is larger, slower to reverse, and often constrained by decisions made before you arrived.

What it is **not**: a permanent marriage, a purity test, or a decision to be made from headline prices or marketing pages. All three major providers are capable, global and mature; differences are real but mostly in ecosystem, specific services, pricing details and fit with what you already use.

### 4.2 Evaluation criteria

Use a short list of criteria, decide their weights *before* looking at the options, and write the reasons.

| Criterion | The question to ask | Where the evidence is |
|---|---|---|
| **Services** | Does it offer the building blocks this workload needs, and are they mature enough? | The provider's service catalogue and documentation; your own checklist (compute, network, managed database, object storage, identity, monitoring, containers) |
| **Regional presence** | Is there a region close to the customers and, where needed, inside the country the data must stay in? | The provider's current region list (including India for Brewbase) and its data-residency documentation |
| **Compliance and certifications** | Does it hold the attestations your customers or regulator require? | The provider's compliance pages; your auditor |
| **Support and community** | Can the team get help at 3 a.m., and are there answers online? | Support plan documents; size of community, documentation, training |
| **Existing licences and skills** | Does it fit what is already paid for and known (Windows Server and SQL Server licences, Microsoft 365 identities, Google Workspace, existing AWS skills)? | The organisation's contracts and staff |
| **Pricing model and cost** | How is it priced, what discounts exist, and what does a realistic estimate for *this* workload come to? | The provider's pricing pages and calculators (C16-L24); never a headline price |
| **Ecosystem and tooling** | Are the tools you use (Terraform, Kubernetes, CI/CD, monitoring) first-class there? | Documentation of those tools; hiring and training market |
| **Job-market demand** | For a person: do the roles you want ask for it? | Postings; the evidence in section 4.4 |

For the exercise, give each criterion a weight from 1 to 5, score each provider from 1 to 5 against it using evidence, and see whether the result matches your instinct. When it does not, the disagreement is the most useful part: it tells you which criterion you were silently weighting.

### 4.3 Comparing the three on the same footing

The three providers are described here by what they *are*, with details that change flagged for you to check in the current documentation. Nothing here is a ranking.

| Aspect | AWS | Azure | Google Cloud |
|---|---|---|---|
| **Position** | The longest-established of the three; the broadest service catalogue and community | Strongest fit with Microsoft environments (Windows Server, Microsoft 365, Entra ID, SQL Server licensing) | Strong in data, analytics, machine learning and Kubernetes (the platform where Kubernetes originated); networks designed around a global VPC model |
| **Compute naming** | EC2 | Virtual Machines | Compute Engine |
| **Network model** | VPC is regional; subnets are tied to a zone | Virtual Network is regional; subnets span zones | VPC network is global; subnets are regional |
| **Identity** | IAM (policies attached to identities and resources) | Microsoft Entra ID for identities plus Azure role-based access control for resources | Cloud IAM (roles bound to members on resources) |
| **Pricing model** | Pay-as-you-go plus commitment discounts (Savings Plans, reserved capacity) and spot capacity | Pay-as-you-go plus reservations and a savings plan, and spot capacity | Pay-as-you-go plus committed-use discounts and spot (preemptible-style) capacity |
| **Regions in India (at the time of writing)** | Regions in Mumbai and Hyderabad | Several regions, including Pune, Chennai and Mumbai | Regions in Mumbai and Delhi |

Read the last two rows with care. **Discount mechanisms, free-tier terms, region lists and service names all change**; the table shows how the models differ in kind, not the current terms. Before you rely on a region, a price or a free-tier offer, read the provider's own page, with its date.

Three differences that matter in practice and are stable enough to know. First, the **network model** differs (regional versus global VPC, zone-bound versus zone-spanning subnets), which changes how you plan CIDR ranges and multi-zone designs (C17, C18 and C19 each teach their provider's version). Second, **identity** is organised differently: Azure puts a directory (Microsoft Entra ID, DEP-18) at the centre and resource permissions beside it; AWS and Google Cloud put policies and roles at the centre of the account or project. Third, **billing structure** differs (account and organisation, subscription and management group, project and billing account), which affects how you set budgets and tags (C16-L24).

### 4.4 Job-market evidence, and its limits

For a person choosing a first cloud, demand is a legitimate criterion. This course's research analysed **381 job postings (276 international and 105 from India)** for the roles this curriculum prepares you for. In that sample, cloud skills appear in the mandatory core of every path except infrastructure engineering, and the providers appear like this:

| Provider named in the posting | International (n = 276) | India (n = 105) |
|---|---|---|
| AWS | 49% | 58% |
| Azure | 29% | 41% |
| Google Cloud | 33% | 31% |

The percentages add to more than 100 because many postings name more than one provider. Most postings anchor on one cloud, and "multi-cloud" in a posting is usually aspirational wording rather than a daily requirement.

How to read this honestly:

- **It is a snapshot of a sample, not the market.** The postings were collected for this research; they are not a random sample of all jobs. With n = 105 for India the sampling margin on a 58 percent share is about plus or minus 10 percentage points (and about plus or minus 6 for the 276 international postings) *if* the sample were random, which it was not; treat the margins as a lower bound on the uncertainty.
- **The ranking is stable; the gaps are less certain.** AWS first, in both samples, is consistent with the way these skills are commonly discussed. The Azure versus Google Cloud order differs between the two samples, so do not build a decision on the difference between them.
- **A keyword is not a requirement.** A posting that lists three clouds may need one. Read the roles you want.
- **It ages.** Demand shifts with products, acquisitions and the economy. Re-run the check before a decision with the postings you can see today.
- **Employer type matters more than the national figure.** A company that runs Microsoft 365, Windows Server and SQL Server often runs Azure; a data and machine-learning team may prefer Google Cloud; a start-up born in the last decade often began on AWS. Look at the employers you would apply to.

A defensible decision for a learner with no other constraint is "start with the provider that appears most in the roles I want, and treat the second one as a planned, cheaper step, because the concepts transfer". The reverse is just as defensible with a reason, for example "my current employer is a Microsoft shop".

### 4.5 Service-name mapping: Brewbase's building blocks

Every provider offers the same building blocks under different names. Learning the mapping lets you read any provider's documentation and any architecture diagram, and it is how you translate a vendor-neutral design into a vendor-specific one.

```mermaid
%% C16-D20 Service name mapping across AWS Azure and Google Cloud
%% Used in: C16-L27. Alt text: A table-like graph that maps six Brewbase building blocks, virtual machines, private network, managed PostgreSQL, object storage, identity and monitoring, from a vendor-neutral name in the first column to the corresponding service in AWS, Azure and Google Cloud in the next three columns, with a note that names change and must be verified in the current documentation.
flowchart LR
    subgraph N["Neutral building block"]
        N1["Virtual machine"]
        N2["Private network"]
        N3["Managed PostgreSQL"]
        N4["Object storage"]
        N5["Identity"]
        N6["Monitoring"]
    end
    subgraph A["AWS"]
        A1["EC2"]
        A2["VPC"]
        A3["RDS for PostgreSQL"]
        A4["S3"]
        A5["IAM"]
        A6["CloudWatch"]
    end
    subgraph Z["Azure"]
        Z1["Virtual Machines"]
        Z2["Virtual Network"]
        Z3["Database for PostgreSQL"]
        Z4["Blob Storage"]
        Z5["Microsoft Entra ID + RBAC"]
        Z6["Azure Monitor"]
    end
    subgraph G["Google Cloud"]
        G1["Compute Engine"]
        G2["VPC network"]
        G3["Cloud SQL for PostgreSQL"]
        G4["Cloud Storage"]
        G5["Cloud IAM"]
        G6["Cloud Monitoring"]
    end
    N1 ~~~ A1 ~~~ Z1 ~~~ G1
    N2 ~~~ A2 ~~~ Z2 ~~~ G2
    N3 ~~~ A3 ~~~ Z3 ~~~ G3
    N4 ~~~ A4 ~~~ Z4 ~~~ G4
    N5 ~~~ A5 ~~~ Z5 ~~~ G5
    N6 ~~~ A6 ~~~ Z6 ~~~ G6
    NOTE["Names change: verify in current provider documentation"] -.-> N
```

*Figure C16-D20. Service name mapping across AWS, Azure and Google Cloud.*

1. **Read across a row.** Each horizontal line connects one neutral building block to its counterpart in each provider: for example "Object storage" to S3, Blob Storage and Cloud Storage.
2. **Read down a column** to see one provider's vocabulary: AWS says EC2, VPC, RDS, S3, IAM, CloudWatch.
3. **The first column is the one to design in.** A vendor-neutral architecture uses those names, and a provider-specific implementation replaces them.
4. **The note matters.** Services are renamed and merged; the mapping is a starting point, to be checked against the current documentation before a decision.

*Alt text:* Six Brewbase building blocks in a neutral column, each connected across to the AWS, Azure and Google Cloud service that plays the same role, with a reminder that names change.

The full mapping used by the lab covers more than the six blocks of the figure: load balancer, NAT for private subnets, secrets, container registry, DNS, logging, cost and budgets, event functions, managed Kubernetes, message queue and cache. Mappings are *approximate*: services with the same job differ in limits, defaults and features, and a few have no one-to-one counterpart.

> **What changed (DEP-68, DEP-12, DEP-18).** Older tutorials may use names that no longer apply. **Cloud Functions** (Google Cloud) was renamed **Cloud Run functions** in 2024 (the APIs are the same; the second generation is preferred). **Google Container Registry** stopped accepting writes in March 2025; the replacement is **Artifact Registry**, which is why the container-registry row in the lab's mapping names Artifact Registry for Google Cloud. **Azure Active Directory (Azure AD)** was renamed **Microsoft Entra ID** in July 2023; the identity row names it that way, and old PowerShell modules for Azure AD were retired in 2025 in favour of Microsoft Graph PowerShell. When a tutorial's name is not in the current documentation, search for its replacement before you follow it.

### 4.6 Lock-in and portability: where it matters and where it does not

**Lock-in** is the cost of leaving: money, time and risk to move a workload elsewhere. It is not a switch you avoid; it is a cost you choose to accept where the benefit exceeds it. (Multi-cloud strategy and its depth are the subject of C20; this is the short version.)

| Part of the design | How portable | What to do |
|---|---|---|
| Containers and Kubernetes | High | Keep application code and images provider-neutral |
| PostgreSQL (managed or self-run) | High for data and SQL; some extensions and tuning differ | Use standard SQL and extensions; test export and restore |
| Object storage with a common API | Medium to high | Code against a thin interface; note that the S3-compatible API is offered beyond one provider, with differences in features |
| Identity, policies, networking constructs | Low: each provider models them differently | Expect to rewrite; keep the *design* (CIDR plan, least-privilege roles) in neutral documents |
| Proprietary data and event services, serverless glue | Low | Use where the benefit is large and the exit cost is accepted and written down |
| Operational tooling (monitoring, deployment pipelines) | Medium | Prefer open formats (OpenTelemetry, Terraform) where they cost nothing |

Where portability **matters:** where the exit event is plausible (a price change, a regulatory change, an acquisition, an outage that exceeds what you tolerate) and the cost of leaving would then be unacceptable. Where it **does not:** a small system whose rewrite cost is lower than the cost of an abstraction layer you would have to build and maintain; "portable" designs that are least common denominator on every provider and best on none. A sensible rule for Brewbase: keep containers, PostgreSQL and the architecture documents neutral, accept provider-specific identity and network configuration, and write down any proprietary service chosen with its exit cost.

### 4.7 The capstone: what the package contains

The capstone asks you to hand the owner the design of Brewbase's production environment as **a package of files**, each one a decision in a form a reviewer can check. You have built every piece in an earlier lesson; the capstone makes them agree with each other.

| File | What it decides | Built in |
|---|---|---|
| `architecture.md` | The picture: network, application and data flow, as three diagrams | L03, L06 to L10, L12 |
| `cidr_plan.csv` | Address ranges: one VPC, public, app and data subnets in at least two zones, no overlaps | L06 to L10 |
| `identity.csv` | Who and what can do what: humans with MFA, workloads with narrow permissions, a break-glass account | L16 to L18 |
| `availability.json` | The availability calculation and the downtime budget against the 99.9 percent target | L21 |
| `dr_plan.json` | RTO, RPO, strategy, backup interval and test frequency | L22 |
| `monitoring.csv` | At least six alerts with owners and runbooks, covering availability, errors, latency, disk, backup age and cost | L19, L25 |
| `cost_estimate.csv` | A monthly estimate in one provider, including the costs people forget (NAT, load balancer, public IP, backups, logs, cross-zone traffic) | L24 |
| `review.csv` | A well-architected review: at least eight findings over all six pillars, each with an owner and an action | L26 |
| `provider_mapping.csv` | At least ten building blocks mapped across the three providers | this lesson |
| `provider_choice.md` | The first-cloud choice for a stated goal and employer type, with trade-offs and what would change your mind | this lesson |

Consistency is the test of a package, not just completeness: the subnets must lie inside the VPC and not overlap; the monitoring plan must include an alert for the backup age that the DR plan depends on; the DR plan's restore time must fit inside its RTO; the cost estimate must include the second NAT gateway that the two-zone design requires; the identity model must not give a workload the broad permission the review flags.

### 4.8 From package to implementation: C17, C18 and C19

The package is deliberately vendor-neutral. The next step in your learning is to implement it on a real provider, and the three provider courses each take it as input:

- **C17 (AWS)** implements the network as a VPC with public, private and data subnets, the identity model in IAM, the database as RDS for PostgreSQL across two zones, and so on.
- **C18 (Azure)** implements it as a Virtual Network, Microsoft Entra ID and role-based access control, Azure Database for PostgreSQL, and so on.
- **C19 (Google Cloud)** implements it as a VPC network and subnets, Cloud IAM, Cloud SQL for PostgreSQL, and so on.

When you start, translate your `provider_mapping.csv` into the target provider's names, mark which parts have no one-to-one counterpart, and keep the neutral package as the source of truth: if the implementation disagrees with the package, one of them is wrong, and you decide which.

## 5. Architecture and working principles

### 5.1 The target architecture, vendor-neutral

```mermaid
%% C16-D19 Brewbase target architecture vendor-neutral
%% Used in: C16-L27. Alt text: Customers reach Brewbase through DNS and an HTTP load balancer in public subnets spread over two availability zones; application VMs in private app subnets in each zone run web, orders-api, inventory-api and worker; a managed PostgreSQL primary in one zone replicates to a standby in the other zone; a queue and cache serve the workers; NAT gateways give private machines outbound access; backups go to object storage in a second region; monitoring, logging, identity and secrets, and cost budgets surround the whole design.
flowchart TB
    U((Customers)) --> DNS["DNS"]
    DNS --> LB["HTTP load balancer<br/>(public subnets, 2 zones)"]
    subgraph REGION["Primary region, network 10.20.0.0/16"]
        subgraph ZA["Zone A"]
            APPA["App VM A<br/>web, orders-api,<br/>inventory-api, worker"]
            DBA[("PostgreSQL primary")]
            NATA["NAT gateway A"]
        end
        subgraph ZB["Zone B"]
            APPB["App VM B<br/>web, orders-api,<br/>inventory-api, worker"]
            DBB[("PostgreSQL standby")]
            NATB["NAT gateway B"]
        end
        LB --> APPA
        LB --> APPB
        APPA --> DBA
        APPB --> DBA
        DBA -. "sync replication" .-> DBB
        APPA --> Q[["Queue and cache<br/>(managed or in app tier)"]]
        APPB --> Q
        APPA --> NATA
        APPB --> NATB
    end
    DBA -- "hourly backup" --> OBJ[("Object storage<br/>second region<br/>(DR copy)")]
    subgraph CROSS["Cross-cutting services"]
        MON["Monitoring, logs<br/>and alerts"]
        IAM["Identity, roles<br/>and secret store"]
        COST["Budgets, tags<br/>and anomaly alerts"]
    end
    APPA -.-> MON
    APPB -.-> MON
    IAM -.-> APPA
    IAM -.-> APPB
    COST -.-> REGION
```

*Figure C16-D19. Brewbase target architecture, vendor-neutral.*

1. **Customers** resolve a DNS name and reach an **HTTP load balancer** that lives in the public subnets of two zones.
2. **Application VMs** in private app subnets, one per zone, run `web`, `orders-api`, `inventory-api` and `worker`. They have no public addresses; outbound traffic goes through a **NAT gateway** in each zone, so zone B does not depend on zone A for the internet.
3. **PostgreSQL** runs as a primary in zone A with a **standby** in zone B (the figure shows synchronous replication; the choice and its latency trade-off is yours, C16-L21).
4. A **queue and cache** serve the worker and the API, as a managed service or inside the app tier.
5. **Backups** are written hourly from the database to **object storage in a second region**, the DR copy that C16-L22's plan restores from.
6. **Monitoring, logging, identity and secrets, and cost budgets** surround the design: they are not components of the request path, but a design without them is incomplete.

*Alt text:* Customers reach a load balancer over two zones; app VMs in private subnets use a PostgreSQL primary and standby, a queue and cache, and per-zone NAT gateways; backups go to a second region; monitoring, identity and budgets surround everything.

### 5.2 The numbers that must agree

A package is internally consistent when its numbers can be recomputed from each other. Four relationships the lab checker verifies:

1. **CIDR containment and overlap.** Every subnet lies inside the VPC range, and no two subnets overlap. With a VPC of `10.20.0.0/16` and subnets of `/24` (256 addresses, 251 usable on most providers, which reserve a few addresses: check the current documentation for the exact reserved count), the plan in section 7.1 has six subnets over two zones.
2. **Composite availability.** The product over the request path, using `1 - (1 - a)^n` for components with `n` copies (C16-L21). The package's `downtime_minutes_per_month` must equal `(1 - A) x 730 x 60`, and `meets_target` must agree with the comparison against the target.
3. **DR relationships.** The backup interval is at most the RPO; the estimated restore time is at most the RTO; restores are tested at least quarterly (C16-L22).
4. **Cost arithmetic.** The `monthly` column is `quantity x unit_price` for each line, and the total row is the sum. The checker also verifies that the often-forgotten items are present: NAT, load balancer, public IP, backups or snapshots, logs and cross-zone traffic.

### 5.3 How to design: the order of work

Work in the order that makes each step an input to the next.

1. **Restate the requirements** as numbers: traffic now and in a year, availability target, RTO and RPO, security and residency constraints, budget.
2. **Draw the network** (CIDR plan, tiers, zones). Everything else lives inside it.
3. **Place the components** (application tier, data tier, queue, cache) into the tiers; remove single points of failure (C16-L21).
4. **Decide identity**: roles for humans and for workloads, MFA, a break-glass account, where secrets live.
5. **Calculate availability and write the DR plan.** If the numbers fail the targets, return to step 3.
6. **Plan monitoring** from the failure modes you just wrote down: every alert has an owner and a runbook.
7. **Estimate the cost**, then check it against the budget; if it is too high, change the design on purpose (and update step 5) rather than quietly dropping a component.
8. **Review** against the six pillars (C16-L26): record risks, write ADRs for trade-offs.
9. **Map to providers and choose.** The package is neutral until this step.

If you are changing one thing and cannot say which other files it affects, you do not yet understand the design.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

**The choice made from a headline price.** A team picks a provider because its virtual machine looks 20 percent cheaper per hour. Six months later the bill is higher than expected: the cheaper machine's network egress, load balancer and managed database cost more, and the team's Windows licences would have been cheaper on the other provider. The estimate should have been made for the *whole* workload, with the same assumptions, in each provider's calculator (C16-L24).

**The package that disagreed with itself.** A design review finds that the architecture diagram shows two zones, the cost estimate contains one NAT gateway, and the availability calculation assumes two. Any one of the three could be wrong. The review rule that followed: every number in the package is generated from one data file or checked by a script, as the lab does.

**The skill that transferred.** A learner trained on one provider is hired by a company that uses another. In the first week they map the network and identity model of the new provider onto the concepts they know, find a mismatch in how subnets map to zones, and are productive in two weeks. The same candidate trained only on console clicks would have needed months. Concepts transfer; clicks do not.

**Lock-in written down.** A start-up chooses a provider's proprietary event bus because it saves a month of development, and records in an architecture decision: "benefit: one month saved; exit cost: about three months of rework; accepted by the CTO, review at 50,000 customers". Two years later, when a larger customer demands another cloud, the decision is already analysed.

**The package used as an onboarding document.** A new engineer receives the neutral package, the Terraform that implements it and the last DR drill report on day one. They can answer "what exists, why, and what happens when X fails" in an afternoon.

## 7. Technical demonstration

Commands work on Linux, macOS and Git Bash on Windows with Python 3.9 or newer. All outputs shown were produced by running the code on the author's machine (Windows, Git Bash, CPython 3.13). The inputs are the lab's reference package, **one valid answer** and not the only one; the component availabilities and prices in it are exercise assumptions and invented prices, not provider figures.

### 7.1 Check the CIDR plan

Save this as `cidr_check.py`:

```python
import csv, ipaddress, itertools, sys
rows = list(csv.DictReader(open(sys.argv[1])))
vpc = ipaddress.ip_network(next(r["cidr"] for r in rows if r["tier"] == "vpc"))
subs = [(r["name"], ipaddress.ip_network(r["cidr"])) for r in rows if r["tier"] != "vpc"]
for name, n in subs:
    print(f"{name:10} {str(n):16} {n.num_addresses:4d} addresses  inside VPC: {n.subnet_of(vpc)}")
overlaps = [(a, b) for (a, x), (b, y) in itertools.combinations(subs, 2) if x.overlaps(y)]
print("overlaps:", overlaps or "none")
```

```bash
python3 cidr_check.py cidr_plan.csv
```

```text
public-a   10.20.0.0/24      256 addresses  inside VPC: True
public-b   10.20.1.0/24      256 addresses  inside VPC: True
app-a      10.20.10.0/24     256 addresses  inside VPC: True
app-b      10.20.11.0/24     256 addresses  inside VPC: True
data-a     10.20.20.0/24     256 addresses  inside VPC: True
data-b     10.20.21.0/24     256 addresses  inside VPC: True
overlaps: none
```

Six `/24` subnets, one public, one app and one data per zone, all inside `10.20.0.0/16` and none overlapping. The large unused space leaves room for more zones, tiers and environments.

### 7.2 Recompute the availability

The reference package lists six components in the request path (DNS 0.99999; load balancer 0.9999; app VM 0.995 with two copies; managed database with standby 0.9995; NAT gateway 0.999 with two copies; object storage 0.9999). In code:

```python
from math import prod
parts = [(0.99999, 1), (0.9999, 1), (0.995, 2), (0.9995, 1), (0.999, 2), (0.9999, 1)]
A = prod(1 - (1 - a) ** n for a, n in parts)
print(f"{A:.6f}  {(1 - A) * 730 * 60:.1f} min/month  target 0.999 met: {A >= 0.999}")
```

```text
0.999264  32.2 min/month  target 0.999 met: True
```

The design has a downtime budget of 43.8 minutes a month at 99.9 percent, and the calculation says 32.2 minutes: it meets the target with about 11.6 minutes to spare, assuming the exercise figures and independent failures. Which assumption is the weakest? The managed database's 0.9995, and the assumption that failover is automatic and perfect: that is where a drill (C16-LAB21) earns its place.

### 7.3 Check the cost arithmetic

```python
import csv
rows = list(csv.DictReader(open("cost_estimate.csv")))
lines = [r for r in rows if r["item"] != "total"]
print(round(sum(float(r["monthly"]) for r in lines), 2), len(lines), "lines")
for r in sorted(lines, key=lambda r: -float(r["monthly"]))[:3]:
    print(r["item"], r["monthly"])
```

```text
388.2 15 lines
Managed DB small x2 (primary + standby) 175.2
App VMs x2 73.0
NAT gateway x2 (one per zone) 65.7
```

The estimate (in invented "Examplecloud" prices) comes to 388.20 a month for 15 lines. At the brief's 150,000 orders a month that is about 2.59 per 1,000 orders. The three largest items are the database pair (45 percent), the application VMs (19 percent) and the two NAT gateways (17 percent), which together are more than 80 percent of the bill: the two-zone design's second NAT gateway is not a rounding error.

### 7.4 Run the checker on a reference package

```bash
export C16_LAB27_DIR=/tmp/c16-lab27
bash setup.sh                  # starter files only
bash check.sh | grep -c FAIL  # the number of failing checks before any work
bash solution.sh               # installs the reference package
bash check.sh | tail -6
bash check.sh | grep -c PASS
```

```text
37
PASS mapping covers 'cost'
PASS provider choice has 290 words
PASS provider choice mentions 'career'
PASS provider choice mentions 'employer'
PASS provider choice mentions 'region'
PASS provider choice mentions 'trade-off'
76
```

With the reference package installed, all 76 checks pass; at the start, with only the starter files, 37 checks fail, one for every missing piece. The checker verifies structure and arithmetic; it does not judge whether your design is good. That is the reviewer's job, with the course rubric (C16-SV1 uses the same one) and the review method of C16-L26.

## 8. Hands-on lab

**Lab C16-LAB27: The Brewbase cloud architecture package** (about 180 minutes, `full` automation for the checks, free, no cloud account, no network).

You receive `brief.md` with the requirements (invented for the exercise: 150,000 orders a month growing three-fold in a year, a 99.9 percent monthly availability target, survival of the loss of a zone, RTO 4 hours and RPO 1 hour for a regional disaster, no database or queue reachable from the internet, data kept in one country, budget alerts from day one) and starter files with header rows. You produce:

1. `architecture.md` with three Mermaid diagrams (Network, Application, Data flow).
2. `cidr_plan.csv`, `identity.csv`, `availability.json`, `dr_plan.json`, `monitoring.csv`, `cost_estimate.csv` and `review.csv`.
3. `provider_mapping.csv` with at least ten building blocks mapped to AWS, Azure and Google Cloud (taken from each provider's current documentation, with a note that names change).
4. `provider_choice.md`: at least 80 words naming a career goal and an employer type, the region situation, the trade-offs and what would change your mind.

`bash check.sh` verifies structure, CIDR containment and overlap, the availability and downtime recomputation, the RTO and RPO relationships, the sum of the cost estimate and the presence of the hidden costs, six-pillar coverage in the review and the mapping coverage; it fails at the start and passes on the reference package. The design quality is judged by the course rubric (the same rubric that C16-SV1 uses). I ran `setup.sh`, `check.sh`, `solution.sh` and `cleanup.sh` on Windows (Git Bash, CPython 3.13); I have not run them on Ubuntu 24.04. Full instructions are in `labs/LAB27_The_Brewbase_Cloud_Architecture_Package/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Choosing a provider from a headline price | One number is easy to compare | Estimate the whole workload in each calculator with the same assumptions (C16-L24) |
| Choosing from fear of choosing wrong | The decision feels permanent | Remember that concepts transfer; choose against criteria and write the reason |
| Reading a job-market percentage as exact | Numbers look precise | Note the sample size, the date and how the sample was made; do not decide on small gaps |
| Believing a service-name mapping is exact | Same job, similar name | Treat it as a starting point; compare limits, defaults and features in the documentation |
| Following a tutorial with a retired name | Cloud services are renamed often | Search for the current name (for example Cloud Run functions, Artifact Registry, Microsoft Entra ID) |
| A diagram, a cost estimate and an availability calculation that disagree | Each was written at a different time | Generate or check every number from one source; run a consistency script |
| Subnets that overlap or sit outside the VPC | CIDR arithmetic by eye | Check with `ipaddress` in Python, as the checker does |
| A monitoring plan without a backup-age alert | Alerts were written for the request path only | Add an alert for every thing the DR plan depends on |
| Dropping a component to meet the budget without updating the calculation | Quiet cost cutting | Change the design on purpose and update the availability and DR files |
| Copying the reference package | It is a valid answer, so it is tempting | Use it to compare after your attempt; a copied package cannot be defended |
| An uneven provider mapping (one column thin) | Familiarity with one provider | Use each provider's documentation and mark "verify" where unsure |
| A choice with no "what would change my mind" | The reasoning stops at the conclusion | State the conditions under which you would choose differently |

**Reading a failed checker line.** `FAIL composite ... does not match recomputed` means the product over your components is wrong or you used the wrong number of copies; recompute with Python. `FAIL subnet ... outside the VPC` or `overlaps` is a CIDR slip. `FAIL restore estimate exceeds RTO` means the plan promises something its own numbers deny. A `FAIL` about a missing hidden cost means the estimate forgot a line that the design needs.

## 10. Best practices

- **Choose with written criteria and weights set in advance**, and record what would change the decision.
- **Treat the first cloud as reversible**; invest in concepts, and in one provider's depth after that.
- **Base a job-market decision on the roles you want**, not only on a national percentage, and re-check it with current postings.
- **Design neutral, then implement specific:** keep the architecture package in neutral terms and translate it at the end.
- **Verify names, regions, prices and limits in current documentation,** with the date, before relying on them.
- **Accept lock-in deliberately** where the benefit is large, and write down the exit cost in an architecture decision record.
- **Keep the package consistent:** one source for each number, and a script that checks the relationships.
- **Start every design from numbers** (traffic, availability, RTO and RPO, budget) and finish with a review.
- **Make the package reviewable by someone else** and ask for the review before building.
- **Revisit the package** after every incident, every large change and at least once a year.

## 11. Knowledge check

Answers are in `exercises/L27_answers.md`.

1. **Multiple choice.** In the course's sample of 381 postings, AWS appears in 49 percent of international postings, Azure in 29 percent and Google Cloud in 33 percent. Why do the percentages add up to more than 100? (a) The data is wrong. (b) A posting can name more than one provider. (c) Some postings were counted twice by country. (d) Percentages always add to more than 100 for three options.
2. **Conceptual.** A friend says "AWS appears in 58 percent of Indian postings, so AWS is the right first cloud for everyone." Give two reasons this does not follow, and one thing you would still take from the figure.
3. **Scenario.** A company runs Windows Server, SQL Server and Microsoft 365 for all staff and wants to move its internal applications to a cloud. Which criteria from section 4.2 most favour which provider, and what would make you reconsider?
4. **Matching.** Give the Azure and Google Cloud service for each AWS service: object storage (S3), managed PostgreSQL (RDS for PostgreSQL), identity and access management (IAM), metrics and monitoring (CloudWatch). Then say where you would check that the names are still current.
5. **Conceptual.** Explain lock-in in two sentences. Name one part of Brewbase where portability matters and one where it does not, with a reason each.
6. **Calculation.** A package lists a VPC `10.20.0.0/16` and subnets `10.20.0.0/24`, `10.20.0.128/25` and `10.20.1.0/24`. Which pair overlaps, and why? How many addresses does each subnet contain?
7. **Calculation.** The request path has a load balancer (0.9999), two app copies (0.995 each, either can serve) and a database with a standby (0.999 each, either can serve). Compute the composite availability to six decimals and the downtime in a 730-hour month. Does it meet 99.9 percent?
8. **Scenario.** The monitoring plan has alerts for errors and latency but none for backup age, and the DR plan relies on hourly backups with an RPO of one hour. What is wrong, and what do you add?
9. **Conceptual.** Name three relationships a reviewer should check to decide that an architecture package is internally consistent.

## 12. Practical assignment

**Assignment: a defensible first-cloud choice for three people, and the neutral-to-specific translation.**

Three learners ask which cloud they should learn first.

| Person | Goal | Constraint |
|---|---|---|
| Asha | A DevOps role at a mid-sized Indian product company | Wants the largest number of openings |
| Ravi | A role in the IT team of a manufacturing company that runs Windows Server, SQL Server and Microsoft 365 | His employer already licenses Microsoft products |
| Meera | A data-platform role at a firm that uses Google's analytics products | Works with Kubernetes and large datasets |

1. Build a weighted decision matrix of six criteria from section 4.2 (services, regions, existing licences and skills, pricing model, ecosystem, job-market demand). For each person choose the weights (1 to 5) from their situation, score each provider from 1 to 5 with a one-line evidence note, and compute the weighted totals with a short Python script. Include the script and its output.
2. Write a short **architecture decision record** for one of the three: context, decision, consequences, rejected alternatives, and "what would change my mind".
3. Take any five rows of your lab `provider_mapping.csv`. For each, write the provider-specific name and one difference in limits, defaults or features that you checked in the provider's current documentation (give the page and the date you read it), or write "not checked" with a reason.
4. Name one thing in your answers that depends on a fact that may have changed since this lesson was written.

**Acceptance criteria (testable):**

- The script runs, the weights and scores are visible, and the totals in the document match its output.
- The three people do not get the same weights; at least one result differs from "AWS for everyone", with a reason from the person's situation.
- The decision record has all five parts, and "what would change my mind" names a concrete condition.
- Five mapping rows each have a source and date or an honest "not checked".
- At least one stale-fact risk is named, and no provider claim appears without "check the current documentation".

Hints are in `exercises/L27_hints.md`; the reference solution is in `exercises/L27_solution.md`.

## 13. Lesson summary

- A provider choice is two decisions: where a person starts learning (reversible, concepts transfer) and where an organisation runs a workload (larger, slower to reverse).
- Choose against written criteria with weights set in advance: services, regions, compliance, support, existing licences and skills, pricing model, ecosystem and demand.
- The three major providers are capable; the differences are in ecosystem, specific services, pricing details and fit with what you already use. Region lists, prices and service names change; verify them in current documentation.
- In this course's sample of 381 postings AWS leads in both international (49 percent) and Indian (58 percent) postings, with Azure and Google Cloud below; the sample is a snapshot, not the market, and the gap between the second and third is not reliable.
- The same building blocks exist everywhere under different names; learn the mapping, but treat it as approximate and watch for renamed services (Cloud Run functions, Artifact Registry, Microsoft Entra ID).
- Lock-in is a cost you accept deliberately: keep containers, PostgreSQL and the architecture documents neutral, and write down the exit cost of proprietary choices.
- The capstone package is a set of files whose numbers must agree: CIDR plan, availability and downtime, RTO and RPO, cost arithmetic, monitoring coverage of what DR depends on.
- Design in order: requirements, network, components, identity, availability and DR, monitoring, cost, review, then map to a provider.
- C17, C18 and C19 implement the package on AWS, Azure and Google Cloud.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the review method and six pillars used in the capstone.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): five pillars, trade-offs and service guides, useful for comparing Azure's view.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): reference architectures, the Well-Architected Framework and hybrid and multicloud patterns.
- [Cloud Native Glossary](https://glossary.cncf.io/) (CNCF): plain-language definitions for the vendor-neutral terms used throughout the package.
