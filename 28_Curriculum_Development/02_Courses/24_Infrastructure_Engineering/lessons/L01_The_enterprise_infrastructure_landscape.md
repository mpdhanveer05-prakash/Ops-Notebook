---
id: C24-L01
title: "The enterprise infrastructure landscape"
course: C24
module: C24-M1
lesson_number: 1
status: draft
validated_on: null
level: intermediate
type: concept
estimated_minutes: 120
---

## 1. Lesson introduction

Infrastructure and systems engineers own the physical and virtual layer that every application runs on. This lesson maps that landscape: what the role owns, how an enterprise estate is structured across facilities, compute, storage, identity, and operations, and how the Brewbase Coffee Co. scenario (a head office, a data centre, a secondary site and 40 shops) illustrates all of it.

## 2. Prerequisites

- C02-L25: Linux administration capstone
- C03-L01: Windows Server introduction
- C04-L01: Networking fundamentals

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the layers of an enterprise estate and who owns each
2. Compare on-premises, colocation, hybrid and cloud hosting on cost, control, risk and lead time
3. Explain the lifecycle of infrastructure from requirement to decommissioning
4. Produce a current-state inventory and dependency map for a sample organisation

## 4. Conceptual explanation

### What infrastructure engineers do

Infrastructure and systems engineers design, build and operate the physical and virtual foundations that every application depends on. Their day-to-day covers:

- **New deployments**: sizing, procuring and building servers, storage and networking for new services
- **Operations and change**: patching, upgrading, expanding capacity, responding to failures
- **Design decisions**: choosing hypervisors, storage architectures, identity structures and DR strategies
- **Documentation and runbooks**: maintaining the source of truth so that the team can operate at 3am without the person who built it

The role is distinct from DevOps (which owns the pipeline and deployment automation) and SRE (which owns reliability targets and error budgets for running services). Infrastructure engineers own the substrate those practices run on.

### Layers of an enterprise estate

An enterprise estate has seven layers, each with its own owner and failure modes:

| Layer | What it contains | Typical owner |
|---|---|---|
| **Facilities** | Data centres, power (UPS, PDUs, A/B feeds), cooling, physical security, out-of-band management | Facilities / DC operations |
| **Network** | Switches, routers, firewalls, WAN links, load balancers | Network engineering |
| **Compute** | Servers, hypervisors, virtual machines | Infrastructure engineering |
| **Storage** | SANs, NASes, local disks, backup targets | Infrastructure / storage engineering |
| **Identity** | Active Directory, LDAP, PKI, MFA, PAM | Identity / security |
| **Platforms** | Kubernetes, PaaS, middleware, databases | Platform / DevOps |
| **Operations** | Monitoring, change, incident, problem, CMDB | Infrastructure + all teams |

When a layer fails, all layers above it are affected. DNS failure (identity layer) breaks login for every service. Storage failure pauses every VM whose disks sit on that array. Understanding the dependency chain is what separates an infrastructure engineer from a server administrator.

### Data-centre building blocks

**Power:** Enterprise DCs run A/B power feeds from separate circuits. Each server has two power supplies connected to different PDUs (power distribution units), which connect to separate UPS (uninterruptible power supply) units. When one feed fails, the other takes the full load. UPS units run on diesel generators when mains power fails.

**Cooling:** Servers generate about 1 kW of heat per 1U server at full load. Hot-aisle/cold-aisle rack layouts direct cool air to the fronts of servers and hot exhaust to the rear. DCs are rated in PUE (Power Usage Effectiveness); 1.4 is typical for enterprise, 1.1 is excellent for hyperscale.

**Out-of-band management:** Every production server has a BMC (Baseboard Management Controller), sold as iDRAC (Dell), iLO (HPE) or IMM (Lenovo). The BMC runs independently of the OS and allows remote power control, console access, firmware updates and hardware sensor monitoring via IPMI or Redfish. This is how you recover a server whose OS is completely unresponsive.

**Server hardware anatomy:** A typical 2-socket server has:
- 2 × CPU sockets (each with 24-96 cores and 6-12 memory channels)
- 16-24 × DIMM slots (memory must be populated symmetrically for full bandwidth)
- 2-4 × NICs (10/25/100 GbE)
- 2 × HBAs (optional, for SAN connectivity)
- Local NVMe for the OS and local scratch; SANs or NAS for shared storage

### Hosting models

| Model | Description | CapEx | OpEx | Control | Lead time | Brewbase example |
|---|---|---|---|---|---|---|
| **On-premises** | Equipment in your own building | High | Low | Full | 12–26 weeks (procurement) | Brewery production systems |
| **Colocation** | Your equipment in someone else's DC | High | Medium | Full hardware | 2–8 weeks | Head office internet edge |
| **Hybrid** | Mix of on-premises and cloud | Mixed | Mixed | Partial | Variable | Shops on a cloud SDWAN with on-prem AD |
| **Public cloud** | Rented compute with no owned hardware | Zero | High | API-level | Minutes | Dev/test environments |

The choice is not "cloud vs on-prem" but which model fits each workload's cost, latency, compliance and risk profile.

### Estate inventory and CMDB

A source of truth is a machine-readable record of everything in the estate. Without it:
- You cannot answer "what breaks if this switch fails?"
- You cannot plan a firewall change that only affects the right servers
- You cannot produce a DR plan

**NetBox** is the most widely deployed open-source CMDB. It models:
- Sites, racks, devices, interfaces, power feeds
- IP address management (IPAM): prefixes, addresses, VLANs
- Virtual machines, clusters, service relationships
- Cables and patch panels

For the Brewbase lab, a YAML file replaces NetBox initially (NetBox runs in containers; labs add it when available).

### Dependency mapping

A dependency map answers: "if X fails, what else fails?" Draw it as a directed graph:

```
DNS (AD-DC01) → Authentication → Every service
AD (AD-DC01) → Authentication → Every service
SAN-01 (iSCSI) → VM storage → VM-ORDERS, VM-INVENTORY, VM-WEB
VIP-01 (keepalived) → Load balancer → Orders API, Inventory API
```

This map drives:
- **Change risk assessment**: is the component in the blast radius?
- **Maintenance windows**: which dependencies must be stable first?
- **DR recovery order**: recover identity and DNS before applications

### Infrastructure lifecycle

```
Requirement → Design → Procure → Build → Test → Operate → Refresh → Decommission
```

**Procurement lead times:** A server order takes 4–26 weeks depending on supply chain. This is the reason infrastructure teams size for 2–3 years of growth, not today's load. Cloud avoids procurement but adds variable cost.

**Data sanitisation at decommission:** Before a server leaves your control, all storage must be sanitised. NIST 800-88 defines three methods: Clear (overwrite), Purge (cryptographic erase or vendor-specific), and Destroy (physical). The method depends on the data classification of what the drive held.

### The Brewbase scenario

Brewbase Coffee Co. has:
- **Head office**: 150 staff, file and print servers, payroll, HR applications; a Hyper-V cluster
- **Data centre (DC1)**: Orders API, Inventory API, payment processing, database tier, Kubernetes cluster, AD primary DC; 20 physical servers
- **Secondary site (DC2)**: DR replica of DC1; 8 servers; Proxmox cluster
- **40 retail shops**: thin clients or point-of-sale terminals; internet-connected to head office over SD-WAN; a local read-only domain controller at each site
- **Shared services**: AD forest brewbase.local, 3 DCs (DC1-primary, HO-secondary, DC2-RODC-per-shop), DNS, DHCP, internal CA

This scenario is used in every lab in the course. All labs fit on a single host with nested virtualisation.

## 5. Architecture and working principles

```mermaid
graph TD
    SHOPS["40 Retail Shops\n(RODC per shop)"]
    HO["Head Office\n(Hyper-V, AD secondary)"]
    DC1["Data Centre DC1\n(Primary: orders, inventory, AD)"]
    DC2["Secondary Site DC2\n(DR replica, Proxmox)"]
    NET["WAN / SD-WAN"]

    SHOPS -- SD-WAN --> HO
    HO -- leased line --> DC1
    DC1 -- replication --> DC2

    style DC1 fill:#1565c0,color:#fff
    style DC2 fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The dependency map that saved the migration:** A UK retailer planned a firewall firmware upgrade. Their CMDB showed 12 servers behind the firewall. Their actual dependency map (drawn from flows, not from the CMDB) showed 47 services depending on those servers, including an undocumented payment gateway. The upgrade was rescheduled from a Thursday 11pm window to a Sunday 2am window, with a rollback playbook. Without the map, the payment gateway would have failed during evening trading.

**The procurement surprise:** A bank needed to expand its virtualisation cluster. The procurement process took 6 months (vendor selection, security review, tendering, delivery). The engineers had sized for today's load, not 6 months of growth. By delivery day, the cluster was already at 85% capacity. The lesson: procure for 3 years; infrastructure is not elastic.

**The decommission that wasn't:** A telco decommissioned an "unused" server whose hostname appeared on no monitoring dashboard and no service record. The server was running a cron job that reset daily an authentication token used by 200 IoT devices in the field. When the server was powered off, 200 devices stopped checking in. The incident took 4 hours to diagnose. Post-incident: nothing is decommissioned without a 30-day "power off and monitor" period.

## 7. Technical demonstration

```bash
# Simple YAML estate inventory (source of truth)
# estate/inventory.yaml
---
sites:
  - id: dc1
    name: "Data Centre 1"
    address: "brewbase-dc1.local"
  - id: dc2
    name: "Secondary Site"
    address: "brewbase-dc2.local"

servers:
  - hostname: brew-dc01
    role: active-directory-dc
    site: dc1
    ip: 10.0.1.10
    os: "Windows Server 2025"
    cpu_sockets: 2
    ram_gb: 32
    bmc_ip: 10.0.254.10
  - hostname: brew-orders01
    role: orders-api
    site: dc1
    ip: 10.0.1.20
    os: "Rocky Linux 9"
    cpu_sockets: 2
    ram_gb: 64
    bmc_ip: 10.0.254.20
  - hostname: brew-dr01
    role: dr-replica-host
    site: dc2
    ip: 10.1.1.10
    os: "Proxmox VE 8"
    cpu_sockets: 2
    ram_gb: 128
    bmc_ip: 10.1.254.10

dependencies:
  - service: orders-api
    depends_on: [brew-dc01, brew-orders01, san-01]
    rpo_hours: 1
    rto_hours: 4
```

```python
# Validate inventory and produce dependency report
import yaml, sys

with open("estate/inventory.yaml") as f:
    inv = yaml.safe_load(f)

print("=== Brewbase Estate Summary ===")
print(f"Sites: {len(inv['sites'])}")
print(f"Servers: {len(inv['servers'])}")

by_site = {}
for s in inv["servers"]:
    by_site.setdefault(s["site"], []).append(s["hostname"])

for site, hosts in by_site.items():
    print(f"\n{site}:")
    for h in hosts:
        print(f"  {h}")

print("\n=== Service Dependencies ===")
for dep in inv.get("dependencies", []):
    print(f"{dep['service']}: depends on {dep['depends_on']}")
    print(f"  RPO {dep['rpo_hours']}h | RTO {dep['rto_hours']}h")
```

## 8. Hands-on lab

There is no technical lab for this lesson. The lab work begins in C24-L02 (building the actual lab estate).

**Design exercise:** For the Brewbase scenario, produce: (a) a dependency map (draw it on paper or as a Mermaid diagram) showing which services depend on DNS, AD, storage and power; (b) a one-page hosting model assessment — which workloads should stay on-premises and which could move to cloud, with justifications; (c) an infrastructure lifecycle table for each physical server, estimating its build date, expected refresh date and decommission date.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| CMDB not maintained after day 1 | Stale inventory leads to missed blast-radius analysis | Automate discovery (Redfish, SNMP, Ansible facts); make CI/CD update the CMDB |
| Sizing for today's load only | Procurement lead times mean you're always behind | Size for 2-3 years; build in a 30-40% headroom buffer |
| Decommissioning without dependency analysis | Silent failures of undocumented dependencies | 30-day "powered off, monitored" period; network flow analysis before final decommission |
| No BMC/out-of-band network | Cannot recover crashed OS remotely | Every production server gets a BMC on a management-only VLAN |

## 10. Best practices

1. **Draw the dependency map before any change** — the dependency map is a first-class engineering artefact, not an afterthought.
2. **Source of truth in version control** — the inventory YAML or NetBox export belongs in Git; changes go through pull requests.
3. **Size for 3 years** — procurement cycles are long; engineers who size for today's load will be ordering under pressure in 18 months.
4. **Every server has a BMC on a management VLAN** — out-of-band access is non-negotiable in production.
5. **Document the lifecycle** — every server should have a build date, expected refresh date and decommission plan recorded from day one.

## 11. Knowledge check

1. The correct order to restore services after a complete DC1 failure is:
   a) Applications → databases → storage → identity
   b) Identity and DNS → storage → databases → applications; because applications depend on databases, databases depend on storage and authentication, and all services depend on identity and DNS; restoring in this order prevents cascading failures at each layer
   c) Any order, since services are independent
   d) Storage → identity → applications → databases

2. The 7-layer estate model (facilities, network, compute, storage, identity, platforms, operations) is useful because:
   a) It maps to the OSI model
   b) It identifies which team owns each layer and shows the failure cascade: a failure in a lower layer immediately affects all layers above it; a facilities (power) failure takes down compute, which takes down storage, which takes down platforms; the model makes blast radius analysis systematic
   c) It is required by ITIL
   d) Cloud providers use the same model

3. An engineer should choose colocation over public cloud for:
   a) Development and testing environments that need to scale quickly
   b) Latency-sensitive or compliance-bound workloads that need dedicated hardware, predictable cost and full physical control, but whose organisation does not want to own and maintain a data centre building; common in financial services and healthcare
   c) Workloads that change in size daily
   d) Workloads with no networking requirements

4. Data sanitisation before decommissioning matters because:
   a) The drives may be reused in new servers
   b) Any drive that leaves your physical control could be recovered by an adversary — NIST 800-88 Clear (overwrite) is the minimum for internal reuse; Purge (cryptographic erase or vendor secure-erase) is required before external disposal; Destroy is required for the highest classification levels; without sanitisation, customer data, passwords and certificates can be recovered from discarded hardware
   c) SMART errors accumulate over time
   d) Drive encryption removes the need for sanitisation

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Draw the Brewbase dependency map as a Mermaid diagram (use the `graph TD` or `graph LR` format). Include: AD-DC01 (identity), DNS (AD-integrated), SAN-01 (storage), VM-ORDERS, VM-INVENTORY, VM-WEB, VIP-01 (floating load balancer VIP), and any internet connectivity. Annotate each dependency with the failure mode if the upstream component is lost.
2. For the Brewbase head office (150 staff, Hyper-V cluster, Windows file server, payroll application), write a one-page capacity plan: current resource usage (estimate), expected 3-year growth rate, recommended next procurement and justification.
3. Research IPMI and Redfish. What is the difference between them? Which is recommended for new server purchases in 2026? Write a one-paragraph recommendation for Brewbase's next server purchase, covering out-of-band management requirements.

## 13. Lesson summary

An enterprise estate has seven layers: facilities, network, compute, storage, identity, platforms, and operations. Each layer has an owner and a failure cascade upward. Infrastructure engineers design and operate the bottom four layers and contribute to operations. Hosting model decisions (on-premises, colo, hybrid, cloud) depend on cost, control, latency and compliance — most enterprises run hybrid. The lifecycle from procurement to decommission is 5–8 years for servers; sizing decisions must account for lead times. A source of truth (NetBox or inventory YAML) and a dependency map are first-class engineering artefacts. The Brewbase scenario — DC1 (primary), DC2 (DR), head office, 40 shops — frames every lab in this course.

## 14. Further learning

- [NetBox](https://netbox.dev/) — open-source CMDB and IPAM
- [Redfish standard](https://redfish.dmtf.org/) — out-of-band server management API
- [NIST SP 800-88](https://csrc.nist.gov/publications/detail/sp/800-88/rev-1/final) — media sanitisation guidelines
- [The ITIL 4 Foundation](https://www.axelos.com/certifications/itil-service-management/itil-4-foundation) — service management practices
