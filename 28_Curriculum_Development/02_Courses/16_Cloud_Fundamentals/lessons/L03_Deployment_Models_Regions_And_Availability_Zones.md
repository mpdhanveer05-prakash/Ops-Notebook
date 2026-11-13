---
id: C16-L03
course: C16
module: C16-M1
title: Deployment models, regions and availability zones
level: beginner
type: mixed
estimated_minutes: 105
prerequisites: [C16-L02]
environment: local
cost: "Free"
tools: ["curl 7.x or newer (Linux, macOS, Git Bash on Windows)", "traceroute (Linux/macOS) or tracert (Windows), optional", "Bash for the lab scripts", "A web browser to read public pricing pages"]
diagrams: [C16-D03]
labs: [C16-LAB03]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Deployment models, regions and availability zones

## 1. Lesson introduction

Brewbase's owner asks a question that sounds simple: "Where will our data actually be?" The honest answer in the cloud is "in a data centre you can name, in a country you chose, in a building that is one of several". Two of the owner's migration goals depend on this answer. **Surviving the loss of the building** means the system must not live in only one building. **Keeping customer data in India** means the choice of country is a business and legal decision, not an afterthought.

Cloud providers describe where things are with a small vocabulary: **regions**, **availability zones** and **edge locations**. And companies describe *who runs the cloud for them* with another small vocabulary: **public**, **private**, **hybrid**, **multi-cloud** and **community**. This lesson teaches both vocabularies and one practical skill: **measuring** how far away a region really is from your users instead of guessing, then combining that measurement with legal, availability and price facts into a **region decision record**.

You will also meet a theme that recurs in cloud work: the numbers that decide a design (latency, price, which services a region offers) are facts you must look up and measure yourself. They change over time. A table printed in a book, including this one, can be out of date by the time you read it.

**The problem this lesson solves:** choosing a region by habit ("everyone uses US East") can put Brewbase's data in the wrong country, add avoidable delay to every order, or leave the system in one building. A short, evidence-based decision avoids all three.

## 2. Prerequisites

- [C16-L02](L02_Service_Models_And_The_Shared_Responsibility_Line.md): service models and shared responsibility.
- Latency, round-trip time and what a CDN does (C04): section 4.4 refreshes it.
- DNS and what "resolving a name to an IP address" means (C04).
- For the lab: Bash with `curl` (Linux, macOS, or Git Bash on Windows) and an internet connection. No cloud account is needed.

**Self-check:**

1. What does a round-trip time (RTT) of 40 ms mean? (A message goes to the remote system and a reply returns in 40 ms.)
2. What does a CDN do? (It caches content on servers close to users so requests are answered nearby.)
3. Which Brewbase goals from C16-L01 relate to location? (Surviving the loss of the building; data stays in India.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare public, private, hybrid, multi-cloud and community deployment models for a stated business constraint.
2. Explain how regions, availability zones and edge locations differ as failure and latency domains.
3. Measure network latency from your location to several provider regions and use the result in a region choice.
4. Justify a primary region for Brewbase using latency, data-residency, service availability and price.

## 4. Conceptual explanation

### 4.1 Deployment models: who runs the cloud and for whom

NIST describes four deployment models, and industry adds a fifth (multi-cloud) that is really a pattern of using the others.

| Model | Who owns and operates it | Who uses it | Typical reason to choose it |
|---|---|---|---|
| **Public cloud** | A provider, selling to anyone | Any customer, sharing the provider's pool | Fast start, no hardware to buy, wide service range |
| **Private cloud** | One organisation (or a provider building it exclusively for that organisation) | That organisation only | Strict control, special regulation, existing hardware |
| **Hybrid cloud** | A combination of private (or on-premises) and public, connected so workloads and data can move or be used together | One organisation | Keep some data on-site while using public services; migrate gradually |
| **Community cloud** | Shared by several organisations with a common concern (for example, public bodies with the same compliance rules), run by them or a third party | That community | Shared compliance needs and cost |
| **Multi-cloud** | Using services from **two or more** public providers | One organisation | Avoid dependence on one provider, use a best-of-breed service, meet a customer demand |

Match the model to a **constraint**, not to fashion:

- "We must keep the point-of-sale terminals working if the internet fails": a **hybrid** design where a small local service in each shop syncs with the cloud.
- "A regulator requires that this data never leaves infrastructure we control": **private** cloud or on-premises.
- "Several hospitals with identical compliance rules want shared infrastructure": **community**.
- "We just need to launch Brewbase's web ordering fast, in India, with no hardware": **public**.

**Multi-cloud is a strategy, not a default.** Running on two providers doubles the skills the team needs, the security and identity set-up, the billing, and the places for configuration drift. It reduces one risk (dependence on one provider) and adds several others. It is justified by a specific need, for example a regulatory requirement for provider diversity or an acquired company already on another provider. C20 treats it in depth. For Brewbase, whose team is two engineers, "public cloud with one provider, designed so that leaving is possible" is the sensible start.

### 4.2 Regions

A **region** is a geographic area where a provider operates data centres, usually named after a city or area plus a code (for example, a Mumbai region and a Hyderabad region both exist at several providers; the names and codes differ per provider). Important properties:

- **Regions are separate.** A region has its own control-plane endpoint, its own capacity and its own failures. By design, most services keep your data in the region where you created it unless you configure otherwise, and an outage in one region does not by itself take down another. (A few services are global and some control-plane parts are shared; read the service documentation.)
- **A region is a choice you make for each resource.** When you create a VM or a database you pick its region. Resources in other regions are invisible unless you look there, which is why a "missing" resource is often just a different region selected in the console (C16-L04).
- **Regions differ in what they offer.** New services and instance types usually launch in a few regions first and arrive in others later. A region that is nearest may not yet have the service you need.
- **Regions differ in price**, sometimes noticeably, for the same service.
- **Regions differ in distance**, and distance sets a minimum latency (section 4.5).

### 4.3 Availability zones

An **availability zone (AZ)** is a location *inside* a region with its own independent power, cooling and networking. Zones in a region are connected by fast, low-latency links. Providers use "zone" for one or more discrete data centres that are close enough to each other for synchronous replication but far enough that a local failure such as a fire or a power cut normally affects one zone only. How many zones a region has, and how far apart they are, differs per provider and per region; Azure and Google use similar concepts with their own names and have some regions that do not offer zones, so always check the region.

Why zones matter: a single server is a point of failure, and so is a single zone. A design that runs `orders-api` in two or three zones behind a load balancer, with the database replicated across zones, survives the loss of one building. That is the mechanism behind Brewbase's goal of surviving the loss of the building (at the zone level; a whole-region failure is a rarer, bigger problem covered in C16-L14).

**Failure domains, smallest to largest.** A *failure domain* is a set of things that can fail together.

| Failure domain | Example failure | Defence |
|---|---|---|
| Process or instance | Crash, bad deploy | Restart, health checks, multiple instances |
| Host or rack | Hardware fault | Spread instances across hosts (provider handles placement) |
| Availability zone | Power or cooling loss, local network failure | Run in two or more zones |
| Region | Rare large outage, regional service failure, natural disaster | Backups and standby in another region |
| Provider or account | Billing lock, compromised account, global control-plane problem | Separate accounts, backups outside the account, exit plan |

Every extra defence costs money and complexity, so pick the level that the business needs and can pay for. Using more than one zone is the standard first step; using more than one region is a bigger commitment.

### 4.4 Edge locations and points of presence

Beyond regions, providers operate many smaller sites called **edge locations** or **points of presence (PoPs)**. They hold no general-purpose servers for you. They run network and caching functions: a **content delivery network (CDN)** caches static files near users; DNS answers queries nearby; a web application firewall may inspect traffic there; some providers can run small pieces of code at the edge. The result is that a customer in a small town gets the Brewbase logo and menu images from a nearby site while the orders go on to the region.

So the three levels differ as follows.

| Level | What it is | Latency role | Failure role |
|---|---|---|---|
| Region | Many data centres across zones in one geographic area | Sets the base delay for dynamic requests (orders) | Separate control plane and capacity |
| Availability zone | An isolated location inside a region | Low-latency link to other zones in the region (single-digit milliseconds or less, check provider claims) | Independent power, cooling, network |
| Edge location | A small site close to users, for caching and network functions | Brings static content and DNS close to the user | Many sites; loss of one means a user is served from another |

Diagram C16-D03 shows the hierarchy.

```mermaid
%% C16-D03 Region availability zone and edge hierarchy
%% Used in: C16-L03. Alt text: A provider contains several regions; each region contains several availability zones, each made of one or more data centres; many edge locations sit outside the regions near users and cache content and answer DNS, passing dynamic requests back to a region.
flowchart TB
    U["Customer in a city"] --> E["Edge location (PoP)<br/>cache, DNS, firewall"]
    E -->|"cache hit: static files"| U
    E -->|"cache miss and dynamic requests"| LB
    subgraph PROV["Cloud provider"]
        subgraph R1["Region: for example Mumbai"]
            LB["Regional load balancer"]
            subgraph Z1["Zone 1 (separate power, cooling, network)"]
                DC1["Data centre(s)<br/>orders-api, database primary"]
            end
            subgraph Z2["Zone 2"]
                DC2["Data centre(s)<br/>orders-api, database standby"]
            end
            LB --> DC1
            LB --> DC2
            DC1 <-->|"low-latency link"| DC2
        end
        subgraph R2["Region: for example Hyderabad"]
            Z3["Zones with their own data centres<br/>(backup copy)"]
        end
    end
    DC1 -.->|"backups copied across regions"| Z3
```

*Figure 3. Region, availability zone and edge hierarchy (C16-D03). Regions contain zones; zones contain data centres; edge locations sit near users and pass dynamic traffic to a region.*

How to read it:

1. A customer's request first reaches an edge location nearby.
2. For static files the edge answers from its cache (cache hit) and the request never reaches a region.
3. For dynamic requests such as placing an order, the edge forwards it to the region's load balancer.
4. The load balancer spreads requests across zones; each zone has its own data centres, and the zones are linked by a fast network.
5. Backups can be copied to a second region so the data survives the loss of the first region.

**Alt text:** Customers reach an edge location that serves cached content and forwards dynamic requests to a region; each region has several availability zones made of data centres; backups are copied to a second region.

### 4.5 Data residency and sovereignty

**Data residency** is where your data is stored. **Data sovereignty** is the idea that data is subject to the laws of the country where it is held (and sometimes of the country of the company that holds it). Several kinds of rule can force a choice of region:

- **Privacy laws** that restrict moving personal data abroad. In India, the **Digital Personal Data Protection Act, 2023 (DPDP Act)** governs the processing of digital personal data. As this lesson was written, the Act and its implementing rules were being brought into force in stages, and its approach to transfers outside India is to allow them except to countries the government restricts, rather than to require all data to stay in India. Because the rules and their dates are changing, **verify the current text and any notified rules** with a legal adviser or the official sources before you rely on any summary.
- **Sector rules.** Some regulators (for example in banking and payments) have their own, sometimes stricter, localisation requirements for certain data. These can be stricter than the general privacy law.
- **Contracts.** A customer, a partner or an enterprise policy may require data to stay in a named country.
- **Reputation.** Even where it is legal to store customer data abroad, some businesses choose to keep it local.

Brewbase's goal, "customer data stays in India unless a reason is documented", is an example of the last two: a business policy with an explicit exception process. Keeping it also means checking **every place data goes**, not only the primary database: backups, logs, analytics exports, e-mail services and support tools can quietly move personal data to another region. A region choice therefore also fixes the *backup region*: if the primary region is Mumbai, a second Indian region is the natural backup target to stay inside the policy.

Residency is a **design constraint, not a feature of the provider**. A provider can give you the choice of region and tools to keep data there; making sure nothing is configured to leave is your responsibility (shared responsibility from C16-L02: data and configuration are yours).

### 4.6 Service availability differs per region

Providers launch new services, instance families and features in selected regions first. Two practical consequences:

1. **Check that the services you need exist in the candidate region.** Each provider publishes a region-and-service availability table or tool. If Brewbase's design needs a managed PostgreSQL version, a managed message broker and a container platform, confirm all three exist in the regions you are considering, in the form you need.
2. **Check capacity and quotas.** A new account may have lower default limits in some regions than in others.

Write down the date you checked. Availability tables change, and a decision record without a date cannot be audited later.

### 4.7 Latency: physics, measurement and what it tells you

Network delay has a floor set by the speed of light in glass. Light in optical fibre travels at roughly two-thirds of its speed in a vacuum, about 200,000 km per second, or roughly 5 microseconds per kilometre one way. A **round trip** over 1,000 km of fibre therefore needs at least 2 x 1,000 / 200,000 = 0.010 s = **10 ms**. Real paths are longer than straight lines, and every router, switch and firewall adds a little.

Some illustrative minimum round-trip times from Mumbai, using straight-line (great-circle) distances computed with Python and the 200,000 km/s figure. Real measured RTTs are always higher.

| To | Straight-line distance (about) | Physical minimum RTT |
|---|---|---|
| Hyderabad | 620 km | 6 ms |
| Singapore | 3,900 km | 39 ms |
| Frankfurt | 6,500 km | 65 ms |
| Northern Virginia (US) | 12,900 km | 129 ms |

Use these numbers to sanity-check a measurement. If someone reports 10 ms from Mumbai to Singapore, the measurement is wrong: it cannot be faster than the physics, so you probably measured an edge location, not the region.

**What a user feels** is a sum of delays: DNS lookup, the TCP handshake (one round trip), the TLS handshake (one or two more round trips), the request and response (one more), plus server time. A page that needs five sequential requests across 130 ms RTT spends over 650 ms in the network alone. That is why static assets belong on an edge location nearby and why chatty APIs are expensive over long distances.

**How to measure with `curl`.** `curl` can print timing for each phase with the `-w` (write-out) option:

```bash
curl -s -o /dev/null -w "dns=%{time_namelookup} connect=%{time_connect} tls=%{time_appconnect} total=%{time_total}\n" https://example.com/
```

- `time_namelookup`: seconds until the name was resolved.
- `time_connect`: seconds until the TCP connection was established. This is about one network round trip plus the other side's response, so it is the best simple proxy for RTT.
- `time_appconnect`: seconds until the TLS handshake completed.
- `time_total`: the whole request.

One sample is noise. Take at least five and use the **median**. The first request can be slower because of DNS and connection set-up, and a single slow packet can inflate an average, which is why the median is more robust than the mean.

**Caveats you must keep in mind:**

- You measure *your* path from *your* network at *this* moment. A learner in Chennai and one in Delhi will see different numbers.
- Some provider endpoints are served through **global front doors** (anycast or edge networks), so a measurement may show the distance to a nearby edge, not to the region itself. A number that violates the physics floor above is the sign.
- A measurement to a public service endpoint says how far the region is from you today, not how fast your application will be. Orders travel from the shop's tablet, not from your laptop.

`traceroute` (`tracert` on Windows) lists the routers along the path with their delays. It is useful to see *where* delay appears (for example, a long jump across an ocean) but many networks block or deprioritise its probes, so treat missing hops as normal.

### 4.8 Region pricing differences

The same service can cost different amounts in different regions, because of local costs for land, power, networking and taxes, and because of demand. The difference may be a few percent or considerably more, and cheaper regions are not always the nearest ones. Moving data between regions or out to the internet is usually billed per gigabyte, so putting the database in one region and the application in another can add an ongoing data-transfer charge. For the region decision, compare the *services you will actually use* using each provider's public pricing page or calculator, and record the date. **Do not rely on any price quoted in a course, forum post or older document.**

## 5. Architecture and working principles

### 5.1 What "region" means in the API

Every provider's API is organised by region. In AWS, the service endpoints have the region in the host name (for example a database service endpoint carries the region code), and the CLI has a default region setting. In Azure, a resource is created at a location inside a subscription and resource group. In Google Cloud, resources live in a project and are placed in a region or zone. A mistake with defaults is the most common reason that "my resource disappeared": the console or CLI is simply set to another region (C16-L04).

### 5.2 How zone placement works

When you ask for a VM you may name the zone, or let the provider choose. For high availability you deliberately put copies in **different zones**, and a **load balancer** (or a managed database with a standby) spreads traffic or fails over between them. The cost: traffic between zones may be billed per gigabyte and adds a small amount of latency, so keep chatty components together where you can and replicate only what must survive.

### 5.3 Combining the factors

A region decision combines four kinds of evidence, which you will record in the lab:

1. **Legal and policy**: residency requirement, sector rules. These are **gates**: a region that fails them is out.
2. **Service availability**: every needed service exists there. Also a gate.
3. **Latency**: measured, from where users and shops are.
4. **Price**: for the services in the design.

Gates first, then weigh latency and price. A region that is cheap but fails the residency gate is not an option.

## 6. Real-world engineering examples

Illustrative scenarios.

**Example 1: the surprise bill from data transfer.** A team puts its application in one region because it is cheap and its database in another because "that is where the data was". Every request now crosses a long link, the app is slow, and the monthly bill has a large "data transfer" line nobody had budgeted. Moving the app next to the database removed both the delay and the charge.

**Example 2: the service that was not there.** A team designed around a managed service that turned out to be available only in a few regions, none inside the required country. They found out after drawing the whole architecture. A ten-minute check of the availability table at the start would have saved the redesign.

**Example 3: the single-zone database.** A company ran everything in one zone "because the console defaulted to it". A power problem in that zone made the whole system unavailable for hours although the provider's region as a whole was fine. Placing a standby in a second zone is a configuration choice, not a given.

**Example 4: hybrid at the shop.** A retail chain's shops keep a small local server so that selling continues if the internet is down, and the server syncs orders to the cloud when the link returns. The design is hybrid: part on-premises, part public cloud, chosen because a shop cannot stop selling while the line is repaired.

## 7. Technical demonstration

All commands run on Linux, macOS or Git Bash on Windows with internet access. They create nothing in any account.

### 7.1 One timing sample

```bash
curl -s -o /dev/null -m 10 \
  -w "http=%{http_code} dns=%{time_namelookup} connect=%{time_connect} tls=%{time_appconnect} total=%{time_total}\n" \
  https://dynamodb.ap-south-1.amazonaws.com/
```

This calls a public regional service endpoint of one provider (in the Mumbai region). It needs no account; an unauthenticated request just returns a short response. Expected shape of output (your numbers will differ):

```text
http=200 dns=0.021 connect=0.080 tls=0.140 total=0.210
```

If you see `http=000`, there was no connection (offline, firewall or proxy): see section 9.

### 7.2 Five samples and the median

```bash
for i in 1 2 3 4 5; do
  curl -s -o /dev/null -m 10 -w "%{time_connect}\n" https://dynamodb.ap-south-1.amazonaws.com/
done | sort -n | sed -n 3p
```

`sort -n` orders the five numbers; `sed -n 3p` prints the third, which is the median of five. The result is seconds; multiply by 1000 for milliseconds.

### 7.3 Comparing regions

Repeat the loop for a second region, such as `dynamodb.us-east-1.amazonaws.com`. The farther region should have the larger connect time, and neither should be below the physical floor from the table in 4.7. Optionally run `traceroute -m 20 dynamodb.ap-south-1.amazonaws.com` (Linux, macOS) or `tracert -h 20 dynamodb.ap-south-1.amazonaws.com` (Windows) to see the hops; some will show `* * *`, which only means that router does not answer probes.

## 8. Hands-on lab

**C16-LAB03: Choose a home region for Brewbase from measurements** (tier: local, free, about 90 minutes, automation: partial). Instructions: `labs/LAB03_Choose_A_Home_Region_For_Brewbase_From_Measurements/README.md`.

You will time HTTPS requests to published regional endpoints of **two** providers (a list is supplied; you may add more), save the median in a table, add residency and price notes that you look up on the providers' public pricing pages, and write a region decision record. The measuring is scripted; the price and residency research and the decision are yours, so the lab is `partial`. The check script validates your files offline.

```bash
cd labs/LAB03_Choose_A_Home_Region_For_Brewbase_From_Measurements
bash setup.sh        # creates ~/c16-lab03 with endpoints.csv and templates
bash measure.sh      # needs internet; writes measurements.csv
# fill in region_notes.csv, write decision.md
bash check.sh
```

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `curl` prints `http=000` | No connection: offline, DNS blocked, corporate proxy, or the endpoint name is wrong | Test `curl -I https://example.com`; set `HTTPS_PROXY` if you use a proxy; check the spelling of the region code |
| A far region measures faster than a near one | Different networks, a single noisy sample, or an endpoint served from a nearby edge | Take 5 or more samples and use the median; compare with the physical floor in 4.7 |
| Measured latency below the physical floor | You measured an edge or anycast front door, not the region | Treat the figure as "distance to the nearest edge", or choose a different endpoint type |
| Numbers differ every time you run | Variation in the network | Run at several times of day; report the median and the range |
| "Resource missing" in the console | The console is set to another region or location | Check the region selector first (C16-L04) |
| Decision based on a table found online | Region and service tables change | Use the provider's current page and record the date |
| Everything in one zone | Console defaults, or "we will add a second later" | Treat a second zone as part of the design from the start |
| Backups copied to another country | Default settings or a cross-region copy chosen for convenience | List every data location, including logs and backups, and compare with the policy |

## 10. Best practices

1. **Apply the gates first.** Residency and service availability remove regions before you compare latency or price.
2. **Measure, do not guess.** Use the median of several samples, from where your users or shops are, and compare against the physical floor.
3. **Run in at least two zones** for anything that must stay up. Single-zone is a conscious, documented exception.
4. **Choose the backup region on purpose.** It must satisfy the same residency policy as the primary.
5. **Keep data and the application that uses it together.** Cross-region chatter costs time and money.
6. **Use the edge for static content.** Let a CDN absorb images and scripts; send only dynamic requests to the region.
7. **Date every external fact.** Prices, service lists, legal summaries and free-tier terms change; a decision record cites the page and the date.
8. **Do not adopt multi-cloud without a named need.** Write the need down; if you cannot, stay with one provider.
9. **Prefer regions in which the provider has several zones** and a second region nearby for backups.

## 11. Knowledge check

Answers in `exercises/L03_answers.md`.

1. **(Multiple choice)** An availability zone is best described as:
   a) a city where the provider has an office
   b) an isolated location within a region with independent power, cooling and networking
   c) a cache site near users
   d) a pricing tier

2. **(Conceptual)** Explain the difference between a region, an availability zone and an edge location in terms of what each protects against and what each speeds up.

3. **(Calculation)** Two data centres are 2,400 km apart in a straight line. What is the minimum possible round-trip time through optical fibre at 200,000 km/s? Why will the real figure be higher?

4. **(Scenario)** Brewbase has shops in Pune and Chennai. A learner measures median connect times of 18 ms to a Mumbai region and 14 ms to a Hyderabad region from Pune. Is that plausible? What would you check before concluding that Hyderabad is nearer to Pune?

5. **(Scenario)** A hospital group in one country, all bound by the same health-data rules, wants shared infrastructure run for them by a third party. Which deployment model fits, and why not public?

6. **(Conceptual)** Give three reasons why "multi-cloud" is not a good default for a two-person team.

7. **(Scenario)** The owner says: "Customer data must stay in India." List five places, other than the primary database, where data might be stored or sent.

8. **(Practical)** Using `curl -w`, take five connect-time samples to any public HTTPS endpoint and report the median and the range. Paste the command and output.

## 12. Practical assignment

**Scenario.** Brewbase needs a home region and a backup region.

Complete **C16-LAB03** and deliver a **region decision record** (`decision.md`) containing:

1. The measured table: at least **six regions** from at least **two providers**, with median connect time in ms (five or more samples each) and the date and your location (city level).
2. For each candidate: residency (inside India yes or no), whether the three services Brewbase needs (managed PostgreSQL, container platform, object storage) exist there, with the date and the page you checked, and a price note for one reference service from the public pricing page.
3. A decision: a primary region and a backup region (inside India), with the reasoning that applies the gates first and then latency and price.
4. Two risks and what you will do about them, and what would make you revisit the decision.
5. One sentence on deployment model (why public, and why not multi-cloud for now).

**Acceptance criteria:** at least six numeric measurements; each candidate has non-empty residency, services and price-note fields; the decision names a primary and a backup region that are both marked residency=yes; the decision cites at least one measured number; `bash check.sh` passes. Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- Deployment models: public, private, hybrid, community and multi-cloud. Choose by constraint. Multi-cloud is a strategy that needs a named reason.
- A region is a separate geographic area; zones inside it have independent power, cooling and networks; edge locations near users cache content and answer DNS.
- Failure domains grow from process to host to zone to region to provider. Choose the level of protection the business needs.
- Residency is a design constraint covering backups and logs as well; privacy law (such as India's DPDP Act 2023) and sector rules may apply, and must be verified from current sources.
- Services, quotas and prices differ per region; check and date them.
- Latency has a physical floor (about 10 ms of round trip per 1,000 km of fibre). Measure with `curl -w`, take the median of several samples, and watch for measurements that beat the floor.
- Decide with gates first (legal, services), then latency and price, and record the evidence.

**Next:** C16-L04 opens a cloud account safely, with MFA, a budget and a working CLI.

## 14. Further learning

All optional.

- **AWS, Azure and Google Cloud region and availability pages**: each provider publishes current lists of regions, zones and services per region; search for "[provider] regions and availability zones".
- **Cloudflare Learning Center** (Cloudflare): clear explainers on CDNs, DNS and latency. https://www.cloudflare.com/learning/
- **Google Cloud Architecture Center**: reference architectures with zonal and regional designs. https://docs.cloud.google.com/architecture
- **AWS Well-Architected Framework**, Reliability pillar: failure domains and multi-zone design. https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html
