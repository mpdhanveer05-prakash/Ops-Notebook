---
id: C16-L06
course: C16
module: C16-M2
title: Choosing a compute model for each Brewbase component
level: intermediate
type: mixed
estimated_minutes: 105
prerequisites: [C16-L05, C16-L02]
environment: local-containers
cost: "Free (local Docker optional; no cloud account needed)"
tools: ["Python 3.10+ (the scripted part runs anywhere)", "Docker or a compatible container engine (optional, for the container measurement)", "Bash, curl"]
diagrams: [C16-D05]
labs: [C16-LAB06]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Choosing a compute model for each Brewbase component

## 1. Lesson introduction

The Brewbase owner asks a reasonable question: "Where should each part of the system run?" Three answers arrive at once. An engineer who loves containers says "Kubernetes for everything." A cost-conscious colleague says "functions, because you only pay when it runs." The old IT manager says "one big VM, it has always worked."

Each answer is right for some components and expensive or painful for others. A web server that serves static files, a worker that drains a queue for hours, a database that holds orders, and a nightly report that runs for forty seconds are four different problems. The cloud gives you several **compute models**, and the skill in this lesson is matching a model to a workload by asking a short list of questions: how much control do you need, what is the unit you scale, how long does the work run, what happens when it starts from cold, and what does the bill look like when nothing is happening?

**The problem this lesson solves:** choosing a compute model by fashion rather than by the workload leads to either an operations burden the team cannot carry or a bill and a limit nobody expected. You will learn to compare four models, to measure rather than guess, and to write the decision down in an **architecture decision record (ADR)** that a colleague can challenge.

## 2. Prerequisites

- [C16-L05](L05_Cloud_Virtual_Machines_And_Cloud_Init_Bootstrapping.md): VMs, sizing, cloud-init, billing states.
- [C16-L02](L02_Service_Models_And_The_Shared_Responsibility_Line.md): IaaS, PaaS and FaaS, and who is responsible for what.
- Helpful: C12-L01 (what a container is) and C15-L01 (what Kubernetes does). This lesson gives the overview; those courses give the depth.

**Self-check:**

1. In the shared responsibility model, who patches the operating system on a VM? (You do. On a function or most managed container services, the provider does.)
2. What is a container image? (A packaged filesystem plus start command that runs the same way anywhere a container engine exists.)
3. What does "stateless" mean for a service? (It keeps nothing it needs after a restart in its own memory or disk; state lives elsewhere.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare VMs, managed containers, managed Kubernetes and functions by control, scaling unit, cold start and cost shape.
2. Run the same API as a VM process and as a container and measure start time and memory.
3. Produce a decision record that assigns a compute model to each Brewbase component.

## 4. Conceptual explanation

### 4.1 The four models in one table

| | **Virtual machine** | **Managed container service** | **Managed Kubernetes** | **Function (FaaS)** |
|---|---|---|---|---|
| What you hand over | An operating system and what you install on it | A container image and CPU/memory settings | Container images plus Kubernetes manifests | Code (or an image) and a trigger |
| Who runs the OS | You (patching, hardening) | Provider | Provider runs the control plane; the worker nodes depend on the offer (managed node groups, or "autopilot" modes where the provider manages them) | Provider |
| Scaling unit | A whole VM (minutes to add) | A container copy (seconds to a minute) | A pod, and the nodes beneath (seconds to minutes) | One invocation (milliseconds) |
| Scale to zero? | No (a stopped VM is not serving) | Often yes, depending on the product and settings | Pods yes; nodes usually keep a minimum | Yes, by design |
| Cold start | Boot minutes; once running, none | Seconds when scaling from zero | Seconds for a pod; minutes if a new node is needed | Milliseconds to seconds, depending on runtime and package size |
| Limits | Instance type limits | Per-container CPU, memory, request timeout | Cluster limits; you manage them | Execution time limit per call (minutes), memory limit, payload size, concurrency limits |
| Cost shape | Per second or hour while it exists, busy or idle | Per second of allocated vCPU and memory while running | Nodes while they exist, plus a control-plane fee on some providers | Per request plus per GB-second of execution; nothing when idle |
| Operational burden | Highest: patching, scaling, process supervision | Low to medium | Highest among managed options: upgrades, networking, add-ons, policies | Lowest for the infrastructure, but you must design for the limits |

Service names differ by provider (for example AWS Lambda, Azure Functions and Google Cloud's function and Cloud Run products for functions; AWS Fargate with ECS, Azure Container Apps and Google Cloud Run for managed containers; EKS, AKS and GKE for managed Kubernetes). Products and limits change every year, so **take names and numbers from the provider's current documentation**, and use the table above as the stable idea: *what do I hand over, what is the unit that scales, and what do I pay when it is idle?*

### 4.2 Scaling unit and granularity

The **scaling unit** is the smallest piece you can add or remove to follow demand.

- A VM is a coarse unit: adding one takes minutes and you pay for all of it. To handle the lunch peak you add VMs ahead of time or wait for the autoscaler.
- A container copy is smaller: a few hundred MB of memory, started in seconds. You can run many on one host, and a managed service places them for you.
- A function invocation is the finest: each request may run in its own sandbox, and a burst of 1,000 requests can become 1,000 parallel executions (up to concurrency limits).

Finer granularity means closer tracking of demand and less paid-for idle capacity, but also more moving parts, more cold starts and more provider-specific behaviour. **Scale to zero** means the service can run no copies at all when there is no traffic, so the idle bill is nearly nothing; the price is a cold start when the first request returns.

### 4.3 Cold starts, time limits and statelessness

A **cold start** is the extra delay when a new copy must be created before it can answer: pulling the code or image, starting the runtime, loading configuration and opening connections. After that the copy is "warm" and answers quickly. For a function, a cold start can be tens of milliseconds for a small compiled or interpreted function or seconds for a large package with a heavy runtime. For a container, it includes the image pull and the application's own startup (in this lesson's lab you measure the application part yourself). The honest answer to "how long is a cold start?" is: measure your own workload, in your own region, with your own package size.

Functions come with rules that shape the design:

- **Execution time limit.** Each invocation must finish within a limit (the limit differs by provider and product, and for some it is configurable up to minutes; a few products allow longer). Work that takes an hour cannot be a single function call.
- **Statelessness.** You must not rely on memory or local disk surviving between invocations; two invocations may run on different machines. Keep state in a database, cache or object store.
- **Concurrency limits.** Providers limit how many copies run at once per account or region (often adjustable on request).
- **Connection management.** Hundreds of parallel copies each opening a database connection can overwhelm PostgreSQL, so you need a connection pool or proxy in front.

Containers on a managed service are less restricted but still expect statelessness, because instances are replaced and scaled freely.

### 4.4 Cost shape: always-on, per-second, per-request

Cost has a **shape** that depends on how the work arrives:

| Shape | Examples | Cheap when | Expensive when |
|---|---|---|---|
| **Always-on** (you pay by time while it exists) | A VM, a Kubernetes node, a container with a minimum of one copy | The resource is busy most of the time | It sits idle: the bill is the same at 3 a.m. |
| **Per-second of allocation** | A container service billed on vCPU-seconds and GB-seconds while copies run | Traffic is spread out or sleeps part of the day | The load is flat all day (an always-on VM is usually cheaper) |
| **Per-request** | Functions: price per million requests plus GB-seconds | Traffic is low or spiky | Traffic is steady and high: per-request prices add up past the price of a VM |

The break-even point between "pay per request" and "pay for a machine" is simple arithmetic, which section 5 works through with invented prices so that you can practise the method; real prices come from the provider's calculator (C16-L24).

### 4.5 Long-running workers, queues and event-driven functions

Brewbase's `worker` consumes `order.placed` events from RabbitMQ. Compare two designs:

- **A long-running worker** (a container or VM) holds a connection to the queue, takes a message, processes it, and repeats. It scales by running more copies when the queue grows. It suits steady throughput and work that needs a persistent connection, a warm cache or more than a few minutes.
- **An event-driven function** is started by the platform for each message (or batch) from a managed queue. You write only the handler; the platform scales and stops it. It suits sporadic, short, independent tasks: send a notification, generate a nightly report, resize an image.

A rule of thumb: **steady and long-running means a worker; sporadic and short means a function.** RabbitMQ itself is a stateful broker with long-lived connections, so on most clouds you either run it yourself (a VM, with all the burden that implies) or switch to the provider's managed queue and accept a change in the code.

### 4.6 Decision trees, and why "Kubernetes for everything" is not a default

Diagram C16-D05 is a decision tree for one component at a time.

```mermaid
%% C16-D05 Compute model decision tree
%% Used in: C16-L06. Alt text: A decision tree starts with a component and asks whether it holds state, whether it runs for short event-driven bursts, whether it needs a custom operating system or kernel settings, and whether the team already runs many services; the answers lead to a managed service, a function, a virtual machine, a managed container service or managed Kubernetes.
flowchart TD
    START(["Component to place"]) --> Q1{"Does it hold state that must survive replacement, for example a database?"}
    Q1 -->|"yes"| MS["Managed service (managed database, cache or queue)"]
    Q1 -->|"no"| Q2{"Short, event-driven work, under the time limit, tolerant of a cold start?"}
    Q2 -->|"yes"| FN["Function (per-request billing, scale to zero)"]
    Q2 -->|"no"| Q3{"Needs a custom OS, kernel settings, special drivers or a licensed appliance?"}
    Q3 -->|"yes"| VM["Virtual machine (full control, you patch it)"]
    Q3 -->|"no"| Q4{"Many services, many teams, and staff who can run a cluster?"}
    Q4 -->|"yes"| K8S["Managed Kubernetes (rich scheduling, high operational burden)"]
    Q4 -->|"no"| CS["Managed container service (container as the unit, scale by copies)"]
    MS -.-> NOTE["Revisit when cost or limits no longer fit"]
    FN -.-> NOTE
    VM -.-> NOTE
    K8S -.-> NOTE
    CS -.-> NOTE
```

*Figure 5. Compute model decision tree (C16-D05). Ask the questions in order for each component, not once for the whole system.*

How to read it:

1. Start with one component, not the whole application.
2. If it holds state that must survive replacement, prefer a managed service, because state is where the operational burden and the risk are concentrated.
3. If the work is short, event-driven and tolerates a cold start, a function fits.
4. If it needs things only a full operating system provides, use a VM.
5. If the team runs many services and has the skills, managed Kubernetes pays for its complexity.
6. Otherwise the plain managed container service is the usual answer for a stateless API.
7. Every answer is provisional: write down when you would revisit it.

*Alt text: a decision tree that asks about state, short event-driven work, a custom operating system and the number of services, and ends in a managed service, a function, a VM, managed Kubernetes or a managed container service.*

Why is "Kubernetes for everything" not a default? Kubernetes is a platform for running many services with shared scheduling, networking and policy. That power has a price: upgrades, add-ons (ingress, certificates, monitoring), networking and security policy, and on-call expertise. With three stateless services and a team of three it solves problems you do not have. It is the right answer when the number of services, the number of teams or the need for portability and fine scheduling control justifies a platform. "Everything on one VM" and "everything as functions" have the same flaw in opposite directions: one answer applied to every workload.

### 4.7 Architecture decision records

A choice like this is only useful if the reasons are recorded, because six months later nobody remembers why. An **architecture decision record (ADR)** is a short text document, stored in the repository next to the code, for one decision. A common format (the one used in this course):

```text
# ADR 0001: Title as a decision
Status: proposed | accepted | superseded by ADR NNNN
## Context        what forces the decision: workload, constraints, numbers
## Decision       what we chose, stated plainly
## Alternatives considered   what else, and why not
## Consequences   what gets easier, what gets harder, when to revisit
```

Rules that make ADRs useful: one decision per record; write the alternatives you rejected, because that is the part that stops the next person reopening the argument; cite evidence (measurements, prices) rather than opinion; never edit an accepted ADR, write a new one that supersedes it. C16-L26 returns to ADRs in the context of architecture reviews.

## 5. Architecture and working principles

### 5.1 Placing every Brewbase component

Brewbase (see the reference application) has seven components. Apply the decision tree to each one; the answers below are a reasonable starting point, not the only valid one.

| Component | State? | Work pattern | Walk through the tree | Starting choice |
|---|---|---|---|---|
| `web` | No (static files) | Many small requests, spiky | Not stateful, not event work, no custom OS, small team | Static files on object storage plus CDN later; until then a container behind a load balancer |
| `orders-api` | No (state is in PostgreSQL) | Steady plus a lunch peak, latency-sensitive | Not stateful, not short event work (a steady API), no custom OS | Managed container service |
| `inventory-api` | No | Called by the worker, moderate | Same as `orders-api` | Managed container service |
| `worker` | No | Steady consumption of a queue, tasks may take seconds | Long-running consumer, scaled on queue length | Container worker; a function only if the tasks are short and the queue is managed |
| `postgres` | **Yes** | Constant, needs backups and failover | State, so managed service | Managed PostgreSQL (C16-L14) |
| `cache` | Soft state | Constant, small | State, so managed service | Managed Valkey/Redis-compatible service |
| `queue` | **Yes** (messages) | Constant | State, so managed service | Managed broker or provider queue, accepting a code change |

And the nightly "sales report" job, a new component: it runs for about 40 seconds once a day, so it is short, event-driven and tolerant of a cold start. That is a **function** (or a scheduled container job).

### 5.2 Worked cost comparison with invented prices

The prices below belong to an invented "Examplecloud" so that nobody mistakes them for a real provider's price list. They are shaped like typical price lists: a VM per hour, a container service per vCPU-second and GB-second, a function per million requests plus GB-seconds.

| Item | Examplecloud price |
|---|---|
| Small VM (2 vCPU, 2 GB) | 0.020 per hour |
| Container service | 0.000012 per vCPU-second and 0.0000013 per GB-second |
| Function | 0.20 per million requests plus 0.0000167 per GB-second |
| Month | 730 hours |

- **VM, always on:** 0.020 x 730 = **14.60** per month.
- **Container, always on, 0.5 vCPU and 1 GB:** (0.5 x 0.000012 + 1 x 0.0000013) x 3,600 x 730 = **19.18** per month. It costs more than the VM here because the container service bills allocated resources at a premium rate; what you buy is lower operational burden and faster scaling.
- **Function, 0.5 GB and 100 ms per request:** per request = 0.20 / 1,000,000 + 0.5 x 0.1 x 0.0000167 = 0.0000010335. At 5 requests per second (13.14 million requests a month) the cost is **13.60**; at 1 per second it is **2.72**; at 20 per second **54.40**.
- **Break-even against the VM:** 14.60 / 0.0000010335 = 14.1 million requests a month, an average of **5.4 requests per second**. Below that average the function is cheaper; above it, the VM is.

The conclusion is not "functions are cheap" or "VMs are cheap." The cost shape matters: the function wins for the sporadic nightly report and loses for a steady API at the lunch peak. And cost is only one column: the VM at 14.60 has the highest operational burden.

### 5.3 Operational burden is a cost

Every row of the placement table hides a second price list, the hours your team spends. A VM means patching, hardening, process supervision, capacity planning and replacing failed machines. A managed container service removes the first two and most of the third. Managed Kubernetes adds a platform to run. Functions remove almost all infrastructure work and add design constraints. When you compare models, estimate that time too: one engineer-hour is often worth more than the whole difference in the monthly bill.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The cluster that nobody wanted.** A team of four moves three stateless services to Kubernetes because "that is what you do." Half of the next quarter goes on ingress, certificates and upgrades. They move to a managed container service, keep the manifests as documentation, and revisit when the service count grows.
- **The API on functions.** An order API on functions is cheap during testing. At the lunch peak, hundreds of copies each open a PostgreSQL connection, the database hits its connection limit and orders fail. The fix adds a connection pooler; the lesson is that a function's scaling can break the thing behind it.
- **The report that ran on a VM.** A VM runs for 24 hours so that a 40-second report can run once. A scheduled function runs it for a few cents a month, and the VM is deleted.
- **The broker on a VM.** A team runs RabbitMQ on one VM. When the VM is patched, the broker restarts and messages are lost. They move to a managed queue, change two lines of code, and gain failover.

## 7. Technical demonstration

The commands run on Linux, macOS or Git Bash on Windows with Python 3. Outputs marked *recorded* were produced on the author's machine (Windows Git Bash, CPython 3.13, no Docker). Outputs marked *illustrative* were not captured from a run.

### 7.1 The stand-in API

The lab folder contains `orders_api.py`, a standard-library Python stand-in for the Node.js `orders-api`. It has the contract needed for the lab (`/healthz`, `/readyz`, `GET` and `POST /orders`) and reports ready 0.5 seconds after starting, to imitate loading configuration.

```bash
python3 orders_api.py &
curl -s http://127.0.0.1:3000/healthz
curl -s -X POST http://127.0.0.1:3000/orders -d '{"item":"latte"}'
kill %1
```

Expected:

```text
{"status": "ok"}
{"id": 1, "status": "PENDING", "item": "latte"}
```

### 7.2 Measure it as a process

```bash
python3 measure.py process measurements.csv
cat measurements.csv
```

Output *recorded* (the numbers are specific to one Windows laptop and will differ on yours):

```text
recorded process: start 1.64 s, memory 23.3 MB -> .../measurements.csv
runtime,start_seconds,memory_mb
process,1.64,23.3
```

"Start" is the time from launching the process until `/readyz` first returns 200: it includes the 0.5 s delay built into the stand-in plus interpreter start-up. "Memory" is resident memory after 20 requests.

### 7.3 Measure it as a container (Docker needed)

```bash
bash measure_container.sh measurements.csv
```

The script builds the image from the lab `Dockerfile`, starts a container, waits for `/readyz`, runs 20 requests, reads `docker stats` and appends a row. Illustrative result (not recorded on the authoring machine; Docker was not available): a container row with a start time somewhat above the process figure (runtime and network set-up) and a memory figure close to the process plus the container's overhead. Your numbers are the finding; the expectation is only that both rows exist and that you can explain the difference.

Common reasons the container figure is higher or lower: Docker Desktop on macOS or Windows runs containers in a Linux VM, so the first start includes image creation and file-system overhead; the first run pulls the base image (network time); `docker stats` reports memory charged to the container's control group, which can include page cache.

### 7.4 Write the decision record and check its structure

```bash
bash check.sh
```

`check_adr.py` verifies headings, that every component has a model in the table, that scaling, cost and operations are discussed, and that you cite a measured number. It cannot judge the wisdom of the decision; a person reads that.

## 8. Hands-on lab

**Lab C16-LAB06: Same API, two runtimes, one decision record** (about 105 minutes, `partial` automation: the process measurement and the ADR structure check run anywhere; the container half needs Docker). Cost: free; no cloud account.

You will:

1. Run `setup.sh` to create the working folder with the stand-in API, the Dockerfile, the measuring tools and a starter ADR with TODOs.
2. Measure the API as a process (`measure.py process`).
3. Measure it as a container (`measure_container.sh`) if Docker is available; otherwise record in the ADR why you skipped it.
4. Complete the ADR: the context with your numbers, a compute model for each of the seven components, two rejected alternatives and the consequences.
5. Run `bash check.sh` until every line is PASS (a SKIP for the container row is acceptable without Docker).
6. Run `bash cleanup.sh`.

Full steps, expected output, troubleshooting and cleanup are in `labs/LAB06_Same_API_Two_Runtimes_One_Decision_Record/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Choosing one model for the whole system | Fashion or habit | Walk the decision tree per component |
| Comparing prices without operational burden | The bill is visible, the hours are not | Estimate engineer-hours and on-call load too |
| Putting a long job in a function | The execution time limit stops it mid-way | Use a container worker or a scheduled container job |
| Keeping state in a function's or container's memory or disk | Copies are replaced and scaled freely | Keep state in the database, cache or object storage |
| A function fan-out that exhausts database connections | Hundreds of copies each open a connection | A pooler or proxy, and concurrency limits |
| Assuming scale to zero is free of side effects | The first request pays the cold start | Measure the cold start; keep a minimum copy for latency-sensitive paths |
| Taking measurements once on a laptop as production sizing | Laptops differ from cloud instances | Use them to compare runtimes; size from load tests in the target environment |
| Running a stateful broker or database on a VM "for now" | No one owns patching, backup or failover | Prefer a managed service; if you must self-run, write the runbook first |
| Writing an ADR with no alternatives | The next person reopens the debate | Record at least two rejected options and why |
| Editing an old ADR instead of superseding it | History is lost | Add a new ADR that supersedes the old one |

**Troubleshooting the lab**

| Symptom | Cause | Fix |
|---|---|---|
| `measure.py` says `did not become ready within 30 s` | Port 3000 already in use | Stop the other program, or `PORT=3010 python3 measure.py process measurements.csv` |
| Memory shows `n/a` | No `/proc`, `ps` or `tasklist` access | Read the figure by hand (Task Manager, `ps`) and use `measure.py record process SECONDS MB measurements.csv` |
| `docker: command not found` | Docker not installed | Skip the container row; say so in the ADR |
| `Cannot connect to the Docker daemon` | Docker Desktop or the service is not running | Start it; check `docker info` |
| `check.sh` says a component has no compute model | The first words of the model cell do not name one of vm, container, kubernetes, function, managed | Start the cell with the model name |

## 10. Best practices

- **Decide per component**, never per system.
- **State first:** push state into managed services and keep compute replaceable.
- **Start with the simplest model that meets the need** (usually a managed container service for stateless APIs) and move when a measured limit demands it.
- **Measure before you decide**: start time, memory, and under load, latency and cost.
- **Make the cost shape explicit**: always-on, per-second or per-request, and compare at your real traffic, at the peak and at idle.
- **Count the operational burden** in hours and in who is paged.
- **Design for statelessness and connection limits** from the beginning.
- **Write an ADR for each decision** with alternatives and a revisit trigger, and keep ADRs in the repository.
- **Review when evidence changes**: traffic growth, price change, a new limit, a new team skill.

## 11. Knowledge check

Answers are in `exercises/L06_answers.md`.

1. **(Multiple choice)** Which compute model's scaling unit is best described as "one invocation"? (a) VM (b) managed container service (c) managed Kubernetes node (d) function
2. **(Multiple choice)** A component holds a database that must survive replacement. Following the decision tree, the first choice is: (a) a function (b) a managed service (c) a container on a managed container service (d) a VM
3. **(Conceptual)** Explain a cold start and name two things that make it longer. Why does scale to zero make cold starts more likely?
4. **(Conceptual)** Why is "Kubernetes for everything" not a good default for Brewbase today? Give two costs and one situation in which Kubernetes would be justified.
5. **(Calculation)** Using the Examplecloud prices in section 5.2, compute the monthly cost of a function with 0.5 GB and 200 ms per request at 3 requests per second (use 730 hours), and say whether it beats the 14.60 VM.
6. **(Scenario)** Your function-based API works in tests and fails at the lunch peak with "too many connections" from PostgreSQL. Explain the cause and name two fixes.
7. **(Scenario)** A job reads 20 GB of sales files and takes 50 minutes once a night. Which model would you choose, and which limit rules out the model that looks cheapest?
8. **(Practical)** Write the "Alternatives considered" section for choosing a managed container service for `orders-api`, with two rejected options and one reason each.

## 12. Practical assignment

**Assignment: a placement and cost review for a new Brewbase feature.**

Brewbase adds a **loyalty points service**. It receives `order.confirmed` events from the queue (about 30,000 a month, in bursts after the lunch and evening peaks), adds points to a customer's record in PostgreSQL, and takes about 80 ms of CPU and 150 MB of memory per event. It also exposes a small read API (`GET /points/{customer}`), about 2 requests per second all day.

1. Walk the decision tree for the event consumer and for the read API separately and state a compute model for each, with the reason from the tree.
2. Using the Examplecloud prices, compute the monthly cost of the event consumer as a function (0.25 GB, 80 ms per event) and as an always-on container (0.25 vCPU, 0.5 GB), and compare.
3. Write ADR 0002 (the four headings) for the loyalty service, citing the numbers and one risk (for example the database connection limit).
4. State the operational burden of your choice in one paragraph.

**Acceptance criteria (testable):**

- The two components have separate models, each justified by at least one question from the decision tree.
- The cost calculation shows its arithmetic: events per month, cost per event, cost per month for the function, and the always-on container cost.
- The ADR has all four headings, at least two rejected alternatives, a revisit trigger and at least one measured or calculated number.
- The operational-burden paragraph names who patches, who is paged and what could page them.
- No real provider prices are presented as Examplecloud prices, and any real price is cited with its source and date.

Hints are in `exercises/L06_hints.md`; the reference solution is in `exercises/L06_solution.md`.

## 13. Lesson summary

- Four compute models (VMs, managed containers, managed Kubernetes, functions) differ in what you hand over, what scales, what a cold start costs and what you pay when idle.
- The scaling unit is a machine, a container copy or an invocation; finer units track demand better and add cold starts and provider rules.
- Functions have time, memory and concurrency limits and must be stateless; fan-out can overwhelm a database.
- Cost has a shape: always-on, per-second or per-request. The break-even between a function and a VM is simple arithmetic on your traffic.
- Steady long-running work wants a worker; short sporadic work wants a function; state wants a managed service.
- "Kubernetes for everything" (or for nothing) is not a default; the operational burden is part of the price.
- Measure, decide per component with the decision tree, and record the decision, alternatives and revisit trigger in an ADR.

## 14. Further learning

Optional. This lesson is complete without these.

- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the performance efficiency and cost pillars discuss compute choices.
- [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) (Microsoft): the compute decision guidance in the Azure architecture documentation complements this lesson.
- [Cloud Native Glossary](https://glossary.cncf.io/) (Cloud Native Computing Foundation): short definitions of containers, serverless and Kubernetes terms.
