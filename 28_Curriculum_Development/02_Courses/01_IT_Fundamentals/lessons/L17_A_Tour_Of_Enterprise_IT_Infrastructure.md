---
id: C01-L17
course: C01
module: C01-M6
title: A tour of enterprise IT infrastructure
level: foundation
type: concept
estimated_minutes: 90
prerequisites: [C01-L16]
environment: local
cost: "Free"
tools: ["A text editor or spreadsheet", "A terminal on your own computer (optional, for section 7)", "Python 3 (optional, for section 7)"]
diagrams: [C01-D14]
labs: []
deprecations: [DEP-18]
status: draft
last_reviewed: 2026-11-11
validated_on: null
---

# A tour of enterprise IT infrastructure

## 1. Lesson introduction

It is 07:40 on a Monday. The first Brewbase shop opens at 08:00, and the barista on shift cannot log in to the till. Who do they call? The answer depends on things the barista never sees: the shop's Wi-Fi, a firewall in a cupboard, a network tunnel to a rack of servers across town, an identity service run by a cloud provider, a help desk queue, and an engineer who is on call this week. Somewhere in that chain one part has failed, and the company needs to find it before customers start queueing.

In the last lesson you followed software from idea to production. This lesson looks at the place that software runs and the things around it: the **IT estate**. An organisation's IT estate is everything it uses to run its computing: buildings and racks, servers and storage, network devices, identity systems, laptops and phones, cloud accounts, and the processes and people that keep all of it working.

Every job title you might aim for on this programme owns a piece of that estate. Without a map of it:

- job adverts read like random lists of products ("AD, SAN, F5, ServiceNow, Terraform, on-call"),
- incidents turn into "it's not my part" arguments, because nobody knows where one team's responsibility ends,
- and decisions such as "should this new service run in our rack or in the cloud?" get made on gut feeling.

**The problem this lesson solves:** you will build a mental map of a typical company's IT estate, using one fictional company (Brewbase Coffee Co.) from shop floor to data centre to cloud, so that every later course has an obvious place to slot into.

## 2. Prerequisites

You should be able to:

- Explain what a server, a virtual machine and a hypervisor are ([C01-L04](L04_Virtualisation_One_Computer_Pretending_To_Be_Many.md), C01-L05).
- Describe client-server communication, IP addresses and ports in outline (C01-L10, C01-L12).
- Name the stages of the software development lifecycle and the environments dev, test, staging and production (C01-L16).

**Self-check (answer before reading on):**
1. What is the difference between a physical server and a virtual machine?
2. In C01-L12, how did your browser on the host reach brewbase-mini inside the VM?
3. In C01-L16, which environment do real customers use?

If any answer is shaky, reread that lesson's summary first; this lesson builds on all three.

## 3. Learning objectives

After this lesson you will be able to:

1. **Name** the main components of a company's IT estate (data centre facilities, servers, storage and backups, network devices, identity, end-user computing, monitoring) and **state** what each one is for.
2. **Distinguish** on-premises, colocation, public cloud and hybrid infrastructure, and **recommend** one for a given workload with reasons.
3. **Describe** how IT service management handles incidents, problems, changes and service requests, and **classify** a ticket into the right type.
4. **Match** engineering job titles (system administrator, network engineer, DBA, security engineer, DevOps engineer, SRE, platform engineer, cloud engineer) to the parts of the estate they own.

## 4. Conceptual explanation

### 4.1 Meet Brewbase Coffee Co.

We will use one company for the whole lesson. Brewbase Coffee Co. is fictional, but its shape is typical of thousands of small and medium organisations:

- **Six shops.** Each has two till tablets, a screen behind the counter showing the barista queue, Wi-Fi for staff and customers, and a small router/firewall connecting the shop to the internet.
- **A head office** with about 40 staff: finance, marketing, buying, a small IT team and a help desk. Everyone has a laptop; there are printers and meeting-room screens.
- **A rented half rack in a colocation data centre** in the same city, holding two virtualisation hosts, a network-attached storage box, two switches and a firewall. The virtual machines on those hosts run the company's back-office systems.
- **A public cloud account** where the Brewbase ordering application (the web front end, `orders-api`, `inventory-api`, the worker and PostgreSQL, described in the course's reference application) runs for customers.
- **Software-as-a-service (SaaS) products:** email and documents, a cloud identity service, and a ticketing tool for the help desk.

Keep this picture in mind. Each section below zooms into one part of it.

### 4.2 Data centres, racks, power and cooling

A **data centre** is a building, or a part of one, designed to house computers safely and keep them running. What makes it different from an office cupboard is not the computers; it is everything around them.

**Racks.** Servers and network devices are built to a standard width (19 inches, about 48 cm) so they can be bolted into a **rack**, a tall metal frame. Height is measured in **rack units (U)**: 1U is 1.75 inches (44.45 mm). A common full rack is 42U, which gives 42 × 1.75 = 73.5 inches (about 1.87 m) of mounting space. A "2U server" is a server that takes two of those slots. Brewbase rents a **half rack** of 21U.

**Power.** Computers fail badly when power is cut mid-write (you saw why databases write to storage before confirming, in C01-L14). Data centres therefore layer their power:

| Layer | What it does |
|---|---|
| Utility feed(s) | Mains electricity, often from two separate supplies |
| UPS (uninterruptible power supply) | Batteries that take over instantly when mains fails, for minutes, not hours |
| Generator | Starts within seconds to minutes and runs for as long as there is fuel |
| PDU (power distribution unit) | The power strip inside the rack that each device plugs into |
| Dual power supplies | Most servers have two power supplies, plugged into two PDUs fed from different circuits ("A and B feeds"), so one circuit can fail without the server stopping |

**Cooling.** Almost every watt a computer uses turns into heat, and that heat must be removed or the hardware throttles and then shuts down. Data centres arrange racks in rows so that cool air is drawn in at the front of every rack (the **cold aisle**) and hot air leaves at the back (the **hot aisle**), where air conditioning units collect it. Heat is often quoted in BTU per hour (British thermal units per hour): 1 watt ≈ 3.412 BTU/h. Brewbase's rack draws about 1,180 W in normal use, so the facility must remove about 1,180 × 3.412 ≈ 4,026 BTU/h of heat from it (section 7 works this out).

A useful measure of how efficient a data centre is: **PUE (power usage effectiveness)** = total power used by the facility ÷ power used by the IT equipment. A PUE of 1.5 means that for every 1 kW of servers, the building uses 1.5 kW in total; the extra 0.5 kW goes on cooling, lighting and power-conversion losses. For Brewbase's 1,180 W rack, a 1.5 PUE facility would use 1,770 W in total.

**Physical security and safety.** Badge or biometric access, cameras, locked cages around each customer's racks, fire detection and suppression systems designed not to destroy the electronics, and staff on site around the clock.

**Why this matters to you:** even a cloud engineer who never visits a data centre deals with its consequences: cloud "availability zones" (C16) are, in essence, separate data centres with separate power and cooling, and cloud pricing includes the cost of all of the above.

### 4.3 Servers

A **server** is a computer whose job is to provide services to other computers (C01-L10). Physically, enterprise servers differ from your laptop in ways that all serve one goal, staying up:

- **Form factor:** rack servers (1U or 2U, the most common), blade servers (many thin servers sharing one chassis's power and networking), and tower servers (a desk-side box, common in small offices).
- **Redundancy:** two power supplies, several fans, error-correcting memory (ECC) that detects and fixes single-bit memory errors, and several disks so one can fail without losing data.
- **Remote management:** a small separate computer on the motherboard, the **baseboard management controller (BMC)**, with its own network port. Through it, an engineer can power the server on or off, see its console and install an operating system from hundreds of kilometres away, even when the main operating system has crashed. This is called **out-of-band management**. Vendors give their BMCs brand names; the open standard interfaces are IPMI (older) and Redfish (newer, an HTTP API).

Most enterprise servers today run a **hypervisor** and host many virtual machines (C01-L04), rather than one operating system directly. Brewbase's two hosts run about a dozen VMs between them. With two hosts, the VMs from one can be restarted on the other if a host fails; with one host, a hardware fault stops everything.

### 4.4 Storage: SAN, NAS and object storage

Servers need somewhere to keep data. You met disks and filesystems in C01-L07. In an enterprise, storage is often a separate system shared by many servers. There are three main ways to share it.

| Kind | What the server sees | Typical protocols | Typical use |
|---|---|---|---|
| **DAS** (direct-attached storage) | Disks inside or cabled directly to one server | SATA, SAS, NVMe | One server's own data |
| **NAS** (network-attached storage) | A shared **folder** over the network; the NAS owns the filesystem | SMB (Windows file sharing), NFS (Unix/Linux) | Office file shares, home directories, backup targets |
| **SAN** (storage area network) | A raw **disk** (a block device) over a dedicated network; the server puts its own filesystem on it | iSCSI, Fibre Channel, NVMe over Fabrics | VM disks and databases that need fast, shared block storage |
| **Object storage** | **Objects** (a file plus metadata, addressed by a key) in a **bucket**, through an HTTP API; no folders or disks at all | HTTP(S), commonly the S3-compatible API | Backups, archives, images and videos, logs, data lakes |

The key distinction is **what level the server works at**. With a SAN, the server gets blocks and formats them itself, exactly as if a disk were plugged in. With a NAS, the server asks for files and the NAS manages the filesystem. With object storage, the application uploads and downloads whole objects over HTTP, which makes it easy to use from anywhere on the internet and very cheap per gigabyte, but unsuitable for, say, running a database directly on it.

Brewbase has no SAN (it is too small to justify one); its NAS holds the head-office file shares and receives backups, and it uses cloud object storage for off-site copies. C24-L09 teaches networked storage in depth, and C16 covers block, file and object storage in the cloud.

**Backups (refresher; engineering in C24).** A **backup** is a separate copy of data, kept so that you can restore it after loss: a failed disk, a deleted folder, a corrupted database, ransomware, a fire. Three ideas to keep from this lesson:

1. **Redundancy is not a backup.** Two disks mirroring each other (RAID) protect against one disk failing, but if someone deletes a file, it is deleted on both instantly. Replication to a second database copies mistakes just as fast.
2. **The 3-2-1 rule of thumb:** at least **3** copies of important data, on **2** different kinds of storage, with **1** copy off-site (in another building or the cloud). Brewbase's production data, a backup on the NAS, and a copy in cloud object storage meet it.
3. **A backup you have not restored is a hope, not a backup.** Teams schedule regular restore tests. C24-L13 to C24-L15 cover backup strategy, tools and restore testing; C16 introduces recovery targets (how much data you may lose and how long recovery may take).

### 4.5 Network devices

Course C04 teaches networking properly. Here you need to recognise the main boxes and say what each does.

| Device | What it does | Brewbase example |
|---|---|---|
| **Switch** | Connects devices within one local network (LAN) and forwards traffic between them | The switches in the rack connect the hosts, NAS and firewall; each shop has a small one |
| **Router** | Forwards traffic **between** networks, choosing a path towards the destination | Each shop's router connects the shop LAN to the internet provider |
| **Firewall** | Allows or blocks traffic according to rules ("tills may reach the ordering app on port 443; nothing from the internet may reach the tills") | One at each shop, one at head office, one in the rack; often combined with the router in one device at small sites |
| **Wireless access point** | Connects Wi-Fi devices to the wired network | Staff and guest Wi-Fi in every shop, kept on separate networks |
| **VPN gateway** | Builds an encrypted tunnel across the internet so two sites behave as if privately connected | Shops and head office connect to the rack through VPN tunnels |
| **Load balancer** | Receives requests on one address and spreads them across several servers; stops sending to a server that fails its health check | In the cloud, in front of the Brewbase ordering application |

Remember the `/healthz` endpoints in the reference application? Load balancers use exactly those to decide whether a server should receive traffic. C04-L10 covers firewalls and C04-L18 load balancing.

### 4.6 Identity: directories, Active Directory, Entra ID and single sign-on

Every person and many programs in an organisation need an **identity**: an account that proves who they are (**authentication**) and decides what they may do (**authorisation**). Keeping one account per person per system quickly becomes unmanageable: when a barista leaves, someone must remember to remove twenty accounts. So organisations keep identities in one central **directory** and connect everything else to it.

**Active Directory (AD).** Microsoft's directory service for on-premises networks; the component is called Active Directory Domain Services (AD DS). It runs on Windows Server machines called **domain controllers** (Brewbase runs two, as VMs on separate hosts, so one can fail). AD stores users, groups and computers, checks passwords when people sign in to domain-joined Windows computers, and pushes settings to those computers through **Group Policy** (for example "lock the screen after 10 minutes"). Many older and internal applications authenticate against it using the LDAP and Kerberos protocols. C03-L08 teaches how it works, and C24-L10 designs it for larger organisations.

**Microsoft Entra ID.** Microsoft's cloud identity service, used to sign in to Microsoft 365 and to thousands of other SaaS applications. It is not simply AD moved to the cloud: it is built around web sign-in protocols (SAML, OpenID Connect and OAuth 2.0) rather than LDAP and Kerberos, and it has no Group Policy. Many organisations, Brewbase included, run both and **synchronise** users and groups from AD to Entra ID, so each person has one identity in both worlds. Other vendors offer comparable cloud identity services; the concepts in this lesson apply to all of them.

> **What changed (DEP-18).** Microsoft renamed **Azure Active Directory (Azure AD)** to **Microsoft Entra ID** in an announcement dated 11 July 2023. The product is the same, so older articles and many tool outputs still say "Azure AD" (for example, Windows' `dsregcmd /status` still prints a field called `AzureAdJoined`, shown in section 7). The older **AzureAD** and **MSOnline** PowerShell modules were retired in 2025; current scripts use **Microsoft Graph PowerShell**. If a tutorial tells you to run `Connect-MsolService` or `Connect-AzureAD`, it is out of date.

**Single sign-on (SSO).** With SSO, a person signs in once to the identity provider (Entra ID, at Brewbase) and is then let into many applications without typing a password again: the applications trust the identity provider's signed statement about who the person is. SSO is safer as well as more convenient: there is one place to enforce **multi-factor authentication (MFA)** (a password plus something else, such as an app approval), and one place to disable an account when someone leaves.

This leads to a routine you will hear named in every IT team: **joiner, mover, leaver**. A joiner gets accounts and group memberships on day one; a mover changes groups when they change job (removing old access, not just adding new); a leaver loses all access on their last day. Most security incidents involving former staff come from leaver steps that were missed.

### 4.7 End-user computing and the help desk

**End-user computing (EUC)** is everything staff use directly: laptops, desktops, phones, tablets, printers, meeting-room screens, and the software installed on them. At Brewbase it includes the shop tills and barista screens.

Looking after hundreds of devices one by one is impossible, so EUC teams use:

- **Standard builds:** every laptop starts from the same configured image or automated setup.
- **Device management (MDM / endpoint management):** a central service that enrols devices, pushes settings and apps, enforces disk encryption and screen locks, and can wipe a lost phone remotely.
- **Patch management:** operating system and application updates rolled out in stages (a pilot group first, then everyone), because an update can break things just like any other change.

The **help desk** (also called the **service desk**) is the single point of contact for users who need help. A common arrangement:

| Level | Who | Handles |
|---|---|---|
| Self-service | The user | Password resets through a portal, knowledge-base articles |
| Level 1 (first line) | Help desk analysts | Logs every contact as a ticket, solves common issues, gathers details |
| Level 2 (second line) | Specialist support (EUC, network, application support) | Problems that need deeper knowledge or admin access |
| Level 3 (third line) | Engineers who build the system, sometimes the vendor | Faults that need code or design changes |

Many engineers start their careers on a help desk. It teaches the most transferable skill in IT: turning "it doesn't work" into a precise description of a symptom.

### 4.8 Where it runs: on-premises, colocation, public cloud and hybrid

Every part of the estate has to physically live somewhere. There are four broad options.

| Model | Who owns the building, power and cooling | Who owns the hardware | Who runs the hardware | Brewbase example |
|---|---|---|---|---|
| **On-premises** ("on-prem") | You (your own building or server room) | You | You | The shop routers and Wi-Fi; until two years ago, the servers in a head-office cupboard |
| **Colocation** ("colo") | The colocation provider | You | You (with "remote hands" from the provider for simple physical tasks) | The half rack: Brewbase's own servers in a provider's data centre |
| **Public cloud** | The cloud provider | The cloud provider | The cloud provider; you rent services and manage what you build on them | The ordering application and object storage |
| **Hybrid** | A mix, connected so they work as one estate | Mixed | Mixed | Brewbase as a whole: colo + cloud + SaaS, linked by VPNs and identity sync |

**On-premises** gives full control and no rent, but the organisation pays for and manages everything: power, cooling, physical security, spare parts, the risk of a burst pipe above the server cupboard. **Colocation** keeps your own hardware but puts it in a building designed for it, which is why Brewbase moved there: the head-office cupboard had one power feed, no generator and an air conditioner that failed every summer. **Public cloud** removes hardware ownership entirely: you rent compute, storage and managed services by the hour or by usage, can start and stop them in minutes, and pay for what you use (C16 covers service and deployment models; C16-L03 covers regions and availability zones). **Hybrid** is what most real organisations have, because moving everything at once is rarely worth it. **Multi-cloud**, using more than one cloud provider, is a related idea taught in C20.

How do organisations choose? Typical reasons, not rules:

- Steady, predictable workloads with existing hardware often stay in colo or on-prem.
- Workloads that grow, shrink or spike (like a coffee chain's morning rush and its online ordering) suit the cloud.
- Equipment that must be physically present (tills, Wi-Fi, printers) is always on-prem at the site.
- Some data must stay in particular countries or under particular controls; that can push either way.

### 4.9 IT service management: incidents, problems, changes and requests

Once an estate exists, most of the work is keeping it running and changing it safely. **IT service management (ITSM)** is the set of practices that organise that work. The best-known framework is ITIL; you do not need it to start, but you will meet its vocabulary everywhere. Four record types matter most:

| Type | Definition | Goal | Brewbase example |
|---|---|---|---|
| **Incident** | An unplanned interruption to a service, or a reduction in its quality | Restore service as fast as possible | "The tills at Shop 3 cannot place orders" |
| **Problem** | The underlying cause of one or more incidents, often unknown at first | Find and remove the cause so incidents stop recurring | "Shop tills lose connection every Monday morning; why?" |
| **Change** | Adding, modifying or removing anything that could affect services | Make the change safely, with a plan, approval and a way back | "Upgrade the firmware on all six shop firewalls on Tuesday night" |
| **Service request** | A user asks for something standard and pre-approved | Fulfil it efficiently | "New shop manager starts Monday; needs a laptop and accounts" |

Note the difference between an incident and a problem: the incident is fixed when the tills work again (perhaps by restarting the shop firewall); the problem is fixed only when someone finds out *why* the firewall needed restarting and stops it happening.

**Tickets.** Each of these is recorded as a **ticket** in an ITSM tool. A ticket moves through states such as *new → assigned → in progress → resolved → closed*, and records who reported it, what is affected, every action taken, and timestamps. Tickets are how teams hand work over without losing it, how managers see where time goes, and how auditors check that changes were approved.

**Priority = impact × urgency.** *Impact* asks how much is affected (one barista, one shop, all shops); *urgency* asks how quickly it hurts (a printer jam on Sunday vs tills down at 08:00 on Monday). A typical scheme gives priorities P1 (critical) to P4 (low). An all-shops till outage during opening hours is P1; one head-office printer jam is P4.

**Changes** are classified by risk. A **standard change** is low-risk, repeated often and pre-approved (adding a user to a group). A **normal change** needs assessment and approval, sometimes by a **change advisory board (CAB)**, a meeting of people who review risky changes. An **emergency change** is needed urgently to fix or prevent an incident and gets fast-tracked approval. C01-L16 introduced change approval as part of releasing software; ITSM applies the same thinking to infrastructure. Modern teams try to make most changes small, automated and standard, which is one of the ideas DevOps builds on (C10).

Many organisations also keep a **CMDB** (configuration management database): a list of their configuration items (servers, applications, network devices) and how they relate, so that a ticket can say exactly which item is affected and an engineer can see what else depends on it.

### 4.10 Monitoring and on-call

You cannot fix what you do not know is broken, and you do not want customers to be the first to tell you. **Monitoring** collects measurements (**metrics**, such as CPU use, disk free, requests per second, error rate) and **logs** from every part of the estate, shows them on **dashboards**, and raises **alerts** when something crosses a threshold or a check fails ("the ordering app's health check has failed three times in a row").

An alert that needs a human at 03:00 must reach someone awake enough to act. That is **on-call**: engineers take turns (a **rota**) being reachable outside working hours, and an alert **pages** the person on call through a phone app or call. If they do not respond, it **escalates** to the next person. Good teams write **runbooks**: step-by-step notes for handling known alerts.

Availability targets are often written as percentages, and it helps to translate them into time. Over a 30-day month:

| Availability | Allowed downtime per 30 days |
|---|---|
| 99% | 432 minutes (7.2 hours) |
| 99.9% | 43.2 minutes |
| 99.99% | 4.32 minutes |

Each extra "nine" cuts the allowed downtime by a factor of ten, and usually costs a great deal more to achieve. C25 teaches monitoring tools and observability; C22 teaches how SREs choose targets, design alerting and run sustainable on-call (C22-L07) and incidents (C22-L08).

### 4.11 Who owns what: engineering roles

Here is the map of roles onto the estate. Titles vary between organisations and in small companies one person may hold several of these hats, but the core responsibilities are recognisable everywhere.

| Role | Owns or focuses on | At Brewbase | Where this programme teaches it |
|---|---|---|---|
| **Help desk / service desk analyst** | User support, tickets, end-user devices | Answers the barista at 07:40 | C01, C02, C03 (an entry route, not a separate path) |
| **System administrator** | Servers, operating systems, patching, user accounts, backups | Runs the hosts, the VMs, the domain controllers and the NAS | C02 Linux, C03 Windows Server, C24 |
| **Network engineer** | Switches, routers, firewalls, VPNs, Wi-Fi, load balancers | Keeps shops connected to the rack and the cloud | C04 |
| **Database administrator (DBA)** | Database servers: performance, backups, replication, access | Looks after PostgreSQL for the ordering app | C01-L14/L15 as a start; databases recur in C16-C19 and C26 |
| **Security engineer** | Identity and access, firewall policy, vulnerability management, security monitoring and response | Owns MFA, the joiner-mover-leaver process, and security alerts | C21, building on C03 and C04 |
| **DevOps engineer** | The path from code to production: version control, pipelines, infrastructure as code, configuration management, containers | Builds the pipeline that ships new versions of the ordering app | C09-C14 (C10 for the culture) |
| **Site reliability engineer (SRE)** | Reliability of production services: targets, alerting, incidents, capacity | Sets the ordering app's availability target and leads its incidents | C22, C25 |
| **Platform engineer** | An internal platform that development teams use to build and run services themselves | Would build shared deployment tooling once Brewbase has several development teams | C15, C23 |
| **Cloud engineer** | Cloud accounts, networks, services, security settings and cost | Runs the cloud account, its networks and object storage | C16-C20, C27 |

Two things to notice. First, the roles overlap at the edges (a firewall rule might involve the network engineer, the security engineer and a change ticket), which is why the shared vocabulary in this lesson matters. Second, the newer roles (DevOps, SRE, platform, cloud) still depend on the older layers: an SRE investigating slow orders may end up looking at a switch port or a full disk. That is why every career path in this programme starts with C01 to C04.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| IT estate | Everything an organisation uses to run its computing: facilities, hardware, software, cloud, processes | Just the servers |
| Rack unit (U) | Height unit for rack equipment: 1.75 in (44.45 mm) | The number of servers in a rack |
| UPS | Batteries that bridge a power cut for minutes until a generator starts or systems shut down cleanly | A generator (runs for hours on fuel) |
| PUE | Facility power ÷ IT equipment power; lower is more efficient | The server's own power use |
| NAS | Shared files over the network (SMB/NFS) | SAN (shared block storage) |
| SAN | Shared raw block storage over a dedicated network | NAS |
| Object storage | Objects in buckets, accessed over HTTP APIs | A filesystem with folders |
| Backup | A separate, restorable copy of data | RAID or replication (protect against hardware failure, not deletion) |
| Active Directory (AD DS) | Microsoft's on-premises directory: users, groups, computers, Group Policy | Entra ID |
| Microsoft Entra ID | Microsoft's cloud identity service (formerly Azure AD) | AD running in the cloud |
| Single sign-on (SSO) | Sign in once to an identity provider, then use many applications | Using the same password everywhere |
| Colocation | Your hardware in a provider's data centre | Public cloud (provider's hardware) |
| Hybrid | On-prem/colo and cloud connected and run as one estate | Multi-cloud (more than one cloud provider) |
| Incident | Unplanned interruption; goal is restoring service | Problem (the underlying cause) |
| Change | Any addition, modification or removal that could affect services | A service request (standard, pre-approved user request) |
| On-call | Taking turns to respond to alerts outside working hours | Being at work all the time |

## 5. Architecture and working principles

```mermaid
%% C01-D14 Brewbase Coffee Co. infrastructure map
flowchart LR
    CUST["Customers'<br/>phones and browsers"]
    NET(("Internet"))

    subgraph SHOP["Each shop (x6)"]
      TILL["Till tablets and<br/>barista screen"]
      SAP["Wi-Fi access point<br/>+ small switch"]
      SFW["Shop router/firewall"]
      TILL --- SAP --- SFW
    end

    subgraph HQ["Head office"]
      LAP["Staff laptops<br/>and printers"]
      HSW["Office switch<br/>+ Wi-Fi"]
      HFW["Office firewall"]
      DESK["Help desk"]
      LAP --- HSW --- HFW
    end

    subgraph COLO["Rented half rack in a colocation data centre"]
      CFW["Firewall"]
      CSW["2 x switches"]
      HV["2 x virtualisation hosts<br/>VMs: domain controllers,<br/>file shares, monitoring,<br/>backup server"]
      NAS["NAS<br/>(file storage + backup target)"]
      CFW --- CSW --- HV
      CSW --- NAS
    end

    subgraph CLOUD["Public cloud region"]
      LB["Load balancer"]
      APP["Brewbase ordering app<br/>web, orders-api,<br/>inventory-api, worker"]
      DB["PostgreSQL"]
      OBJ["Object storage<br/>(off-site backup copies)"]
      LB --> APP --> DB
    end

    subgraph SAAS["Software as a service"]
      IDP["Microsoft Entra ID<br/>(single sign-on)"]
      ITSM["Ticketing / ITSM tool"]
    end

    CUST --> NET
    SFW <-->|"VPN tunnel"| NET
    HFW <-->|"VPN tunnel"| NET
    CFW <--> NET
    NET --> LB
    TILL -.->|"HTTPS orders"| LB
    HV -.->|"user and group sync"| IDP
    LAP -.->|"sign-in"| IDP
    HV -.->|"nightly backup copy"| OBJ
    DESK -.-> ITSM
```

*Figure C01-D14: the Brewbase Coffee Co. infrastructure map. Solid lines are physical or network connections; dotted lines are important logical flows that travel over those connections.*

1. A customer orders on their phone. The request crosses the internet to the **load balancer** in the public cloud, which passes it to a healthy copy of the Brewbase ordering application; the application stores the order in **PostgreSQL**.
2. At the counter, a **till tablet** in a shop uses the same ordering application. Its traffic goes through the shop's Wi-Fi and switch, out through the **shop router/firewall** and across the internet to the load balancer, encrypted with HTTPS.
3. Each shop and the head office also keep a **VPN tunnel** to the firewall in the **colocation rack**, so that staff can reach internal systems (file shares, the monitoring dashboard) as if they were on one private network.
4. In the rack, the **virtualisation hosts** run VMs for the back office, including two **domain controllers** (Active Directory). Users and groups are **synchronised** from AD to **Microsoft Entra ID**, so head-office staff sign in once and reach email, documents, the ticketing tool and other SaaS applications through **single sign-on**.
5. The **backup server** VM backs up the VMs and file shares to the **NAS** in the rack every night and then copies the backups to **object storage** in the cloud, giving an off-site copy (the "1" in 3-2-1).
6. When something breaks, staff contact the **help desk**, which records a ticket in the **ITSM tool**; a **monitoring** VM in the rack, and the cloud provider's monitoring for the ordering app, alert the on-call engineer.

*Alt text: A map of Brewbase Coffee Co.'s IT estate. Shops and the head office connect over the internet through VPN tunnels to a rented rack in a colocation data centre; customers reach the ordering application in a public cloud region through a load balancer; staff sign in through a cloud identity service that is synchronised from Active Directory in the rack; backups are copied from the rack to cloud object storage.*

**Working principles you can read off the map:**

- **Dependencies are long chains.** The barista's till depends on shop Wi-Fi, the shop firewall, the internet provider, the cloud load balancer, the application and the database. A failure anywhere looks the same to the barista: "the till doesn't work". Diagnosing it means checking the chain one link at a time, which is exactly the method of the next lesson (C01-L18).
- **Single points of failure are visible.** Each shop has one router and one internet line: if either fails, the shop cannot take online-linked orders. Brewbase might decide that is acceptable (shops could fall back to cash) or add a mobile-data backup line. The rack has two hosts and two switches but only one firewall: a design review would flag that.
- **Hybrid means two sets of skills.** The same company needs people who can replace a failed power supply in the rack and people who can manage cloud networks and identity. Most organisations you join will look like this.

## 6. Real-world engineering examples

**A shop goes dark (incident vs problem).** On three Monday mornings in a row, one shop's tills stop working at about 07:30. Each time, a help desk analyst asks the shop manager to restart the router, and service returns: three **incidents**, each resolved in 15 minutes. A sharp analyst notices the pattern and raises a **problem**. The network engineer finds that the router's scheduled weekly firmware check runs at 07:25 on Mondays and occasionally hangs. The fix, moving the schedule to 03:00 and updating the firmware, is raised as a **change**, approved, and applied on a Tuesday night. No more Monday incidents. Notice how each record type had a different goal, and how only the problem record led to a lasting fix.

**The server cupboard summer.** A typical small company keeps its servers in an office cupboard. One hot week, the office air conditioning is switched off over a weekend to save energy, the cupboard overheats, and the servers shut themselves down to protect their hardware. Nothing is lost, but email and file shares are down until Monday. This is the classic argument for moving to **colocation**: the company keeps its existing servers and gets redundant power, cooling and physical security for a monthly fee, and its engineers stop being part-time facilities managers.

**The leaver who still had access.** A marketing contractor's contract ends, and their AD account is disabled. Two months later, an audit finds the contractor still has access to a SaaS analytics tool, because that account was created separately and never linked to SSO. The security engineer's fix is a process change, not a technology one: every SaaS tool the company buys must use SSO through the central identity provider, so the **leaver** step disables everything at once. Illustrative scenario, but this pattern is the reason identity teams push so hard for SSO.

## 7. Technical demonstration

This is a concept lesson, so the demonstration is short: we look at how your own computer fits into an estate, then do the rack and availability sums from section 4 with a script.

**Part 1 (Windows 11): is this computer joined to a directory?** Open **Terminal** or **Command Prompt** and run:

```powershell
dsregcmd /status
```

The output is long. Look for these lines in the **Device State** section (values are `YES` or `NO`):

```text
+----------------------------------------------------------------------+
| Device State                                                         |
+----------------------------------------------------------------------+

             AzureAdJoined : NO
          EnterpriseJoined : NO
              DomainJoined : NO
```

- `DomainJoined : YES` means the computer is a member of an on-premises **Active Directory** domain.
- `AzureAdJoined : YES` means it is joined to **Microsoft Entra ID**. Note that the field still uses the old name (see the "What changed" note in 4.6).
- All `NO` is normal for a personal computer: it is not part of any organisation's estate.

The values shown above are an example; yours will reflect your machine. On a work laptop you will often see one or both `YES`. **Common error:** `'dsregcmd' is not recognized` means you are not on Windows 10/11 (the tool does not exist on macOS or Linux).

**Part 1 (macOS or Linux):** there is no single equivalent command. On macOS, **System Settings → General → Device Management** lists any management profile installed by an organisation; on a personal Mac it is usually empty. On Linux, `realm list` shows AD membership if the `realmd` package is installed; on a personal machine it prints nothing.

**Part 2 (any OS with Python 3): rack and availability sums.** Save this as `estate_numbers.py` and run it with `python3 estate_numbers.py` (macOS/Linux) or `py estate_numbers.py` (Windows):

```python
# estate_numbers.py - quick sums for the Brewbase colocation rack
rack = [  # (device, rack units, typical watts, how many)
    ("virtualisation host", 2, 450, 2),
    ("NAS", 2, 120, 1),
    ("switch", 1, 60, 2),
    ("firewall", 1, 40, 1),
]
units = sum(u * n for _, u, _, n in rack)
watts = sum(w * n for _, _, w, n in rack)
print(f"Rack units used: {units} of 21")
print(f"Typical power:   {watts} W ({watts / 2000:.0%} of a 2,000 W allocation)")
print(f"Heat to remove:  {watts * 3.412:,.0f} BTU/h")
print(f"Energy per year: {watts * 24 * 365 / 1000:,.0f} kWh")

for target in (99.0, 99.9, 99.99):
    minutes = (1 - target / 100) * 30 * 24 * 60
    print(f"{target}% available allows {minutes:.1f} minutes down per 30 days")
```

Expected output:

```text
Rack units used: 9 of 21
Typical power:   1180 W (59% of a 2,000 W allocation)
Heat to remove:  4,026 BTU/h
Energy per year: 10,337 kWh
99.0% available allows 432.0 minutes down per 30 days
99.9% available allows 43.2 minutes down per 30 days
99.99% available allows 4.3 minutes down per 30 days
```

**What to notice:**

- Each device's watts are **typical** figures for this example. Real equipment has a label or data-sheet maximum that is higher; capacity planners measure actual draw at the PDU and keep headroom for peaks.
- The colocation contract sells Brewbase both **space** (21U) and **power** (2,000 W). Small racks usually run out of power before they run out of space. You will test that in the practical assignment.
- The yearly energy figure (24 hours × 365 days) shows why power is a large part of any data centre bill, and why the cloud is not "free" just because you cannot see the hardware.
- `{:.0%}` formats a fraction as a percentage; `{:,.0f}` adds thousands separators and rounds to a whole number.

**Common errors:** `IndentationError` means the lines inside the list or the `for` loop lost their leading spaces when you pasted; `python3: command not found` on Windows means you should use `py`.

## 8. Hands-on lab

There is no separate lab folder for this lesson (the syllabus lists none, because the content is conceptual). Instead, do this short desk exercise.

- **Objective:** classify real-looking tickets into incident, problem, change or service request, give each a priority, and route each to the team that owns the affected part of the estate.
- **Environment and cost:** your own computer with a text editor or spreadsheet; free; about 20 minutes.
- **Prerequisites:** sections 4.9 and 4.11 of this lesson, and the map in section 5.

**Steps**

1. Create a file `c01-l17-tickets.md` (or a spreadsheet) with columns: *Ticket*, *Type*, *Priority (P1-P4)*, *Owning team*, *One-line reason*.
2. Classify each of these Brewbase help desk tickets:
   1. "All six shops: tills show 'cannot reach server' since 08:05." (Monday)
   2. "Please create accounts and order a laptop for Priya, new buyer starting on the 1st."
   3. "Install the security update on both virtualisation hosts on Thursday night."
   4. "Shop 4 guest Wi-Fi has been slow every afternoon for two weeks; staff restart the access point daily and it helps for an hour."
   5. "I can't print to the head-office printer on floor 2."
   6. "Backup report: last night's copy to cloud object storage failed."
   7. "Add the new marketing contractor to the 'Marketing shared drive' group (pre-approved request type)."
   8. "The ordering app's error rate alert fired at 02:14; customers in the app see 'try again later'."
3. For each ticket, decide the type using the definitions in 4.9, the priority using impact × urgency, and the owning team using the role table in 4.11.
4. Pick one ticket you classified as an incident and write one sentence describing the **problem** record you might raise if it kept recurring.

**Validation:** compare your table with the answer key at the end of [`../exercises/L17_answers.md`](../exercises/L17_answers.md). Your exercise is complete when at least 7 of 8 types match, your priorities are within one level of the key, and your problem sentence describes an underlying cause rather than a symptom. Where your owning team differs, check whether your reasoning holds: several tickets have more than one defensible answer.

**Troubleshooting:** if you are torn between "incident" and "problem", ask "is the service broken for someone right now?" If yes, it is an incident first. If you are torn between "change" and "service request", ask "is this a standard, pre-approved thing a user asked for?" If yes, it is a request.

**Cleanup:** none needed. Keep the file in your lab notebook; you will reuse the ticket-handling idea when you write an incident note in C01-L18.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | Better approach |
|---|---|---|
| "We have RAID, so we don't need backups" | RAID protects against a disk failing, not against deletion, corruption or ransomware | Keep separate, tested backups following 3-2-1 |
| Calling every interruption a "problem" | Everyday speech uses "problem" loosely | Incident = restore service now; problem = find and remove the cause |
| A risky change made directly because "it's only a small update" | Changes feel safe to the person making them | Raise a change, even a standard one, so others know what changed and when; most incidents follow a change |
| Treating Entra ID as "AD in the cloud" and expecting Group Policy or LDAP there | The old name "Azure AD" suggested it | They are different services with different protocols; many organisations run both with synchronisation |
| Following a tutorial that uses `Connect-MsolService` | Written before the 2025 module retirement | Use Microsoft Graph PowerShell; check the date of any identity tutorial |
| Rack "has space" but the colo refuses another server | The power allocation, not the space, is the limit | Track power per rack as carefully as rack units |
| Only one person knows how the firewall is configured | Knowledge kept in heads, not tickets or documentation | Record changes in tickets, keep configuration in version control (C09) and the CMDB |
| Alerts for everything, so on-call ignores them | Alert thresholds set without asking "does a human need to act now?" | Alert on symptoms users feel; send the rest to dashboards (C22) |
| Former staff still have access to some tools | Applications not connected to SSO; no leaver checklist | Connect everything to the identity provider; automate joiner-mover-leaver |

**When something in the estate breaks, a first-response routine:** (1) record a ticket with the exact symptom and time; (2) establish the scope: one user, one site, or everyone? (3) look at the map: which components does every affected user share? (4) check monitoring and recent changes for those components first; (5) restore service, then decide whether a problem record is needed. C01-L18 turns this into a full layer-by-layer method.

## 10. Best practices

- **Keep an up-to-date map.** A diagram like C01-D14 plus an inventory (or CMDB) is the first thing an engineer reaches for in an incident. Out-of-date maps are worse than none, so update them as part of each change.
- **Remove single points of failure where the cost of downtime justifies it,** and write down the ones you accept on purpose (such as one internet line per shop with cash as the fallback).
- **One identity per person, connected to everything through SSO, protected by MFA.** Automate joiner-mover-leaver.
- **Test restores, not just backups.** Schedule them and record the result as evidence.
- **Make changes small, recorded and reversible.** Every change has a ticket, a plan, a way to check success and a way back. Automation (C13, C14) makes this cheap.
- **Monitor what users experience, not just what machines report.** "Can a till place an order?" matters more than "CPU below 80%".
- **Choose where a workload runs per workload**, using reasons (variability, data rules, existing hardware, skills, cost), not fashion.
- **Learn the neighbouring roles.** Most real incidents cross team boundaries; engineers who can talk to the network, identity and database teams in their own vocabulary resolve them faster.

## 11. Knowledge check

1. **(Multiple choice)** Which kind of storage gives a server a raw block device over a dedicated network, which the server then formats with its own filesystem?
   a) NAS b) SAN c) Object storage d) A USB flash drive
2. **(Multiple choice)** Brewbase owns its servers but rents space, power, cooling and physical security in someone else's data centre. Which model is this?
   a) On-premises b) Colocation c) Public cloud d) Software as a service
3. **(Conceptual)** Explain the difference between an incident and a problem, using one Brewbase example for each.
4. **(Scenario)** Classify each as incident, problem, change or service request: (a) "Replace the core switch in the rack on Saturday night"; (b) "Shop 2's tills cannot place orders right now"; (c) "A new barista needs a till login"; (d) "Find out why the ordering app has slowed down every Friday for a month".
5. **(Calculation)** An SLA promises 99.95% availability per 30-day month. How many minutes of downtime does that allow? Show your working.
6. **(Scenario)** A blog post from 2022 tells you to manage users with `Connect-MsolService` and calls the identity service "Azure AD". What has changed since it was written, and what should you use instead?
7. **(Matching)** Which role would you expect to own each task? (a) The VPN tunnel between Shop 5 and the rack is down. (b) PostgreSQL queries for the ordering app have become slow. (c) Setting the ordering app's availability target and leading its incidents. (d) Building the pipeline that tests and deploys each new version of `orders-api`.
8. **(Calculation)** A colocation rack has a 2,000 W allocation, and your team's rule is to keep sustained load under 80% of it. The rack holds three servers drawing 500 W each and a switch drawing 80 W. Is the rack within the rule? How much heat, in BTU/h, must the facility remove?
9. **(Conceptual)** A colleague says: "Our file server mirrors every write to a second disk, and the database replicates to a second server, so we don't need backups." Give two reasons why this is wrong.

Answers with explanations: [`../exercises/L17_answers.md`](../exercises/L17_answers.md)

## 12. Practical assignment

**Infrastructure brief for Brewbase's expansion.** Brewbase will open four new shops next quarter. At the same time, the business wants a new back-office "loyalty points" service, and the IT lead proposes running it on a third virtualisation host (2U, about 450 W typical) in the existing colocation half rack (21U, 2,000 W allocation, current load 9U and 1,180 W as in section 7). Brewbase's own rule is to keep sustained rack power under 80% of the allocation.

**Requirements:**

1. **Shop kit list.** For one new shop, list every infrastructure component it needs (at least six), with one line on what each is for and which role owns it.
2. **Rack check.** Calculate whether the third host fits the rack by space and by power, including the 80% rule. State the result clearly and suggest at least two options if it does not fit.
3. **Hosting recommendation.** Recommend whether the loyalty service should run in the colocation rack or in the public cloud. Give at least two reasons for your choice and one risk or downside of it.
4. **ITSM records.** Name the record type (incident, problem, change or service request) for each of: (a) ordering laptops and accounts for the four new shop managers; (b) installing the third host; (c) on opening day, Shop 7's tills cannot reach the ordering app; (d) the same failure then appears at all four new shops, and the cause is not yet known.
5. **Identity.** In three or four sentences, describe what happens to a new shop manager's identity on their first day and on their last day, using the terms Active Directory, Entra ID, SSO, joiner and leaver correctly.

**Acceptance criteria:**

- The kit list includes at least the till devices, Wi-Fi, a switch, a router/firewall, an internet connection, and a way of reaching the colo (such as a VPN), each with a correct owning role.
- The rack calculation shows units and watts with working, and the conclusion matches the numbers (check against the reference solution).
- The hosting recommendation has at least two reasons and one downside, each tied to a property of the workload or of the model (not "cloud is modern").
- All four ITSM classifications are correct.
- The identity paragraph uses all five terms correctly and mentions removing access, not just adding it.

Hints (open only after a real attempt): [`../exercises/L17_hints.md`](../exercises/L17_hints.md) · Reference solution (open last): [`../exercises/L17_solution.md`](../exercises/L17_solution.md)

## 13. Lesson summary

- An organisation's **IT estate** includes facilities, servers, storage, network devices, identity, end-user devices, cloud and SaaS, plus the processes and people that run them.
- **Data centres** provide racks (measured in U), layered power (utility, UPS, generator, PDUs, dual supplies), cooling (hot and cold aisles) and physical security. Small racks often run out of power before space.
- **NAS** shares files, **SAN** shares blocks, **object storage** stores objects over HTTP. **Backups** are separate, tested copies (3-2-1); RAID and replication are not backups.
- **Switches** connect a LAN, **routers** connect networks, **firewalls** filter traffic, **VPNs** join sites, **load balancers** spread requests across healthy servers.
- **Active Directory** is the on-premises directory; **Microsoft Entra ID** (formerly Azure AD) is Microsoft's cloud identity service; **SSO** lets one sign-in reach many applications. Joiner-mover-leaver keeps access correct.
- Workloads run **on-premises**, in **colocation**, in the **public cloud**, or a **hybrid** of these; choose per workload.
- **ITSM** separates **incidents** (restore service), **problems** (remove causes), **changes** (alter safely) and **service requests** (fulfil standard asks), all tracked as tickets with priority from impact × urgency.
- **Monitoring** and **on-call** catch failures before users report them; each extra "nine" of availability cuts allowed downtime by ten.
- Each engineering role owns a part of the estate; this programme's courses map onto those parts.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Red Hat Topics](https://www.redhat.com/en/topics) (Red Hat): short explainers on storage types, virtualisation, cloud and hybrid cloud. Vendor-authored, so examples favour Red Hat products.
- [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) (Professor Messer): free videos on hardware, networking devices, virtualisation and troubleshooting, useful if you are heading for a help desk or infrastructure role.
- [Tech Fundamentals](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill): free (registration required) course covering networking, encryption and virtualisation fundamentals before cloud study.
