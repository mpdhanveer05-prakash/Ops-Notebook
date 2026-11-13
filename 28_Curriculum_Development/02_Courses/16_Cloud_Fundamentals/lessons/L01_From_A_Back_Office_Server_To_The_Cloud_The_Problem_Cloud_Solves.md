---
id: C16-L01
course: C16
module: C16-M1
title: 'From a back-office server to the cloud: the problem cloud solves'
level: beginner
type: concept
estimated_minutes: 75
prerequisites: [C01-L04, C01-L17, C04-L01]
environment: browser
cost: "Free"
tools: ["A text editor or paper for the classification exercise", "A calculator (or Python 3) for the cost comparison"]
diagrams: [C16-D01]
labs: []
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# From a back-office server to the cloud: the problem cloud solves

## 1. Lesson introduction

It is 07:42 on a Monday. Brewbase, a chain of about forty coffee shops (an illustrative company that this whole course follows), is in its busiest hour of the week. Customers tap "place order" in the app on their way to work. The orders pile up on **one tower server** in a cupboard of the head-office back office. The server was bought eight years ago. At 07:42 its disk is busy, its CPU is flat out, the web page takes 40 seconds to load, and baristas are writing orders on paper cups because the order board is blank.

The IT manager restarts the server. It comes back after nine minutes. While it was down, nobody could place an order, and nobody can say whether last night's backup is any good, because the backup is a copy to a USB drive that has never been restored.

That is not a story about bad people. It is a story about a **fixed-size system owned by one small team**: the machine has to be big enough for the busiest hour of the busiest week, it sits mostly idle the rest of the time, and when something breaks nobody else is going to replace it today. Brewbase is about to open six more shops and run a festival-season promotion. Buying a second, bigger server will not remove the root problems. It will just move them.

This lesson explains what "cloud" actually means, using the precise definition of the US standards body NIST rather than the marketing word. You will meet the five essential characteristics, compare owning hardware with renting measured capacity for a seasonal workload (with the arithmetic done in full), see why every cloud resource is created by calling an API, and learn what the cloud does **not** fix. The lesson ends with the **migration brief** that the rest of the course uses.

**The problem this lesson solves:** "cloud" is used for everything from a photo-storage app to a data centre. Without a precise definition you cannot tell what you gain, what you still have to do yourself, or whether a given offer is really cloud.

## 2. Prerequisites

- C01-L04: what a computer's parts do and why a program needs an operating system. You should be able to say what a server is.
- C01-L17: virtual machines and the hypervisor. Section 4.4 here refreshes it.
- C04-L01: that applications talk to each other over a network using addresses and ports, and that HTTP is request and response.

No cloud account is needed. This lesson has no lab; the practical work is the classification and cost exercise in section 12. The first hands-on lesson with a real account is C16-L04, and even that is optional.

**Self-check (answer before you start):**

1. In one sentence, what is the difference between a physical server and a virtual machine?
2. What is an HTTP request, and what comes back?
3. Why can two virtual machines share one physical machine without seeing each other's files?

If you cannot answer one of them, re-read the matching lesson first. Answers: a VM is software that behaves like a computer and runs on a shared physical host; a request asks a server for something (a method and a path) and the server returns a status code and a body; the hypervisor gives each VM its own virtual CPU, memory and disk and enforces the separation.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the five NIST essential characteristics of cloud computing and give a Brewbase example of each.
2. Compare capital-expense hardware ownership with metered cloud consumption for a seasonal workload.
3. Explain why every cloud resource is created through an API and what that means for automation.
4. Classify five described systems as cloud or not cloud and justify each answer.

You will meet each objective again in the knowledge check (section 11) or the assignment (section 12).

## 4. Conceptual explanation

### 4.1 Brewbase today

Here is the system we will move, written down once so every later lesson can refer to it. Brewbase's components are the ones in the course reference application:

| Component | What it does | Where it runs today |
|---|---|---|
| `web` | React front end served by NGINX | the back-office server |
| `orders-api` | Node.js API that creates and reads orders | the back-office server |
| `inventory-api` | .NET API for stock levels | the back-office server |
| `worker` | Python process that reserves stock after an order | the back-office server |
| `postgres` | Database for orders and inventory | the back-office server |
| `cache` | Valkey cache for the menu | the back-office server |
| `queue` | RabbitMQ for the `order.placed` event | the back-office server |

Everything shares one machine. The facts that matter (all illustrative, chosen for this course):

- One tower server, eight years old, with two disks mirrored (RAID 1). RAID protects against one disk failing. It does **not** protect against a deleted table, a fire or ransomware.
- Traffic is spiky. In the 07:30 to 09:30 window the order rate is about six times the rate in mid-afternoon. During the yearly festival promotion the weekly load rises to about six times its normal level for two weeks.
- Backups are a nightly copy to a USB drive that the IT manager takes home. Nobody has ever restored from it.
- One person, the IT manager, knows how everything is set up. There is no written runbook.
- The internet connection is a single business broadband line. If the router restarts, shops cannot reach the server.

Keep that picture in your mind. Diagram C16-D01 shows it.

```mermaid
%% C16-D01 Brewbase on a single back-office server
%% Used in: C16-L01. Alt text: Customers and baristas in shops reach one back-office server over a single broadband line; that server hosts web, orders-api, inventory-api, worker, postgres, cache and queue, and its only backup is a USB drive copy that is taken home.
flowchart LR
    C["Customers (app)"] --> LINE
    B["Baristas (order board)"] --> LINE
    LINE["Single business broadband line<br/>(one router)"] --> SRV
    subgraph SRV["One tower server, 8 years old, RAID 1"]
        WEB["web (NGINX)"] --> OAPI["orders-api"]
        OAPI --> PG[("postgres")]
        OAPI --> Q["queue"]
        Q --> WK["worker"]
        WK --> IAPI["inventory-api"]
        IAPI --> PG
        OAPI --> CA["cache"]
    end
    SRV -.->|"nightly copy, never restored"| USB[("USB drive (taken home)")]
```

*Figure 1. Brewbase on a single back-office server (C16-D01). Everything that can fail shares one machine, one power supply, one network line and one backup that has never been tested.*

How to read it:

1. Customers and baristas in every shop use the same single internet line into the building.
2. The line ends at one server; there is no second server to take over.
3. Inside the server the seven components call each other as in the reference application: `web` to `orders-api`, which writes to `postgres` and publishes to the `queue`; the `worker` consumes the event and calls `inventory-api`.
4. The only protection against losing the data is a nightly copy to a USB drive.

**Alt text:** Customers and baristas reach one back-office server over a single broadband line; the server hosts all seven components, and its only backup is a USB drive copy that is taken home.

Count the **single points of failure** in the figure: the line, the router, the power supply, the server hardware, the one person who knows it, and the single backup. A single point of failure is any one thing whose failure stops the whole system. This is the problem the rest of the course addresses.

### 4.2 What "cloud" means: the NIST definition

The US National Institute of Standards and Technology publishes **SP 800-145, "The NIST Definition of Cloud Computing"** (2011). It is short, it predates today's marketing, and it is still the definition most courses, auditors and exam boards use. It says cloud computing is a model for enabling convenient, on-demand network access to a shared pool of configurable computing resources that can be rapidly provisioned and released with minimal management effort. It then lists **five essential characteristics**. A service that lacks one of them is not, in this definition, cloud.

| Characteristic | In plain words | A Brewbase example |
|---|---|---|
| **On-demand self-service** | You get resources yourself, when you want them, without raising a ticket with a person | An engineer starts a server for the festival promotion on a Tuesday afternoon, with no call to a salesperson |
| **Broad network access** | Resources are reachable over the network from many kinds of client | Baristas use tablets, managers use laptops, a script uses a command line: all reach the same service |
| **Resource pooling** | The provider serves many customers from a shared pool, assigning and reassigning resources as demand moves | Brewbase's virtual machine runs on a physical host that also serves other customers; the customer does not choose which host |
| **Rapid elasticity** | Capacity can be added and removed quickly, in some cases automatically, so it appears unlimited to the customer | Six extra copies of `orders-api` appear at 07:30 and disappear at 09:45 |
| **Measured service** | Usage is metered, and the customer pays for what is used and can see the usage | The invoice shows server-hours, gigabytes stored and requests, per component |

Two things to notice.

First, **pooling and elasticity are what make the economics work**. The provider can lend Brewbase six extra servers for two hours only because some other customer is not using them at that moment. Nobody has to own hardware sized for everyone's peak at the same time.

Second, the definition says nothing about *where* the computers are or *who* owns them. A company running its own hardware can offer cloud-like service internally (a private cloud) if the five characteristics hold. A hosting company that rents you a fixed physical server by the month with a ticket-based set-up is not cloud in this sense, although it is a perfectly good business.

Note also what the definition does not say: "cheaper". The cloud can cost less, more, or the same. Which one depends on the workload shape, which is the topic of section 4.3.

### 4.3 Capital expense versus operating expense, and fixed versus elastic capacity

Two pairs of words you will hear in every cloud conversation.

**Capital expenditure (CapEx)** is money spent up front on an asset that lasts: buying the server. It is paid before it is used, it is spread (**amortised**) over the years you expect to use it, and you pay for all of it whether you use all of it or not. **Operating expenditure (OpEx)** is money spent as you consume a service: a monthly electricity bill, or a cloud invoice that follows your usage. (How a company books these in its accounts, and the tax treatment, are finance topics that differ by country. For engineers the important point is the *shape* of the cost.)

**Fixed capacity** means that what you bought is what you have. If you need more next week you order, wait for delivery and install. **Elastic capacity** means the amount you have follows the amount you need.

The shape of the workload decides which is cheaper. Work through an illustrative example. **The prices below are made up for the arithmetic and are not any provider's real prices.**

Suppose Brewbase's order system needs:

- 4 "units" of compute for 50 weeks a year (a unit is some fixed slice of CPU and memory);
- 24 units for the 2 weeks of the festival promotion.

*Option A, own the hardware.* You must buy for the peak: 24 units. Suppose each unit costs INR 25,000 per year once amortised (purchase price spread over its life, plus power and space). Yearly cost:

```text
24 units x INR 25,000 = INR 6,00,000
```

*Option B, metered capacity.* You pay per unit-hour, for the hours you use. Suppose the price is INR 4 per unit-hour. A week has 7 x 24 = 168 hours.

```text
Normal weeks : 4 units x 168 h x 50 weeks = 33,600 unit-hours
Festival     : 24 units x 168 h x 2 weeks =  8,064 unit-hours
Total        :                               41,664 unit-hours
Cost         : 41,664 x INR 4              = INR 1,66,656
```

Metered capacity costs about 28 percent of owning (166,656 / 600,000 = 0.278). The reason is visible in a second number: owned hardware offers 24 units x 8,760 hours in a year = 210,240 unit-hours, but only 41,664 are used, so **average utilisation is about 19.8 percent**.

Now change the workload. Suppose Brewbase needed 24 units all year, flat. Metered cost: 24 x 8,760 x INR 4 = INR 8,40,960, which is **more** than the INR 6,00,000 for owning. The cloud lost, because the workload had no valley to exploit. This is why providers sell commitment discounts (you promise steady usage for one or three years in exchange for a lower rate; C16-L05 introduces them and C27 covers them in depth).

The rule to remember: **elasticity is worth money in proportion to how far your peak is above your average**. A flat, predictable, always-on workload gets little from elasticity. A spiky or seasonal one gets a lot. A workload you cannot predict at all (a new product) gets the biggest benefit, because you avoid guessing the purchase.

You can reproduce the arithmetic with Python:

```python
normal = 4 * 168 * 50
peak = 24 * 168 * 2
used = normal + peak
print(used, used * 4, 24 * 8760, used / (24 * 8760))
```

```text
41664 166656 210240 0.19817351598173516
```

### 4.4 Virtualisation: the foundation (refresher)

In C01 you met the **hypervisor**: software that divides one physical machine into several virtual machines, each with its own virtual CPUs, memory, disk and network card, isolated from the others. Cloud is built on this. The hypervisor is what makes **resource pooling** possible (many customers on one host) and what makes **rapid provisioning** possible (a new "machine" is a few files and some configuration, not a delivery from a warehouse).

Be careful with one inference: virtualisation is necessary for most cloud services but is not the same thing as cloud. Running three VMs on your own server gives you consolidation, but if getting a fourth VM needs a request to the IT manager, there is no self-service and no metering, so it does not meet the NIST definition. Containers, which you meet in C12, give a lighter form of isolation and are also used inside cloud platforms; the same distinction holds.

### 4.5 The control plane is an API

Every cloud has two halves. The **data plane** is the thing you use: your VM serving web pages, your database answering queries. The **control plane** is the system that creates, changes and deletes those things: "start a VM of this size in this place", "attach this disk", "delete that database".

The control plane is an **API**, normally HTTPS requests with JSON bodies, authenticated by a signed identity. Everything else is a client of that API:

- The **web console** (the provider's website) sends API calls when you click.
- The **command-line interface (CLI)** sends API calls when you press Enter.
- An **SDK** (a library for Python, Go, JavaScript and others) sends API calls from your code.
- **Infrastructure as code** tools (Terraform, Bicep and similar, covered in C13) send API calls from a plan.

A rough, provider-neutral picture of such a call (real URLs and parameters differ per provider):

```text
POST /instances            (HTTPS to the provider's regional API endpoint)
Authorization: <signed identity credentials>
{ "image": "ubuntu-24.04", "size": "small", "network": "brewbase-web", "tags": {"owner": "asha"} }

201 Created
{ "id": "i-0a1b2c...", "state": "pending" }
```

Three consequences follow, and they run through the whole course:

1. **Anything you can click, you can script.** There is no "manual only" part of the platform. This is what makes infrastructure as code possible.
2. **Identity is the front door.** Whoever holds valid credentials can create, change and delete anything those credentials allow, from anywhere in the world. Protecting identities (C16-L16) matters more than protecting the building.
3. **Mistakes are as fast as successes.** A script that creates 500 servers does so in minutes, and each starts billing. The same speed applies to deletion. Budgets, tags and cleanup habits (C16-L04) are part of operating a cloud, not optional extras.

### 4.6 Who provides cloud: hyperscalers, regional providers and private platforms

- **Hyperscalers** are the very large public providers with data centres on several continents and hundreds of services. The three this course uses for examples are Amazon Web Services (AWS), Microsoft Azure and Google Cloud. They are named only as examples; the ideas transfer, and where a lesson gives a provider-specific detail it names the equivalents in the other two.
- **Regional or specialist providers** (smaller companies, often national or focused on one service type) offer a narrower set of services, sometimes with a stronger local-law or price angle.
- **Private cloud platforms** are software (for example OpenStack, or the virtualisation vendors' platforms) that a company runs on its own hardware to give its own teams self-service and metering.

The **deployment models** that combine them (public, private, hybrid, multi-cloud) are the subject of C16-L03.

### 4.7 What cloud does not fix

Cloud changes who owns the hardware. It does not change these:

- **Bad architecture.** An application that keeps user sessions in the memory of one process cannot be spread across six copies, however many servers you can rent. A database that is slow because of a missing index is slow on a bigger machine too, just more expensively.
- **Missing backups and untested restores.** A provider that replicates your disk to a second building still faithfully replicates your accidental `DELETE`. Backups and restore tests remain your job (C16-L14 covers this).
- **Weak identity.** The same credential that lets your engineer create a server lets an attacker who steals it create hundreds. Cloud makes identity the most important security control.
- **Cost discipline.** Metering means a forgotten resource bills every hour. The cloud gives visibility; you still have to look.
- **Knowing your system.** An unexplained dependency on "the IT manager's laptop" survives a migration unchanged.

Treat this list as a checklist when someone says "we will move to the cloud and the problems will go away".

### 4.8 The Brewbase migration brief

Every lesson from here on refers back to this brief. Brewbase's goals for the migration, in the owner's words, are:

1. **No more 07:42 outages.** Orders must keep working at peak and through the festival promotion without buying hardware for the peak.
2. **Survive the loss of the building.** If the head-office cupboard burns down, Brewbase should be back within a few hours, losing at most about 15 minutes of orders. (Those two numbers are examples of a recovery time objective and a recovery point objective; you meet the terms formally in C16-L14.)
3. **A proven backup.** A restore must have been tested, with a date.
4. **Not one person.** The set-up must be written down as code so a second engineer can rebuild it.
5. **Predictable cost.** Brewbase wants to see and forecast what each part costs.
6. **Customer data stays in India** unless a reason is documented (C16-L03 explains why this matters).

Across the course you will place each component on the right service model (L02), pick a region (L03), build a server from a script (L05), choose compute, storage, database and network designs, secure identities, and finish with a migration plan (module 7).

## 5. Architecture and working principles

### 5.1 How one API call becomes a running server

When you ask a cloud for a VM, the provider's control plane does roughly the following. The details differ, but every provider follows this shape.

1. **Authenticate and authorise.** The request arrives at a regional API endpoint. The provider checks who signed it and whether that identity is allowed to create instances here.
2. **Validate and meter.** It checks the request (does that image exist, is the size allowed, is the account under its quota) and starts a usage record.
3. **Schedule.** A scheduler picks a physical host in the pool that has free capacity. You do not choose it.
4. **Provision.** The hypervisor on that host creates the VM, attaches a virtual disk made from the image, and connects a virtual network interface.
5. **Return and report.** The API answers immediately with an identifier and a state of "pending". A little later the state becomes "running". The meter keeps counting.

Because steps 1 to 5 are software, they finish in seconds to a few minutes. That is the mechanism behind "on-demand self-service" and "rapid elasticity".

### 5.2 Pooling and the limits of "unlimited"

Pooling means the provider holds spare capacity across many customers, but the pool is finite. Three practical consequences:

- **Quotas.** Providers cap how many resources a new account can create, to protect themselves and you from runaway scripts. The numbers differ by provider, region and account age and change over time, so always check the current quota page rather than trusting a table in a book.
- **Capacity errors.** Rarely, a region cannot place the exact VM size you ask for at that moment. The error message usually says so. Your design should tolerate it (try another size or zone).
- **Noisy neighbours.** Cheap, shared instance types can see variable performance when the host is busy. You will meet the "burstable" types that make this explicit in C16-L05.

### 5.3 Metering and the bill

"Measured service" means the platform records usage per resource and turns it into a bill. A bill line usually has four parts: **what** (VM size, storage class, request type), **where** (region), **how much** (hours, gigabyte-months, requests, gigabytes of data transferred out) and **rate**. Understanding the units is the first FinOps skill: a VM is billed per time it exists in certain states, a disk per gigabyte per month whether or not it is attached, a request-based service per million requests. In C16-L05 you will see that a *stopped* VM can still bill for its disk and its public address.

### 5.4 Self-service has guard rails: identity and quota

Self-service does not mean "anyone can do anything". The control plane enforces who may do what through **identities and policies** (C16-L16). A well-run team gives developers permission to create a test VM but not to delete the production database. The effectiveness of this separation, rather than the number of data centres, is often the difference between a safe and an unsafe cloud estate.

## 6. Real-world engineering examples

These are illustrative scenarios, not claims about named companies.

**Example 1: the seasonal retailer.** An online shop sells most of its yearly volume in two weeks. Until it moved to metered capacity it bought for the peak and ran at roughly a fifth of its capacity for fifty weeks. After the move it scales its web tier up before the sale and down after, and its largest cost is no longer idle hardware. Its new problem is different: the database does not scale out as easily as the web tier, so it needed a design change (read replicas and a cache) that the cloud did not do for it. Elasticity solved the part that was elastic.

**Example 2: the start-up that cannot predict demand.** A new app might get 200 users or 200,000 in the first month. Buying servers for the optimistic case wastes money; buying for the pessimistic one risks an outage on launch day. Metered capacity lets it start small and grow. The risk is the opposite one: a viral spike on an autoscaling service with no spending limit leads to a surprising bill. Budgets and alerts (C16-L04) and rate limits are the mitigation.

**Example 3: "we moved, and nothing improved".** A company lifts its old server unchanged into one large always-on VM. Its bill is higher than the old server's depreciation, it still has one point of failure, and its backups are still untested. The move was real, but it adopted none of the characteristics that make cloud valuable: no elasticity, no pooling advantage, no automation. This pattern is often called "lift and shift" without any change, and it explains why the course teaches architecture and operations along with the vocabulary.

**Example 4: the data centre that is cloud-like.** A large organisation runs its own platform that lets teams request virtual machines through a portal, get them in minutes, and see charge-back reports by team. It meets the five NIST characteristics inside the company. It is a private cloud, even though no public provider is involved.

## 7. Technical demonstration

No account is needed for this demonstration; you will see the idea of "infrastructure by API" using only tools you already have.

### 7.1 An API call you can read

Many public services expose a small, free, read-only HTTP API. For example `https://httpbin.org` (a public testing service, subject to availability) echoes your request. This is **not a cloud provider**, but a cloud control-plane call has the same anatomy: method, URL, headers, JSON, status code.

Linux, macOS or Git Bash on Windows:

```bash
curl -sS -X POST https://httpbin.org/anything \
  -H 'Content-Type: application/json' \
  -d '{"image":"ubuntu-24.04","size":"small","tags":{"owner":"asha"}}' | head -n 20
```

The flags: `-sS` silent but still print errors; `-X POST` the HTTP method; `-H` a header; `-d` the request body. The response is JSON that includes the body you sent under a `"json"` key. If the service is down you will get a connection error or a 5xx status; try again later or skip this demonstration, because nothing in the rest of the lesson depends on it.

### 7.2 The same idea locally, with a script as the "provider"

You can make the "create by API" idea concrete with ten lines of Python and no network at all. This tiny "control plane" keeps a list of servers and a meter. Save it as `mini_cloud.py` and run it with Python 3.12 or newer (any OS):

```python
import itertools, json, time

_ids = itertools.count(1)
servers = {}

def create(size, tags):
    sid = f"i-{next(_ids):04d}"
    servers[sid] = {"size": size, "tags": tags, "start": time.time()}
    return {"id": sid, "state": "pending"}

def delete(sid):
    s = servers.pop(sid)
    return {"id": sid, "seconds_billed": round(time.time() - s["start"], 2)}

a = create("small", {"owner": "asha"})
b = create("large", {"owner": "ravi"})
print(json.dumps(a), json.dumps(b))
time.sleep(1)
print(delete(a["id"]))
print("still running:", list(servers))
```

Expected output (the billed seconds will be about 1.0):

```text
{"id": "i-0001", "state": "pending"} {"id": "i-0002", "state": "pending"}
{'id': 'i-0001', 'seconds_billed': 1.0}
still running: ['i-0002']
```

What this toy shows: a resource is created by a function call that returns an identifier at once; usage is measured from creation to deletion; and `i-0002` is **still billing** because nobody deleted it. Real platforms are vastly more complex, but "create, meter, forget, pay" is the same loop.

## 8. Hands-on lab

This lesson has no lab, because the concepts are best checked by thinking. Practice instead with the assignment in section 12 (classification and the cost comparison). The first lab, C16-LAB02, places Brewbase components on the service-model map and needs no account.

## 9. Common mistakes and troubleshooting

| Symptom or claim | What is wrong | Better thinking |
|---|---|---|
| "Cloud is always cheaper." | Elasticity pays only when peak is well above average. A flat workload may cost more metered than owned. | Compute utilisation and compare both shapes, as in section 4.3. |
| "Cloud means someone else handles security and backups." | The provider secures the hosting layer. Identity, data, configuration and backups remain yours (C16-L02). | Write the responsibility down per component. |
| "We virtualised our servers, so we have a private cloud." | Without self-service and metering, virtualisation is consolidation. | Test the five characteristics one by one. |
| "A VM in the cloud is the same as the old server." | It is similar, but it can disappear, be resized, and bill by the hour. | Design for replacement: build from code, keep data on separate storage. |
| "We will lift and shift first and fix the architecture later." | A direct move is a valid first step but often keeps all the old weaknesses and adds a bill. | State what you will change in phase 2 and when. |
| "Autoscaling means we can ignore capacity." | Quotas, slow-scaling databases and cost limits still apply. | Load-test, set maximums and set a budget alert. |
| "Our SaaS email is cloud, so it is not our problem." | Whoever administers the identities and sharing settings is still responsible for who can read mail. | Know which settings are yours. |

**A mental checklist when something is called "cloud":** can I get it myself without a ticket? Can I reach it over the network from different devices? Is it shared infrastructure, with my slice isolated? Can I grow and shrink it in minutes? Is use measured and billed by use? Five yeses means cloud. A no tells you what you are actually buying.

## 10. Best practices

1. **Define before you decide.** When a proposal says "cloud", ask which of the five characteristics it provides and which it does not.
2. **Compare by workload shape, not by slogan.** Estimate average and peak demand before comparing a purchase to a metered price. Write the arithmetic down.
3. **Say what is not changing.** Every migration plan should list the weaknesses that move with the system (backups, identity, architecture) and who will address them.
4. **Treat the API as the product.** Prefer scripted, repeatable changes over clicking, from the first day, because the console is just one client.
5. **Protect identities first.** Before you create anything, lock down who can create it (C16-L04).
6. **Put a cost owner on every resource.** If nobody owns it, nobody deletes it.
7. **Keep the brief visible.** Goals like "restore tested" and "not one person" are the success criteria for the migration, not the number of services used.

## 11. Knowledge check

Answer without looking back, then check `exercises/L01_answers.md`.

1. **(Multiple choice)** Which of the following is **not** one of the five NIST essential characteristics?
   a) On-demand self-service  b) Measured service  c) Guaranteed lowest price  d) Rapid elasticity

2. **(Conceptual)** Explain why "resource pooling" is what lets a provider offer "rapid elasticity" economically.

3. **(Calculation)** An application needs 2 units of compute for 48 weeks and 10 units for 4 weeks. Owning costs INR 20,000 per unit-year (you must own the peak). Metered capacity costs INR 3 per unit-hour. Using 168 hours per week and 8,760 hours per year, which is cheaper, and what is the utilisation of the owned hardware?

4. **(Scenario)** A hosting company rents you a physical server by the month. Setting up a second one requires an e-mailed order and takes three working days. Is this cloud under the NIST definition? Name the characteristic or characteristics it fails.

5. **(Conceptual)** A colleague says: "In the cloud we do not need backups, the provider replicates everything." Give two reasons this is wrong.

6. **(Multiple choice)** The statement "everything you can click in the cloud console can also be done by script" is true because:
   a) the console is a separate product with its own database
   b) the console, CLI and SDKs are all clients of the same control-plane API
   c) providers offer scripting only on paid support plans
   d) scripts bypass the permission system

7. **(Scenario)** Brewbase decides to copy its server unchanged into one always-on VM in a cloud region. List three Brewbase goals from the migration brief that this does not meet.

8. **(Practical)** Run the `mini_cloud.py` from section 7.2 and change it so that `delete` also accepts an unknown id without crashing, returning `{"error": "not found"}`. Paste the changed function.

## 12. Practical assignment

**Scenario.** You are the first cloud-literate engineer at Brewbase. The owner has asked for a one-page note before she signs anything with a provider.

**Part A: classify five systems.** For each description decide *cloud* or *not cloud* under the NIST definition, and justify with the characteristics:

1. A company's web store runs on virtual machines at a large provider. Engineers add machines through a command line. The invoice is per machine-hour.
2. A university has a rack of servers with a hypervisor. Students email the IT office to get a virtual machine, which takes about a week. Costs are paid from a fixed IT budget.
3. A photo-sharing website lets anyone sign up, stores photos and charges nothing for the first 5 GB and a monthly rate beyond that.
4. A regional hosting company rents dedicated physical servers by the month with ticket-based provisioning.
5. A large retailer runs an internal platform where teams request containers through a portal, receive them in minutes and see a monthly charge-back report. Any team can request. The hardware is in the retailer's own data centres.

**Part B: cost shape.** Take Brewbase's illustrative workload from section 4.3 and change one input so that owning becomes cheaper than metered capacity. Show the arithmetic and state the break-even idea in one sentence.

**Part C: the not-fixed list.** Write five sentences, one per item in section 4.7, saying how it applies to Brewbase specifically.

**Part D: the brief.** Rewrite the six migration goals as acceptance criteria that a reviewer could check (for example "a restore of the orders database has been performed and its date and duration are recorded").

**Acceptance criteria.** Part A gives a verdict and at least one named characteristic for each of the five. Part B shows correct arithmetic with both totals. Part C refers to a named Brewbase component or fact each time. Part D has measurable criteria with a number or a yes/no test each. Hints are in `exercises/L01_hints.md`, a reference solution in `exercises/L01_solution.md`.

## 13. Lesson summary

- Brewbase's starting point is one aging server with single points of failure, spiky load and untested backups: a fixed capacity system owned by a small team.
- NIST defines cloud by five characteristics: on-demand self-service, broad network access, resource pooling, rapid elasticity and measured service. Missing one means it is not cloud in that sense.
- CapEx pays up front for capacity sized to the peak; OpEx follows use. Elasticity is worth money in proportion to how far peak exceeds average. A flat workload may be cheaper owned.
- Virtualisation is the foundation but not the definition.
- The control plane is an API; the console, CLI, SDKs and infrastructure-as-code tools are its clients. That makes everything scriptable, makes identity the front door, and makes mistakes fast.
- Cloud does not fix bad architecture, missing backups, weak identity, cost discipline or undocumented systems.
- The migration brief (no peak outages, survive building loss, proven backup, not one person, predictable cost, data in India) is the thread of the course.

**Next:** C16-L02 sorts the migration options by service model and draws the shared-responsibility line.

## 14. Further learning

All optional.

- **NIST SP 800-145, The NIST Definition of Cloud Computing** (NIST, 2011): the two-page primary source for section 4.2. Search for the title on csrc.nist.gov.
- **Cloud Native Glossary** (CNCF): plain-English definitions of cloud-native terms. https://glossary.cncf.io/
- **Tech Fundamentals** (Adrian Cantrill): a free course covering the networking, virtualisation and encryption background (registration required). https://learn.cantrill.io/p/tech-fundamentals
- **Introduction to FinOps** (FinOps Foundation): free introductory course on cloud cost vocabulary, for the CapEx/OpEx discussion (registration required). https://learn.finops.org/introduction-to-finops
