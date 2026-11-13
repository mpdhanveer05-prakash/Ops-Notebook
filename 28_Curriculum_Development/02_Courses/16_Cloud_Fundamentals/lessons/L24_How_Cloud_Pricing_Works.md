---
id: C16-L24
course: C16
module: C16-M7
title: How cloud pricing works
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C16-L21]
environment: browser
cost: "Free"
tools: ["A web browser", "AWS Pricing Calculator, Azure pricing calculator, Google Cloud Pricing Calculator (free, no account needed to build an estimate)", "Python 3.9 or newer (optional, for the lab's estimate.py helper; recorded with CPython 3.13.17)"]
diagrams: []
labs: [C16-LAB24]
browser: {runtime: drill, mode: full}
deprecations: [DEP-17]
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# How cloud pricing works

## 1. Lesson introduction

Imagine you have just moved Brewbase from your laptop to a cloud VM. It runs, the coffee shops are happy, and a month later an email arrives: "Your invoice is ready". The number is three times what you guessed. Nothing is broken. Every line on the invoice is correct. You simply bought things whose price you never looked at: a public address, a gateway, some snapshots, some logs.

Cloud pricing is not complicated arithmetic, but it is **many small meters running at once**. A server is billed by the hour or second. A disk is billed by the gigabyte for every month it exists, even if nothing reads it. A load balancer is billed for existing and again for the data it moves. Data leaving the provider is billed, data staying inside one zone usually is not, and data crossing between zones sits in between. If you do not know which meters exist, you cannot predict the bill, and you cannot design a cheaper architecture.

This lesson teaches you to see those meters. You will learn the **pricing dimensions** (time, capacity, requests, GB-months, data transfer, fixed fees), the three ways to buy compute (on-demand, commitment discounts, spot), how free tiers and trial credits really work, the **hidden and idle costs** that surprise beginners, and why **tags and budgets must exist on day one**. Then you will price two Brewbase designs, a single VM and a two-zone design, in the pricing calculators of AWS, Azure and Google Cloud.

**The problem this lesson solves:** you are asked "what will this architecture cost per month?" and you can neither answer nor explain why the answer differs between designs and providers.

> **Hedging note.** Every provider changes prices, free-tier terms and product names. This lesson never quotes a real price as fact. Worked examples use a deliberately **invented provider called Examplecloud**, with round numbers chosen to make the arithmetic visible. Real prices come only from the provider calculators and price pages on the day you do the work.

## 2. Prerequisites

- You can describe a virtual machine, a virtual network, a subnet and a load balancer in your own words (C16-L21 and the networking lessons before it).
- You know the Brewbase components: `web`, `orders-api`, `inventory-api`, `worker`, `postgres`, `cache`, `queue`.
- Comfortable with percentages and multiplying quantities by unit prices. A calculator or Python is enough.

**Self-check:**
1. Name two components of Brewbase that must keep running all month and two that could be started only when needed.
2. What is the difference between a region and an availability zone?
3. If a VM runs 730 hours in a month and costs 0.05 per hour, what is the monthly compute cost? (Answer: 36.50.)

## 3. Learning objectives

After this lesson you will be able to:

1. **Identify** the pricing dimensions of compute, storage, networking and managed services.
2. **Estimate** the monthly cost of the single-VM and the two-zone Brewbase designs using provider calculators.
3. **Name** the common hidden costs: NAT processing, idle load balancers, public IPv4, snapshots, logs, cross-zone traffic.
4. **Explain** why budgets and tags are needed from the first day.

## 4. Conceptual explanation

### 4.1 Six pricing dimensions

Almost every cloud price is one of six shapes. When you meet an unfamiliar service, ask which of these it uses; most services use two or three at once.

| Dimension | You pay for | Typical example | Billing unit |
|---|---|---|---|
| **Time** | Each hour (or second) a resource exists or runs | VM, managed database instance, load balancer | resource-hours |
| **Capacity** | A size you reserve whether or not you use it | Disk size, provisioned database IOPS, cache node size | GB, IOPS, vCPU |
| **Requests** | Each operation performed | Object storage GET/PUT, queue messages, function invocations, DNS queries | per 1,000 or per million |
| **GB-months** | Data stored, averaged over the month | Object storage, snapshots, log retention, database storage | GB-month |
| **Data transfer** | Bytes moved, depending on direction and path | Internet egress, cross-zone, cross-region, NAT processing | GB |
| **Fixed fees** | A flat charge for something existing | Public IPv4 address, DNS hosted zone, support plan, a key in a key vault | per month or per hour |

Two consequences follow immediately. First, a resource can cost money **while doing nothing**: time, capacity and fixed-fee meters run whether or not traffic arrives. Second, the cost of a workload is the **sum over all meters**, so a design change moves cost between dimensions rather than just up or down. Adding a second zone doubles some time meters, adds data-transfer meters and adds a new fixed fee for the second public address.

### 4.2 Compute: three ways to buy the same CPU

For virtual machines (and many managed services built on them) the provider offers the same hardware under different commercial terms. At concept level:

- **On-demand.** Pay per hour or second, no commitment, stop any time. The default and the most expensive per hour. Right for learning, spiky or unknown workloads.
- **Commitment discounts.** You promise to spend an amount or use a capacity for a period (the providers call these reserved instances, savings plans, committed use discounts, or reservations; the exact names and rules differ and change). In return you get a lower rate, but you pay even if you stop using the resource. Right for steady, predictable load that will certainly exist for the whole term.
- **Spot (preemptible, low-priority) capacity.** Unused capacity sold at a steep discount, which the provider can take back with short notice. Right for work that can be interrupted and retried, such as batch jobs or CI runners, and wrong for the only database.

Depth (break-even calculation, coverage targets, commitment portfolios) belongs to C27 FinOps. Today you only need to remember the trade: **a lower price per hour is paid for with flexibility**. A beginner design starts on-demand, measures for a month or two, and only then commits.

### 4.3 Storage: GB-months and the things attached to it

Storage is billed in **GB-months**: if you keep 100 GB for half a month, you are billed for the equivalent of 50 GB-months. Three storage families matter for Brewbase.

- **Block storage (disks).** Billed for the *provisioned size*, not the used space. A 100 GB disk holding 4 GB still bills 100 GB. A disk that is **unattached** after its VM was deleted still bills, which is the classic orphan.
- **Object storage.** Billed for stored GB-months plus requests plus any retrieval or transfer. Cheaper per GB than block storage, with optional cooler tiers whose per-GB price is lower but whose retrieval and minimum-duration rules can add cost.
- **Snapshots and backups.** Billed per GB-month of stored snapshot data. Most providers store snapshots incrementally, but old snapshots keep their changed blocks alive until deleted. A backup job with no retention rule grows forever.

### 4.4 Networking: the part that hurts

Networking is where beginners are most often surprised, because the meters are invisible in the architecture diagram. A reliable rule of thumb, which you must confirm for each provider on its price page, is:

- **Ingress (data coming in from the internet) is typically free.**
- **Egress (data going out to the internet) is charged per GB**, often with a small monthly free allowance and a rate that falls with volume.
- **Traffic inside one zone over private addresses is usually free; between zones in one region it is usually charged per GB**, typically a small amount; between regions it costs more.
- **A NAT gateway** (lets private machines reach the internet) is charged **per hour it exists plus per GB it processes**, and traffic through it is *also* charged as egress if it reaches the internet. Two meters on one box.
- **Load balancers** are charged an hourly fixed fee plus a capacity or data-processed unit. A load balancer with no healthy targets still bills the hourly fee.
- **Public IPv4 addresses** are charged per hour by at least one major provider (AWS began charging for all public IPv4 addresses in 2024), and the others price addresses in their own ways. Check the current page. Idle addresses are the same orphan problem as unattached disks.
- **Private connectivity** (private endpoints, VPC endpoints, Private Service Connect) usually has its own hourly and per-GB charge but can be cheaper than sending the same bytes through a NAT gateway, which is exactly what the troubleshooting lesson that follows will show.

### 4.5 Managed services: you pay for convenience, on several meters

A managed database bills instance-hours (time), storage (GB-months), often backup storage beyond the database size, sometimes provisioned IOPS, and data transfer. A **high availability** option (a standby in a second zone) usually doubles the instance-hours. A managed queue bills requests. A key vault bills per key and per operation. When you compare "run PostgreSQL on a VM" with "managed PostgreSQL", you are comparing operating effort you carry yourself against meters the provider carries for you. Neither is automatically cheaper once you count your own time.

### 4.6 Free tiers, trial credits and always-free limits

Three different things hide behind the word "free", and learners mix them up.

| Kind | How it works | Danger |
|---|---|---|
| **Always-free limits** | A small monthly allowance of selected services (a few GB, a million requests) that never expires | Exceeding the allowance bills at normal rates without warning unless a budget exists |
| **Time-limited free usage** | Some usage free for a fixed period after sign-up | Resources keep billing at full price the day after the period ends |
| **Trial credits** | A dollar amount you can spend in a limited time | Credits expire; some services do not draw from credits; when credits run out the account may stop or convert to paid |

> **What changed (DEP-17).** For new AWS accounts created after mid-July 2025, the older "12 months of free usage for selected services" model was replaced by a credit-based Free plan: roughly six months and a starting credit with more credits earned by completing activities, after which the account must be upgraded to the Paid plan to keep running. Azure and Google Cloud have their own trial-credit schemes with their own durations. Terms like these change often, so read the provider's free-tier page on the day you sign up, set a budget immediately, and note the expiry date in your calendar. If you meet older tutorials that say "everything is free for 12 months", they describe the earlier scheme.

The safe habits are the same for every provider: use a separate account or subscription for learning, create a **budget with an email alert in the first ten minutes**, and delete everything when you finish.

### 4.7 Tags and budgets from day one

A **tag** (AWS and Azure say tags; Google Cloud says labels) is a key and value attached to a resource, such as `app=brewbase`, `env=prod`, `owner=platform-team`, `cost-center=1042`. Billing data carries tags, so you can ask "what did `env=staging` cost last month?". Without tags the bill is a long list of resource IDs that nobody can attribute. Three rules make tags useful:

1. Decide the **required tag set** before creating resources (for Brewbase: `app`, `env`, `owner`, `expires` for temporary things).
2. **Apply tags at creation** (in the template or the command), because retro-tagging hundreds of resources is slow and some resources cannot be tagged.
3. **Activate** cost-allocation tags where the provider requires it (some providers only include a tag in billing reports after you enable it, and do not backfill earlier days).

A **budget** is a threshold on spend (actual or forecast) that sends an alert, and on some providers can trigger an action. An **anomaly alert** is a smarter rule that notices unusual daily patterns even when the monthly total is under budget. Budgets do not stop spending by default; they tell a human. Why from day one? Because the cost problems in the next lesson, a forgotten test environment and a gateway pushing backups, start to bill on the day they are created, and a budget alert in week one turns a surprise into a note.

### 4.8 Unit cost: cost per order

A monthly total tells a finance person how much money left. It does not tell an engineer whether the system is **efficient**. A **unit cost** divides the bill by a business quantity. For Brewbase the natural unit is **cost per 1,000 orders** (or per order): if the bill doubles because orders tripled, the system got cheaper per order, which is good news; if the bill doubles and orders stay flat, something is wrong. C27 builds this properly; today you compute it once per design.

### Key terms

- **Pricing dimension:** the thing a price is multiplied by (hours, GB, requests, GB-months, a flat fee).
- **On-demand / commitment / spot:** pay-as-you-go, discounted-for-promise, discounted-but-interruptible.
- **Egress:** data leaving the provider network towards the internet (or another region).
- **GB-month:** one gigabyte stored for one month, the unit for storage billing.
- **Idle cost:** money spent on a resource that does no useful work.
- **Orphaned resource:** a billed resource that no longer belongs to anything, such as an unattached disk.
- **Tag / label:** key-value metadata used to attribute cost.
- **Budget / anomaly alert:** a spend threshold, or an unusual-pattern detector, that notifies you.
- **Unit cost:** cost divided by a business quantity, such as cost per 1,000 orders.

## 5. Architecture and working principles

### 5.1 How a bill is assembled

Every metered resource emits **usage records** (resource, usage type, quantity, time). The billing system multiplies each record's quantity by the price for its usage type in your region and under your agreement, applies discounts and credits, adds taxes, and groups the result for an invoice. You can usually download the underlying line items as a **billing export** (a CSV or Parquet file with one row per resource per usage type per day or hour). The next lesson analyses such an export.

```text
usage record (resource R, usage type U, quantity Q, hour H)
        x  unit price for (U, region)        -> list cost
        -  discounts, credits                -> net cost
        +  taxes (invoice level)             -> amount due
```

The practical consequence: **cost is always `quantity x price` for some usage type**. To explain any bill, find the usage types with the largest quantity-times-price and ask what generated the quantity.

### 5.2 Where the two Brewbase designs differ

The **single-VM design** runs everything in Compose on one VM with one disk and one public address. Meters: one VM, one disk, snapshots, one address, egress, object storage for backups, logs. It is cheap and has a single point of failure.

The **two-zone design** puts two application VMs in two zones behind a load balancer, moves PostgreSQL to a managed database with a standby in the second zone, and gives private machines a NAT gateway in each zone. It adds meters: a second VM, a load balancer with fixed and data fees, two public addresses on the load balancer, two NAT gateways with per-GB processing, doubled database instance-hours, and cross-zone traffic from the load balancer and database replication. Every added meter buys something (resilience, patching without downtime) but is a cost you must be able to justify.

### 5.3 A worked example with the invented Examplecloud prices

The unit prices below are **invented** and exist to be multiplied. Use 730 hours for a month (8,760 hours in a year divided by 12), the usual calculator convention.

| Meter | Examplecloud price |
|---|---|
| Small VM | 0.05 per hour |
| Block disk | 0.08 per GB-month |
| Snapshot | 0.05 per GB-month |
| Object storage | 0.02 per GB-month |
| Internet egress | 0.09 per GB |
| Cross-zone traffic | 0.01 per GB |
| Public IPv4 | 0.005 per hour |
| Load balancer | 0.025 per hour + 0.008 per GB |
| NAT gateway | 0.045 per hour + 0.045 per GB |
| Managed database, small | 0.12 per hour; storage 0.115 per GB-month |
| Log ingestion / storage | 0.50 per GB ingested / 0.03 per GB-month |

**Single-VM design** (one VM, 60 GB disk, 30 GB snapshots, one address, 100 GB egress, 50 GB backups, 10 GB logs):

```text
VM            730 h x 0.05              = 36.50
Disk           60 GB x 0.08             =  4.80
Snapshots      30 GB x 0.05             =  1.50
Public IPv4   730 h x 0.005             =  3.65
Egress        100 GB x 0.09             =  9.00
Object        50 GB x 0.02              =  1.00
Log ingest    10 GB x 0.50              =  5.00
Log storage   10 GB x 0.03              =  0.30
                                  TOTAL = 61.75
```

**Two-zone design** (two VMs, 60 GB disks in total, load balancer, two addresses, two NAT gateways with 60 GB processed, database with standby and 50 GB storage, 100 GB egress, 200 GB cross-zone, 40 GB logs):

```text
App VMs x2         1,460 h x 0.05       =  73.00
Disks                 60 GB x 0.08      =   4.80
Snapshots             30 GB x 0.05      =   1.50
Load balancer        730 h x 0.025      =  18.25
Load balancer data   100 GB x 0.008     =   0.80
Public IPv4 x2     1,460 h x 0.005      =   7.30
NAT gateways x2    1,460 h x 0.045      =  65.70
NAT data              60 GB x 0.045     =   2.70
Database x2        1,460 h x 0.12       = 175.20
DB storage            50 GB x 0.115     =   5.75
Egress               100 GB x 0.09      =   9.00
Cross-zone           200 GB x 0.01      =   2.00
Object                50 GB x 0.02      =   1.00
Log ingest            40 GB x 0.50      =  20.00
Log storage           40 GB x 0.03      =   1.20
                                  TOTAL = 388.20
```

With 150,000 orders a month, the unit costs are 61.75 / 150 = **0.41 per 1,000 orders** and 388.20 / 150 = **2.59 per 1,000 orders** (rounded). The top three drivers of the two-zone design are the database (175.20, 45 percent), the app VMs (73.00, 19 percent) and the NAT gateways with their data (68.40, 18 percent). Notice that **nearly all of the NAT cost is the fixed hourly part** (65.70 of 68.40): this is an idle cost that exists even if no private machine talks to the internet. The numbers are invented, but the *shape* (database and fixed fees dominate; traffic is small until it is not) is typical, and you will meet the same shape in the real calculators.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The idle load balancer.** A team creates a load balancer for a demo, deletes the VMs behind it, and forgets the balancer. It bills its hourly fee for months, and because it carries no traffic nothing in monitoring looks wrong. Lesson: time-based meters are invisible in utilisation dashboards; cost reports find them, and an `expires` tag plus a weekly cleanup job prevents them.

**The chatty zones.** An application is split across two zones for resilience. The web tier calls the API tier for every request, and the API tier reads from a database in the other zone. Cross-zone traffic is billed per GB in each direction on some providers, so a design that was cheap in a single zone becomes noticeably more expensive with the same traffic. Lesson: when you add zones, count the bytes that now cross the boundary and prefer zone-local reads where the service supports it.

**The log that costs more than the server.** An application switches on debug logging in production. Log ingestion is priced per GB ingested, so a service that writes 2 GB a day of useful logs now writes 40 GB, and ingestion cost passes compute cost. Lesson: logs are a metered product; set a level, sample or drop noisy events before ingestion and set retention.

**The calculator that was right about the wrong thing.** An engineer prices a design in a calculator by entering instance types and storage but leaves egress, NAT data and logs at zero "for now". The estimate is accurate for what was entered and still 40 percent below reality. Lesson: an estimate is only as complete as its list of meters; write down **assumptions** and **omissions** next to every number.

## 7. Technical demonstration

### 7.1 Model your meters in a spreadsheet-sized script

The lab folder ships `estimate.py`, a 60-line Python helper that multiplies quantities by the unit prices you give it. It knows **no real prices**; you copy those from a calculator. Python 3.9 or newer; the commands work in Linux, macOS and Git Bash.

```bash
cd 02_Courses/16_Cloud_Fundamentals/labs/LAB24_Price_Two_Brewbase_Architectures_In_Three_Calculators/files
python3 estimate.py prices_examplecloud.json design_single_vm.json --orders 150000
```

Expected output (recorded with CPython 3.13.17):

```text
line item                            quantity      unit  USD/unit  USD/month
VM 2 vCPU / 8 GB                          730      hour      0.05      36.50
Boot+data disk 60 GB                       60  GB-month      0.08       4.80
Snapshots 30 GB stored                     30  GB-month      0.05       1.50
Public IPv4 address                       730      hour     0.005       3.65
Internet egress 100 GB                    100        GB      0.09       9.00
Object storage 50 GB (backups)             50  GB-month      0.02       1.00
Log ingestion 10 GB                        10        GB       0.5       5.00
Log storage 10 GB                          10  GB-month      0.03       0.30
TOTAL                                                                  61.75
cost per 1,000 orders (150000 orders/month): 0.41
```

Run the same command with `design_two_zone.json` and you should get a total of `388.20` and `2.59` per 1,000 orders. Flags: `--orders` supplies monthly orders for the unit cost; `--json` prints machine-readable rows. Hours-based lines are multiplied by 730 automatically.

### 7.2 Sensitivity: what moves the total

Change one assumption at a time and watch the total. Edit the design file (or copy it) and rerun.

| Change to the two-zone design | New total (Examplecloud) | Effect |
|---|---|---|
| Egress 100 GB to 1,000 GB | 388.20 + 900 x 0.09 = 469.20 | traffic dominates only at scale |
| Remove the standby database (one instance) | 388.20 - 87.60 = 300.60 | resilience costs 87.60 here |
| One NAT gateway instead of two | 388.20 - 32.85 = 355.35 | fixed fee halves, zone dependency appears |
| Log ingestion 40 GB to 400 GB | 388.20 + 360 x 0.50 = 568.20 | logging can outgrow compute |

Each row is one multiplication. If you cannot reproduce a row by hand, you do not yet understand that meter.

### 7.3 Using a provider calculator

The three calculators (AWS Pricing Calculator, Azure pricing calculator, Google Cloud Pricing Calculator) work the same way: pick a **region**, add a **service** (compute, storage, load balancing, database, networking), fill in size, quantity and hours, and the tool shows a monthly total and a per-service breakdown that you can export or share by link. The cautions that apply to all three:

- **Pick one region** and use it for all three providers; region changes the price. State it in your notes.
- **Enter every meter from your list** (disk, snapshots, public address, NAT, data processed, logs). A blank is a zero.
- **Choose on-demand** for the baseline and record any commitment as a separate scenario.
- **Screenshots are evidence.** Save the date, region, instance size and each total; prices change and calculators update.
- Instance families and size names differ between providers. Match by vCPU and memory (for Brewbase, about 2 vCPU and 8 GB), not by name.
- The calculators estimate; the invoice is the truth. Differences come from usage you forgot, free-tier effects and tax.

The browser drill **DRILL-COST** reproduces this exercise with a sample price table so you can practise without leaving the course site; the full lab uses the real calculators.

## 8. Hands-on lab

The full lab is in [`../labs/LAB24_Price_Two_Brewbase_Architectures_In_Three_Calculators/README.md`](../labs/LAB24_Price_Two_Brewbase_Architectures_In_Three_Calculators/README.md). Summary:

- **Level:** manual (browser). It uses public pricing calculators; no cloud account, no card, no secrets and no cost.
- **Starting state:** the two Brewbase designs written as lists of meters, with sizes and monthly traffic, plus the optional `estimate.py` helper.
- **Your task:** price both designs in the AWS, Azure and Google Cloud calculators (six estimates), record assumptions, name the top three cost drivers and compute cost per 1,000 orders for each.
- **Validation:** self-check against the checklist in the README; the helper lets you verify your own arithmetic.
- **Cleanup:** nothing was created in any cloud. Calculator estimates live in your browser or as share links; delete the share links if you do not want to keep them.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Estimate is far below the first invoice | Meters left at zero: NAT data, egress, logs, snapshots, public IPs | List every meter from section 4 before opening the calculator; keep an "omitted on purpose" list |
| The same design costs different amounts in two calculators | Different region, instance size, operating system licence or storage type | Align region and vCPU/memory; record every assumption; expect differences and explain them |
| Bill continues after deleting the VM | Disks, snapshots, public IP, load balancer, NAT gateway were not deleted with it | After teardown, list resources by type and by `env`/`expires` tag; use the provider billing page next day |
| "Free tier" resource shows a charge | Allowance exceeded, free period ended, or a service outside the free list | Read the free-tier page for the exact service; set a budget; check the usage page |
| Cost allocation report shows a large "untagged" line | Tags not applied at creation, or the tag was not activated for billing | Enforce required tags in templates and policy; activate the tag keys; remember activation is not retroactive on some providers |
| Calculator monthly total does not match your hand maths | Hours per month assumed differently (730 vs 720 vs 744) | Use 730 for comparison; some tools use actual days |
| Surprise at the end of a trial | Credits expired or a non-credit-eligible service was used | Put the expiry date in a calendar; check which services draw down credits |

## 10. Best practices

- **Estimate before you build**, with a written list of meters, assumptions and omissions; re-estimate after the first real month.
- **Create the budget and the alert before the first resource**, and send it to a mailbox someone reads.
- **Tag at creation** with a small required set (`app`, `env`, `owner`, and `expires` for anything temporary).
- **Match the commercial model to certainty**: on-demand while learning, commitments only for load that has run steadily for months, spot only for interruptible work.
- **Prefer cheap defaults, expensive by exception**: single zone for dev, no NAT for dev when private endpoints or public egress with firewall rules suffice, short log retention.
- **Hunt idle and orphaned resources weekly**: unattached disks, old snapshots, unused addresses, empty load balancers, stopped VMs that still hold disks.
- **Quote prices with a date and region**, and never hard-code a price in documentation without that context.
- **Track a unit cost** (cost per 1,000 orders) so growth and waste can be told apart.

## 11. Knowledge check

Answers are in [`../exercises/L24_answers.md`](../exercises/L24_answers.md).

1. **(Multiple choice)** Which pricing dimension best describes a 200 GB block disk that is billed whether or not the VM using it is running?
   a) Requests  b) Capacity (GB-months)  c) Data transfer  d) Spot
2. **(Multiple choice)** In the usual cloud model, which data movement is typically free?
   a) Internet egress  b) Cross-region replication  c) Ingress from the internet  d) NAT gateway processing
3. **(Conceptual)** A NAT gateway has two charges. Name them and say which one still bills when no traffic flows.
4. **(Calculation)** Using the Examplecloud prices in section 5.3, compute the monthly cost of one small VM (730 hours), a 100 GB block disk, one public IPv4 address (730 hours) and 50 GB of egress.
5. **(Scenario)** A colleague deleted a test VM but the bill did not drop. List four resource types you would check, in order of likelihood.
6. **(Conceptual)** Explain in two sentences why a monthly budget alert does not by itself stop spending, and name one additional control.
7. **(Scenario)** Your estimate for the two-zone design is 388.20 and orders are 150,000 a month. Next month orders double and the bill rises to 450. Is the system more or less efficient per order? Show the numbers.
8. **(Practical)** A new AWS account holder says "the free tier lasts twelve months". Describe what you would check and what you would tell them, given DEP-17.
9. **(Conceptual)** Give one case where a commitment discount is the wrong choice and one where it is the right choice for Brewbase.
10. **(Scenario)** Two calculators give 300 and 340 for "the same" design. List three assumptions that could explain the gap.

## 12. Practical assignment

**Scenario.** The Brewbase owner asks you for a one-page cost comparison before approving the move from the single VM to a two-zone design.

**Task.** Using the lab files:

1. Price both designs with the helper and the Examplecloud prices, then price both in **one** real calculator of your choice (the lab asks for all three; at least one is enough for this assignment).
2. Write a half-page note listing the three largest cost drivers of the two-zone design, the hidden costs you found (NAT, idle balancer, public IPv4, snapshots, logs, cross-zone), and the **cost per 1,000 orders** for each design.
3. Propose the required tag set and a budget with two alert thresholds.

**Acceptance criteria.**

- Both designs have an itemised estimate with region, date, instance size and all assumptions written down.
- At least five of the six hidden-cost categories are named and located in an estimate.
- Cost per 1,000 orders is computed for both designs with the formula visible.
- The note states what is omitted from the estimate (taxes, support, data transfer you did not model).
- The tag set has at least `app`, `env`, `owner`; the budget has an actual and a forecast alert.

Hints: [`../exercises/L24_hints.md`](../exercises/L24_hints.md). Reference solution: [`../exercises/L24_solution.md`](../exercises/L24_solution.md).

## 13. Lesson summary

- Cloud bills are the sum of many meters; each meter multiplies a quantity by a unit price for a pricing dimension: time, capacity, requests, GB-months, data transfer or a fixed fee.
- Time, capacity and fixed fees bill even when nothing happens; this is where idle cost lives.
- On-demand is flexible and costly per hour, commitments trade flexibility for a lower rate, spot trades reliability for the lowest rate.
- Ingress is usually free; egress, cross-zone and NAT processing are not, and NAT also has an hourly fee. Load balancers, public IPv4 addresses, snapshots and logs are the classic hidden costs.
- Free tiers differ in kind (always-free, time-limited, credits) and change; for new AWS accounts the model became credit-based in 2025 (DEP-17). Always read the current terms and set a budget first.
- Tags make bills attributable and budgets make surprises small; both belong in day one, not in month three.
- Divide the bill by a business unit, such as orders, to see efficiency. Always verify prices on the provider's current page.

## 14. Further learning

Optional. This lesson is complete without these.

- [Introduction to FinOps (free course)](https://learn.finops.org/introduction-to-finops) (FinOps Foundation): the vocabulary and roles around cloud cost; free with registration.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the cost optimisation pillar gives review questions for the same ideas.
- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): vendor-neutral explanations of CDNs and egress, useful context for the data-transfer discussion.
