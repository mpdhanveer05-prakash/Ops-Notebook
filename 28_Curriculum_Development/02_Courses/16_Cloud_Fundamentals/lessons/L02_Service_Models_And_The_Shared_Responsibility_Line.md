---
id: C16-L02
course: C16
module: C16-M1
title: Service models and the shared-responsibility line
level: beginner
type: mixed
estimated_minutes: 105
prerequisites: [C16-L01]
environment: local
cost: "Free"
tools: ["Bash (Linux, macOS or Git Bash on Windows) for the lab check script", "A text editor or spreadsheet that can save CSV"]
diagrams: [C16-D02]
labs: [C16-LAB02]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Service models and the shared-responsibility line

## 1. Lesson introduction

The owner of Brewbase has two quotes on her desk. Quote A says: "We give you virtual machines. Install what you like." Quote B says: "We give you a managed PostgreSQL database and a container platform. You bring the application." Quote B is dearer per month. Quote A looks cheaper and "gives more control". Which is right?

Neither answer is correct until you ask a different question: **who does the work?** Somebody has to patch the operating system, take and test backups, add capacity at 07:30, and decide who may read the order table. With Quote A, most of that somebody is Brewbase's one IT manager. With Quote B, a good part of it is done by the provider, and it is part of what you pay for.

This lesson gives you the vocabulary and a tool for answering the "who does the work" question: the **service models** (IaaS, PaaS, SaaS, CaaS, FaaS), the **shared-responsibility model** that says where the provider's duty stops and yours starts, and a **responsibility matrix** (RACI-style) that you will build in the lab for three different ways of moving Brewbase.

A warning before we start: the shared-responsibility model is the idea that people most often get wrong, and getting it wrong is one of the commonest causes of cloud security incidents. The usual error is assuming the provider also protects your data, your identities and your configuration. They do not. Section 4.4 is the most important part of this lesson.

**The problem this lesson solves:** choosing a cloud offer by price or control alone ignores the operational work you are buying or keeping. You need a way to see that work, per component, before you choose.

## 2. Prerequisites

- [C16-L01](L01_From_A_Back_Office_Server_To_The_Cloud_The_Problem_Cloud_Solves.md): the NIST characteristics and the Brewbase migration brief.
- A rough picture of what an operating system, a runtime (for example Node.js) and an application are, from C01 and C02.
- For the lab: Bash (Linux, macOS, or Git Bash on Windows) and any editor that can save a CSV file.

**Self-check:**

1. Name the seven Brewbase components. (web, orders-api, inventory-api, worker, postgres, cache, queue.)
2. Who patches the operating system on a physical server you own? (You do.)
3. What does "elasticity" mean in the NIST definition? (Capacity that can be added and removed quickly to follow demand.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish IaaS, PaaS, SaaS, CaaS and FaaS by what the provider manages and what the customer manages.
2. Place each Brewbase component on a service model and justify the choice.
3. Draw the shared-responsibility line for the same component under IaaS, PaaS and FaaS.
4. Identify which security tasks never move to the provider (identity, data classification, access policy).

## 4. Conceptual explanation

### 4.1 A stack of layers, and a line drawn through it

Every running application is a stack. From the bottom: **facilities** (building, power, cooling), **hardware** (servers, disks, network gear), **virtualisation** (the hypervisor), **operating system**, **runtime** (Node.js, the .NET runtime, a Python interpreter), **application** (your code), and **data** (what the application stores). Add to those the **identities and permissions** that decide who can touch any of it, and the **configuration** that wires it together.

When you own a server, you do every layer. When you move to a cloud, a provider does some of the layers for you. Where the provider's layers stop and yours start is a **line** through the stack. Moving the line upward, so the provider does more, is what the service models describe. A useful way to think of them is as a spectrum from "I rent a bare computer" to "I rent a finished product".

### 4.2 The service models

| Model | You rent... | The provider manages | You manage | Brewbase flavour |
|---|---|---|---|---|
| **IaaS** (infrastructure as a service) | virtual machines, disks and networks | facilities, hardware, hypervisor | OS patches, runtime, application, data, access, scaling and backups | A VM running NGINX and the Node.js API |
| **PaaS** (platform as a service) | a platform that runs your code or provides a ready component | everything in IaaS plus OS, runtime and often scaling and patching | your application code, its configuration, data, access | A managed PostgreSQL database; a web-app platform that runs the Node.js code |
| **CaaS** (containers as a service) | a managed service that runs your container images | hardware, OS of the nodes (often), the orchestration | the container image (and its contents), configuration, data, access | `orders-api` as a container image on a managed container platform |
| **FaaS** (functions as a service) | the execution of single functions on events | all servers, the runtime, scaling to zero | the function code, its permissions, its data | A function that sends the "order ready" message |
| **SaaS** (software as a service) | a finished application | nearly everything | your users, your data inside it, its settings and sharing | A hosted ticketing tool or e-mail for the company |

Some notes on these categories, because they are looser than the table suggests.

- The boundaries **blur**. A "managed Kubernetes" service (C16-L06 and C15) is CaaS-like but leaves you responsible for much of what runs inside the cluster. Many providers' services sit between two models, and different documents classify them differently. What matters is not the label but **the list of tasks you still own**, which you can read in the provider's own responsibility documentation.
- **PaaS covers many things**: a platform for running web applications and also "building blocks" such as managed databases, message queues and caches. The second kind is sometimes called a *managed service*. In this lesson both are PaaS.
- **CaaS** is not a formally defined NIST category. NIST's 2011 definition names three service models (software, platform and infrastructure as a service). CaaS and FaaS are widely used industry terms that can be seen as specialised forms of PaaS. This course uses them because the operational difference matters.
- **SaaS** has the largest provider share, but your share is never zero: you still manage the users, their permissions, and the data and sharing settings.

### 4.3 Neutral examples from three providers

Names change, services are renamed and new ones appear, so treat this table as an illustration and check each provider's current service list before relying on it.

| Need | AWS (example) | Microsoft Azure (example) | Google Cloud (example) |
|---|---|---|---|
| Virtual machine (IaaS) | Amazon EC2 | Azure Virtual Machines | Compute Engine |
| Web-app platform (PaaS) | AWS Elastic Beanstalk | Azure App Service | App Engine |
| Managed containers (CaaS) | Amazon ECS with AWS Fargate | Azure Container Apps | Cloud Run |
| Functions (FaaS) | AWS Lambda | Azure Functions | Cloud Run functions (previously Cloud Functions) |
| Managed PostgreSQL (PaaS) | Amazon RDS for PostgreSQL | Azure Database for PostgreSQL | Cloud SQL for PostgreSQL |
| Managed cache (PaaS) | Amazon ElastiCache | Azure's managed Redis offerings | Memorystore |
| Managed message queue (PaaS) | Amazon SQS, Amazon MQ (RabbitMQ) | Azure Service Bus | Pub/Sub |

Notice that Brewbase's RabbitMQ has a direct managed equivalent only at some providers (Amazon MQ offers managed RabbitMQ; at others you would move to a different queue service or run RabbitMQ yourself). That is a **portability** cost of choosing a more managed service: the more a service is specific to one provider, the harder it is to move away. This lesson only names the trade-off; C20 treats portability in depth.

### 4.4 The shared-responsibility model

**Shared responsibility** is the principle, published in some form by every major provider, that security and operations are divided between the provider and the customer. The provider is responsible for the security **of** the cloud: the facilities, hardware, the hypervisor and the services' own internals. The customer is responsible for security **in** the cloud: what they put in it and how they configure it.

The line moves as you go up the models:

| Layer | IaaS | PaaS | FaaS | SaaS |
|---|---|---|---|---|
| Physical facilities and hardware | Provider | Provider | Provider | Provider |
| Hypervisor and virtualisation | Provider | Provider | Provider | Provider |
| Operating system patching | **Customer** | Provider | Provider | Provider |
| Runtime and platform | **Customer** | Provider (platform) / shared | Provider | Provider |
| Application code | **Customer** | **Customer** | **Customer** | Provider |
| Application configuration | **Customer** | **Customer** | **Customer** | Shared |
| **Data and its classification** | **Customer** | **Customer** | **Customer** | **Customer** |
| **Identities, access policy, MFA** | **Customer** | **Customer** | **Customer** | **Customer** |
| Backups | **Customer** | Shared (provider offers it; you set and test it) | Customer (code has no state of its own) | Shared |

Diagram C16-D02 draws the same idea.

```mermaid
%% C16-D02 Shared-responsibility line across IaaS PaaS and FaaS
%% Used in: C16-L02. Alt text: Three columns for IaaS, PaaS and FaaS list the layers from facilities up to data and identity; the provider-managed share grows from facilities, hardware and hypervisor under IaaS, to include the operating system and runtime under PaaS, to include scaling under FaaS, while data, identity and configuration stay with the customer in all three.
flowchart TB
    subgraph IAAS["IaaS (virtual machine)"]
        direction TB
        I1["Data and access policy"]:::cust
        I2["Application and configuration"]:::cust
        I3["Runtime"]:::cust
        I4["Operating system patches"]:::cust
        I5["Hypervisor, hardware, facilities"]:::prov
    end
    subgraph PAAS["PaaS (managed database or app platform)"]
        direction TB
        P1["Data and access policy"]:::cust
        P2["Application and configuration"]:::cust
        P3["Runtime and OS patches"]:::prov
        P4["Hypervisor, hardware, facilities"]:::prov
    end
    subgraph FAAS["FaaS (functions)"]
        direction TB
        F1["Data and access policy"]:::cust
        F2["Function code and permissions"]:::cust
        F3["Runtime, scaling, OS, hardware, facilities"]:::prov
    end
    classDef cust fill:#fde68a,stroke:#92400e,color:#1c1917
    classDef prov fill:#bfdbfe,stroke:#1e3a8a,color:#1c1917
```

*Figure 2. The shared-responsibility line across IaaS, PaaS and FaaS (C16-D02). Yellow boxes are the customer's; blue boxes are the provider's. The line rises from IaaS to FaaS but data and access policy are always yellow.*

How to read it:

1. Under IaaS the customer owns everything from the operating system upward.
2. Under PaaS the provider also owns the runtime and operating system patches. The customer still owns the application, its configuration, its data and who may access it.
3. Under FaaS the provider also owns the runtime, scaling and the machines. The customer owns the function code, what the function is permitted to do, and the data.
4. In all three the top two rows (data and access policy) stay with the customer.

**Alt text:** Three columns show provider-managed layers growing from IaaS to PaaS to FaaS while data, identity and configuration stay with the customer.

### 4.5 What never moves: identity, data, access policy

This is the sentence to memorise: **the customer is always responsible for their data, their identities and their access policies.** Examples of what that means for Brewbase:

- Deciding that order data containing customers' phone numbers is "personal data" and must be treated more carefully than the menu. This is **data classification**. No provider can do it for you, because only you know what the data means.
- Deciding who may read the `orders` table: baristas see today's orders, the finance team sees totals, and nobody except the on-call engineer can export customer phone numbers. That is **access policy**.
- Making sure the owner account has **multi-factor authentication** and that a former employee's access is removed. That is **identity management**.
- Choosing whether a storage bucket is private or public. A famous class of incidents is simply "a public bucket full of private data": the provider ran the storage correctly, and the customer's configuration made it world-readable.

Some tasks "move" in the sense that the provider offers a feature. A managed database offers automated backups, but turning them on, choosing the retention period, protecting them from deletion and **testing a restore** are still decisions and actions that belong to the customer.

### 4.6 Operational burden, control and portability

Every step up the stack trades three things:

| You gain | You give up |
|---|---|
| Less operational burden: no OS patching, built-in scaling and often built-in backup | Control: you cannot install a custom kernel module, tune every operating-system setting or pick the exact database minor version on your schedule |
| Faster start: a database in minutes, not a day of installing | Portability: provider-specific features and APIs make leaving harder |
| Often lower staffing cost for routine work | Sometimes higher unit price per hour, and limits (maximum request time, memory, connections) set by the platform |

There is no universally "best" model. A team of one that must keep Brewbase running at 07:42 benefits greatly from managed services. A team with deep database expertise and a need for an unusual extension may prefer a plain VM. The honest comparison is **total cost = provider fee + the staff time to do the work you retained + the risk of doing it badly**.

### 4.7 The responsibility matrix (RACI-style)

A **RACI** chart assigns, for each task, who is **R**esponsible (does it), **A**ccountable (answers for it), **C**onsulted and **I**nformed. For migrating to the cloud you can use a simplified form: for each component and task, write **P** (provider), **C** (customer) or **S** (shared). The four tasks that matter most are:

- **patches**: who applies OS and runtime security updates;
- **backs up**: who takes, protects and tests backups;
- **scales**: who adds capacity when load rises;
- **secures**: who controls access (identities, permissions, network exposure).

Here is a first look for the database under three options:

| Component, option | Model | Patches | Backs up | Scales | Secures access |
|---|---|---|---|---|---|
| postgres on a VM (A) | IaaS | customer | customer | customer | customer |
| managed PostgreSQL (B) | PaaS | provider | shared | shared | customer |

"Shared" in the backup column means: the provider runs the backup mechanism; you choose schedule and retention, protect it, and prove a restore. "Shared" in scaling means: the provider may offer larger sizes or read replicas, but you decide when and design the application to use them.

In the lab you extend this to all seven components and three migration options and write a recommendation. The point of the exercise is to make the invisible work visible.

## 5. Architecture and working principles

### 5.1 How the provider divides a service internally

A managed service is itself a stack the provider operates. For a managed database: the provider runs a fleet of hosts, installs the database software, wires in storage and replication, monitors it, applies patches during a maintenance window and takes snapshots. Your view of it is an **endpoint** (a host name and port) and a **control-plane API** to change settings. You never receive a shell on the host. That absence is both the benefit (no patching) and the limit (no custom tuning at OS level).

### 5.2 Where the customer's responsibility shows up in the control plane

Responsibilities map to concrete settings you can see in the console, CLI or code:

- *Patches*: on IaaS, a patching schedule you run; on PaaS, a "maintenance window" setting and a version choice.
- *Backups*: a retention period, a backup vault or a snapshot schedule, a restore drill you schedule.
- *Scaling*: an autoscaling rule, instance count, size.
- *Access*: identity policies, network rules (who can connect to the database port), encryption settings and keys.

The practical habit is to ask of any service: **"What does the provider's responsibility page say I must do?"** Each major provider publishes one (search for the provider name and "shared responsibility"), and it is the authority, not a lesson or a blog post.

### 5.3 The line is also a cost line

Every task the provider does is included in a higher unit price; every task you keep costs staff time. A VM price is the cheapest per hour; a fully managed database often costs several times the price of the VM capacity it uses. Whether that is "expensive" depends on what an hour of your engineers' time costs and what an outage costs. In C27 you will see a method for these comparisons; for now, include "staff time" in the same table as the invoice.

## 6. Real-world engineering examples

Illustrative scenarios, not claims about named companies.

**Example 1: the public bucket.** A team stores customer exports in object storage and, to share a file with a partner, makes the bucket public "just for today". Nobody reverses it. The provider's storage worked exactly as designed. The failure was in the customer-owned layer: access policy. A simple control prevents it: a policy that blocks public access at the account level, plus a review of any exception.

**Example 2: the unpatched VM.** A team runs a web application on a VM (IaaS) and believes "the cloud keeps it up to date". The OS never gets patched because no one scheduled it. Months later a known vulnerability in the web server is exploited. Under IaaS patching was the customer's task. Moving the application to a platform service would have shifted OS patching to the provider but would not have removed the need to update the application's own dependencies.

**Example 3: the backup that was "on".** A team turns on automated backups for a managed database and considers the matter closed. When someone accidentally deletes the database instance, the automated backups are deleted with it (a behaviour that depends on the service and settings, so check the provider's documentation). A manual snapshot copy in a separate account would have survived. Enabling the feature was shared; protecting and testing the backup was the customer's.

**Example 4: the function with too much power.** A function that resizes images is given an identity that can read every storage bucket "to avoid permission errors". If the function's code is compromised through a vulnerable library, the attacker inherits those broad rights. The provider is not at fault; function code and its permissions belong to the customer.

## 7. Technical demonstration

You will build a mini responsibility matrix by hand for one component and test it for consistency with a short script. This previews the lab, and runs on any machine with Python 3.12 or newer.

### 7.1 A one-component matrix as data

Save as `matrix_demo.py`:

```python
import csv, io

DATA = """component,option,model,patches,backs_up,scales,secures_access
postgres,A,IaaS,customer,customer,customer,customer
postgres,B,PaaS,provider,shared,shared,customer
orders-api,C,CaaS,shared,customer,provider,customer
"""

OK = {"provider", "customer", "shared"}
problems = []
for row in csv.DictReader(io.StringIO(DATA)):
    name = f'{row["component"]}/{row["option"]}'
    for col in ("patches", "backs_up", "scales", "secures_access"):
        if row[col] not in OK:
            problems.append(f"{name}: {col} has invalid value {row[col]!r}")
    if row["secures_access"] == "provider":
        problems.append(f"{name}: access policy can never be provider-only")
    if row["model"] == "IaaS" and row["patches"] != "customer":
        problems.append(f"{name}: IaaS means the customer patches the OS")
    if row["model"] in ("PaaS", "FaaS") and row["patches"] == "customer":
        problems.append(f"{name}: {row['model']} means the provider patches the OS")
print("problems:", problems or "none")
```

Run it:

```bash
python3 matrix_demo.py        # use python on Windows
```

```text
problems: none
```

Now change `secures_access` for `postgres,B` to `provider` and run again; you will see the rule `access policy can never be provider-only` fire. These three rules (valid values, access never provider-only, patching consistent with the model) are exactly the kind of checks the lab's `check.sh` makes. The point is that a responsibility matrix is data, and data can be checked.

### 7.2 Reading a real provider's statement

Open the shared-responsibility page of one provider (search for "AWS shared responsibility model", "Azure shared responsibility in the cloud" or "Google Cloud shared responsibility") and find, for a managed database, three tasks that stay with you. Write them down. If your result differs from the table in 4.4 for a given service, trust the provider's page: services differ.

## 8. Hands-on lab

**C16-LAB02: Place Brewbase on the service-model map** (tier: local, free, about 60 minutes). Full instructions: `labs/LAB02_Place_Brewbase_On_The_Service_Model_Map/README.md`.

Summary: using the seven Brewbase components, you complete a responsibility matrix for three migration options (A: everything on VMs; B: managed database plus VMs; C: containers plus managed services), marking who patches, backs up, scales and secures each part, and write a one-page recommendation. A `check.sh` script validates the matrix with rules like the demonstration above and the recommendation against a rubric.

Quick start (Bash):

```bash
cd labs/LAB02_Place_Brewbase_On_The_Service_Model_Map
bash setup.sh                 # creates ~/c16-lab02 with the template and the rubric
# edit ~/c16-lab02/matrix.csv and ~/c16-lab02/recommendation.md
bash check.sh                 # prints PASS or FAIL lines; exits non-zero on any FAIL
```

If you get stuck, `bash solution.sh` writes a reference answer; use it after your own attempt, not before.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| "The provider backs up our data, so we are safe." | Provider features are tools; configuring, protecting and restoring are yours | Write the restore test in the plan; record the date of each success |
| Marking identities as "provider" for a managed service | Provider manages its internal accounts; you manage who may use your instance | Always `customer` for access policy |
| Labelling a service by its name rather than its tasks | Names are marketing; a "managed" service may leave you patching nodes or the cluster contents | Read the responsibility documentation and list the tasks |
| Assuming "serverless" has no operational work | You still own code, permissions, timeouts, retries and cost per call | Include function permissions and limits in the matrix |
| Choosing a managed service and forgetting its limits | Maximum connections, request time, instance sizes | Check quotas and limits pages for the exact service and region |
| Picking IaaS "for control" without staff to use it | Control that nobody exercises is just unpatched surface | Count the staff hours for the tasks you keep |
| Treating SaaS as someone else's problem | Sharing settings and user lists are yours | Include the SaaS tools in your access review |
| Matrix says IaaS but patches = provider | Contradiction: IaaS leaves OS patching to you | Run the check script; it flags this |

**Debugging `check.sh` in the lab.** A FAIL line names the row and the rule, for example `FAIL postgres/A: IaaS requires patches=customer`. Open `matrix.csv`, find that row (component and option), fix the cell, and re-run. If every row fails, check the file has a header line and uses commas, not semicolons; spreadsheets sometimes save CSV with the system list separator.

## 10. Best practices

1. **Start from the task list, not the product name.** For each component, write down patching, backups, scaling and access, and who does each.
2. **Use the most managed option that meets the requirement.** Move down to IaaS only for a stated reason (a specific extension, a licence, a performance need) and count the staff time it costs.
3. **Own the customer-only items explicitly.** Data classification, access policy and identity review each need a named person and a date.
4. **Read the provider's responsibility page for every service you adopt**, and record what you found and the link in the design document.
5. **Test the shared items.** "Shared" is where gaps hide. For backups that means a dated restore test; for scaling a load test; for patching a check that the maintenance window ran.
6. **Record portability decisions.** If you choose a provider-specific service, note what you would do to leave (even if you never do). It documents the trade-off.
7. **Revisit the matrix when architecture changes.** Adding a queue or a function adds rows.

## 11. Knowledge check

Answers in `exercises/L02_answers.md`.

1. **(Multiple choice)** Under IaaS, who is responsible for operating-system security patches?
   a) the provider  b) the customer  c) shared equally  d) nobody, because VMs are immutable

2. **(Multiple choice)** Which of these always remains the customer's responsibility in IaaS, PaaS, FaaS and SaaS?
   a) hypervisor patching  b) physical security  c) data classification and access policy  d) runtime updates

3. **(Conceptual)** Explain the difference between CaaS and FaaS in terms of the unit you deploy and the unit that scales.

4. **(Scenario)** Brewbase turns on a managed database's automatic backups and cancels its own nightly dump. Six months later the database instance is deleted by mistake and the backups disappear with it. Using the shared-responsibility model, say what was done by the provider, what was Brewbase's responsibility and what should have been done.

5. **(Scenario)** Place each Brewbase component on the most suitable service model for a team of two engineers, with a one-line justification each: `web`, `orders-api`, `inventory-api`, `worker`, `postgres`, `cache`, `queue`.

6. **(Conceptual)** Give two reasons a team might choose a plain VM over a managed database although the managed service is operationally lighter.

7. **(Practical)** Run the `matrix_demo.py` from section 7.1 with `secures_access` for `postgres,B` set to `provider` and paste the output. Which rule fired and why is that rule correct?

8. **(Conceptual)** A colleague says "serverless means no operations". Name three operational tasks that remain.

## 12. Practical assignment

**Scenario.** The owner wants a recommendation she can check. Complete **C16-LAB02** (the matrix and the one-page recommendation) and add a short section "What does not change whichever option we pick".

**Requirements.**

1. `matrix.csv` has 21 rows: 7 components x 3 options (A all VMs, B managed database plus VMs, C containers plus managed services), with model, patches, backs_up, scales and secures_access per row.
2. For every row, `secures_access` is `customer` or `shared`, never `provider`.
3. The recommendation names one option, gives three reasons that refer to matrix rows, names the main risk of the chosen option and what you will do about it, and includes the "what does not change" section.
4. The recommendation is between 200 and 500 words and mentions the owner's goals from C16-L01 (peak, building loss, tested backup, not one person).
5. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass and a reviewer using `files/rubric.md` scores at least 12 of 16. Hints: `exercises/L02_hints.md`. Reference solution: `exercises/L02_solution.md`.

## 13. Lesson summary

- Service models describe where the provider's layers stop: IaaS (VMs), PaaS (platforms and managed components), CaaS (managed containers), FaaS (functions), SaaS (finished software). Boundaries blur; list tasks rather than trusting labels.
- Shared responsibility: the provider secures the cloud, you secure what you put in it. The line rises with more managed models.
- Data, identity and access policy are the customer's in every model. Provider features (backups, encryption) must be configured, protected and tested by you.
- Each step toward managed trades control and portability for lower operational burden; compare total cost including staff time.
- A responsibility matrix (provider, customer or shared for patches, backups, scaling and access) makes hidden work visible and can be checked as data.

**Next:** C16-L03 covers deployment models, regions and availability zones: where the machines are.

## 14. Further learning

All optional.

- **AWS Well-Architected Framework** (Amazon Web Services): the security and operational-excellence pillars discuss shared responsibility. https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html
- **Azure Well-Architected Framework** (Microsoft): the same topics from another provider's view; useful to compare. https://learn.microsoft.com/en-us/azure/well-architected/
- **Google Cloud Architecture Center** (Google Cloud): reference architectures and the framework. https://docs.cloud.google.com/architecture
- **Cloud Native Glossary** (CNCF): short definitions of terms like "serverless" and "managed service". https://glossary.cncf.io/
