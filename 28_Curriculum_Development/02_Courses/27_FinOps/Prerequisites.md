# C27 FinOps and Cloud Cost Engineering: Prerequisites

> Draft · 2026-11-11 · Lesson IDs in other courses are given as course IDs until those syllabuses are final.

## Required prior knowledge

| You need to be able to... | Taught in | Used first in |
|---|---|---|
| Explain cloud service models, regions and zones, and the main compute, storage, database and network categories | C16 | C27-L01 |
| Explain basic cloud pricing ideas (pay as you go, reserved capacity, data transfer charges) | C16 | C27-L02 |
| Use one cloud provider's console, billing pages and resource hierarchy | C17, C18 or C19 | C27-L02 |
| Read tables and write simple SQL (SELECT, WHERE, GROUP BY, JOIN) | C05 (data handling) or prior experience | C27-L02 |

## Recommended prior knowledge

| Knowledge | Taught in | Needed for |
|---|---|---|
| Kubernetes requests, limits, quotas, HPA and Helm on kind | C15 | **Modules 5-7** (C27-L13 onward) |
| Python scripts with pandas or DuckDB | C05 | C27-L03, C27-L08, C27-L12, C27-L18 |
| Terraform configuration and plans | C13 | C27-L04, C27-L07 |
| Networking paths (NAT, private endpoints, zones) | C04 | C27-L10 |
| Prometheus queries and Grafana panels | C25 | C27-L14, C27-L17 |

## Self-assessment (10 questions)

1. What is the difference between an availability zone and a region, and why can traffic between zones cost money?
2. An instance costs USD 0.10 per hour on demand. What does it cost for a 30-day month if it runs all the time?
3. What is the difference between "pay as you go" and a one-year commitment, in risk terms?
4. Write a SQL query that returns total `cost` per `team` from a table `bill`, highest first.
5. Name two kinds of cloud resource that keep costing money after the server that used them is deleted.
6. In Kubernetes, what is the difference between a CPU request and a CPU limit?
7. What does a Terraform `default_tags` (or equivalent provider-level tagging) setting do?
8. Why can average CPU utilisation be a misleading basis for choosing an instance size?
9. What does NAT gateway "data processing" mean, and which workloads drive it?
10. What is a PromQL `rate()` function used for?

### Answer key

1. A region is a geographic area containing several isolated zones; providers charge for data crossing zone boundaries.
2. 0.10 × 24 × 30 = USD 72.
3. Pay as you go has no commitment risk but a higher rate; a commitment lowers the rate but you pay even if usage falls.
4. `SELECT team, SUM(cost) AS total FROM bill GROUP BY team ORDER BY total DESC;`
5. Examples: unattached block volumes, snapshots, allocated public IPs, load balancers, object storage.
6. The request is what the scheduler reserves for the pod; the limit is the maximum it may use (CPU over the limit is throttled).
7. It applies a set of tags to every taggable resource that provider creates, unless overridden.
8. Averages hide peaks; sizing to the average can cause throttling or failures at peak, so percentiles are used.
9. A per-GB charge for traffic passing through a NAT gateway; image pulls, package downloads and calls to public endpoints from private subnets drive it.
10. Per-second rate of increase of a counter over a time window.

**Scoring:** 8-10: start the course. 6-7: start, and use the refresher notes in each lesson.
**Fewer than 6:** if you missed 1-3 or 5, take C16 (and the cost lessons of your cloud course) first; if you missed 4,
practise SQL with the C05 data lesson before module 1; if you missed only 6 and 10, start but complete C15 and the
C25 PromQL basics before module 5.

## Hardware, software and accounts

- **Hardware:** 8 GB RAM is enough for modules 1-4; 16 GB recommended for the kind labs in modules 5-7. 20 GB disk.
- **Software:** Python 3 with DuckDB and pandas; a SQL client or notebook; Docker Engine or Podman with Compose v2;
  kind, kubectl, Helm 4; Infracost CLI. Versions pinned per lab.
- **Data:** the course datasets (sample FOCUS billing, utilisation, price sheet, invoices, order volumes).
- **Accounts:** none required. Optional: a free Infracost API key (registration) for C27-LAB07; your own cloud
  account for optional budget extensions (free if no resources are created).
- **Cost:** free.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to prove it |
|---|---|---|
| Query provider cost exports and explain amortised versus billed cost | C27-L02, C27-L03 | Complete C27-LAB06 within 45 minutes |
| Run showback with shared-cost allocation | C27-L04, C27-L05 | Pass C27-SV1 |
| Size commitment purchases with coverage and break-even analysis | C27-L12 | Pass C27-SV3 |
| Run OpenCost in production | C27-L14 | Complete C27-LAB16 and pass C27-SV4 |

Do not skip C27-L17 (unit economics): it is the skill that most distinguishes cost engineering from cost reporting.
