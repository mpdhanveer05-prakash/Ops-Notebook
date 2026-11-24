---
id: C21-L03
title: "Threat modelling Brewbase"
course: C21
module: C21-M1
lesson_number: 3
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Threat modelling answers four questions: what are we building, what can go wrong, what will we do about it, and did we do a good enough job? A threat model for Brewbase gives every later security control a reason to exist — instead of "we added SAST because the platform team said to," the team can say "SAST catches A03 injection which we identified as a T2 threat in the order placement flow." This lesson teaches the data-flow diagram method with STRIDE, produces a versioned threat model committed to the repository, and maps the top threats to controls taught in this course.

## 2. Prerequisites

- C21-L02: OWASP Top 10:2025 and API risks on a live target

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Draw a data-flow diagram of Brewbase with trust boundaries, data stores and external actors
2. Identify threats using STRIDE and rank them with likelihood and impact
3. Convert the top threats into backlog items linked to controls
4. Justify when a threat model must be revisited

## 4. Conceptual explanation

### The four questions of threat modelling

1. **What are we building?** — Data-flow diagram (DFD) with trust boundaries, processes, data stores, external actors, and data flows
2. **What can go wrong?** — STRIDE analysis per DFD element
3. **What will we do about it?** — Risk decision: mitigate, transfer, avoid, accept
4. **Did we do a good enough job?** — Review checklist and tracking

### Data-flow diagram (DFD) elements

| Symbol | Meaning |
|---|---|
| Rectangle | External entity (actor outside the system) |
| Circle / rounded box | Process (code that transforms data) |
| Parallel lines | Data store (database, file, queue) |
| Arrow | Data flow (direction of data movement) |
| Dashed rectangle | Trust boundary (a line a threat can cross) |

**Brewbase trust boundaries:**
1. Internet ↔ load balancer (untrusted external actors)
2. Load balancer ↔ web tier (edge of the application)
3. Web tier ↔ internal services (service-to-service trust, authenticated)
4. Internal services ↔ database (database network, restricted)
5. CI/CD pipeline ↔ production cluster (deployment trust boundary)

### STRIDE per element

STRIDE is applied to each process and data flow in the DFD:

| Letter | Threat type | Applies to | Brewbase example |
|---|---|---|---|
| **S** | Spoofing | Processes, actors | Attacker poses as orders-api to access inventory |
| **T** | Tampering | Data flows, stores | Attacker modifies an order in transit or in the database |
| **R** | Repudiation | Processes, actors | Customer denies placing an order; no audit log |
| **I** | Information disclosure | Data flows, stores | Order details returned for a different user (BOLA) |
| **D** | Denial of service | Processes, data flows | Search endpoint with no pagination limit |
| **E** | Elevation of privilege | Processes | User token used to access admin endpoints |

### Risk rating

A simple 1–5 scale is sufficient for most teams:

```
Risk = Likelihood × Impact

Likelihood: 1 (very unlikely) to 5 (almost certain)
Impact:     1 (negligible) to 5 (catastrophic)

Risk score: 1–8 = Low; 9–15 = Medium; 16–20 = High; 21–25 = Critical
```

### Risk decisions

| Decision | Meaning | When |
|---|---|---|
| **Mitigate** | Implement a control to reduce likelihood or impact | Risk score ≥ 9; control cost < residual risk cost |
| **Accept** | Acknowledge and document; no control | Risk score < 9; control cost > residual risk cost |
| **Transfer** | Move risk to a third party (insurance, SLA) | Operational risk; cyber insurance |
| **Avoid** | Do not build the feature | Risk score = Critical; no proportionate control exists |

### OWASP Threat Dragon

OWASP Threat Dragon is an open-source threat modelling tool. It stores threat models as JSON and runs as a desktop app or Docker container. Committing the JSON to the repository makes the threat model a versioned artefact that changes with the code.

```bash
# Run Threat Dragon in Docker
docker run --rm -d -p 3001:3001 \
  owasp/threat-dragon:latest

# Access at http://localhost:3001
# Models are stored as JSON files; commit to: docs/threat-models/
```

### When to revisit the threat model

A threat model must be updated when:
- A new external integration is added (new actor or trust boundary)
- Authentication or authorisation logic changes
- A new data store is introduced or existing data store changes sensitivity
- The deployment architecture changes (new network zone, new cloud provider)
- A significant vulnerability is disclosed in a dependency

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "Internet (untrusted)"
        CUSTOMER[Customer\nbrowser]
        ATTACKER[Attacker]
    end

    subgraph "Edge"
        LB[Load Balancer\n+ TLS termination]
    end

    subgraph "Application tier"
        WEB[Web API\nGateway]
        ORDERS[orders-api]
        INVENTORY[inventory-api]
        WORKER[background worker]
    end

    subgraph "Data tier"
        DB[(PostgreSQL)]
        QUEUE[(Redis queue)]
        VAULT[OpenBao\nsecrets]
    end

    subgraph "CI/CD"
        PIPELINE[Build pipeline\nGitHub Actions]
        REGISTRY[Container\nregistry]
    end

    CUSTOMER -->|HTTPS| LB
    ATTACKER -->|HTTPS| LB
    LB --> WEB
    WEB --> ORDERS
    WEB --> INVENTORY
    ORDERS --> DB
    ORDERS --> QUEUE
    WORKER --> DB
    WORKER --> QUEUE
    ORDERS --> VAULT
    PIPELINE --> REGISTRY
    REGISTRY --> WEB
    REGISTRY --> ORDERS

    style ATTACKER fill:#ea4335,color:#fff
    style DB fill:#1565c0,color:#fff
    style VAULT fill:#ff6f00,color:#fff
```

## 6. Real-world engineering examples

**The threat model that prevented a supply chain attack:** A startup building a payment processing service threat-modelled their CI/CD pipeline as a trust boundary. This surfaced a threat: "attacker injects malicious code through a compromised dependency." The mitigation: pin all dependencies by hash, use Sigstore signing for all container images, and add provenance verification before deploy. Six months later, a popular npm package was compromised in a supply chain attack. The startup's pipeline rejected the tampered package because the hash no longer matched. A competitor who had not pinned dependencies deployed the compromised version.

**The threat model that was never revisited:** A logistics API was threat-modelled at launch with no external webhook integrations. Two years later, a developer added a "notify webhook URL" feature without updating the threat model. The webhook URL field accepted any URL, including internal metadata endpoints — a classic SSRF. The threat model had no T-S-S-I threat for the new webhook flow. The vulnerability was found in a pen test 18 months after deployment, after thousands of customers had used the feature. Post-incident: a "has the DFD changed?" question was added to the PR template for all external integration work.

**The STRIDE session that found 23 threats in 90 minutes:** A DevSecOps squad used STRIDE-per-element in a whiteboard session on the Brewbase order placement flow. In 90 minutes they identified 23 threats. Of those, 14 were already mitigated by existing controls; 7 were accepted at low risk; 2 were new backlog items (a repudiation gap in audit logging and a denial-of-service risk on the checkout endpoint). Without the session, those 2 issues would have lived in production indefinitely.

## 7. Technical demonstration

```bash
# threat-model structure for Brewbase
# Stored as JSON in docs/threat-models/brewbase-orders.json

# Using Threat Dragon's CLI or manual JSON:
cat docs/threat-models/brewbase-orders.json | jq '.threats[] | {title, stride, risk, mitigation}'

# Output (excerpt):
# {
#   "title": "BOLA: order ID enumeration",
#   "stride": ["information-disclosure"],
#   "risk": {"likelihood": 4, "impact": 4, "score": 16},
#   "mitigation": "Authorization check WHERE order_id = ? AND user_id = current_user"
# }

# Map top 8 threats to controls and course lessons:
cat << 'EOF'
Threat 1: SQL injection in order search
  STRIDE: Tampering, Information Disclosure
  Risk:   High (5×5=25)
  Control: Parameterized queries; Semgrep rule (C21-L05)
  Lesson: C21-L05

Threat 2: BOLA — order ID enumeration
  STRIDE: Information Disclosure
  Risk:   High (4×4=16)
  Control: Ownership check in DB query; DAST authenticated scan (C21-L07)
  Lesson: C21-L07

Threat 3: Leaked database password in CI logs
  STRIDE: Information Disclosure
  Risk:   Critical (5×5=25)
  Control: Gitleaks pre-commit; Vault dynamic credentials (C21-L04, C21-L22)
  Lessons: C21-L04, C21-L22

Threat 4: Unsigned container image in production
  STRIDE: Tampering (supply chain)
  Risk:   High (3×5=15)
  Control: Cosign signing; Kyverno signed-images-only (C21-L15, C21-L20)
  Lessons: C21-L15, C21-L20

Threat 5: Denial of service on checkout endpoint
  STRIDE: Denial of Service
  Risk:   Medium (3×3=9)
  Control: Rate limiting at gateway; pagination limit (design)
  Lesson: C21-L01 (design control)

Threat 6: Privileged container in production
  STRIDE: Elevation of Privilege
  Risk:   High (3×4=12)
  Control: Checkov IaC scan; Kyverno admission policy (C21-L12, C21-L19)
  Lessons: C21-L12, C21-L19

Threat 7: Attacker executes shell in compromised pod
  STRIDE: Elevation of Privilege
  Risk:   Medium (3×4=12)
  Control: Falco runtime detection; non-root + read-only FS (C21-L26)
  Lesson: C21-L26

Threat 8: Outdated transitive dependency with RCE CVE
  STRIDE: Tampering, Elevation of Privilege
  Risk:   High (3×5=15)
  Control: OSV-Scanner; Trivy SCA; Dependabot (C21-L09)
  Lesson: C21-L09
EOF
```

## 8. Hands-on lab

See [labs/LAB03_threat_model/README.md](../labs/LAB03_threat_model/README.md).

**Goal:** Model Brewbase in OWASP Threat Dragon (desktop or container), commit the model JSON to the repository, identify at least twelve threats across all six STRIDE categories and map the top eight to controls and course lessons.

**Success criteria:**
- Threat Dragon JSON file committed to `docs/threat-models/brewbase-orders.json`
- At least twelve threats, covering all six STRIDE letters
- Top eight threats have: STRIDE category, risk score, control type, and course lesson reference
- Control-mapping table is readable as a standalone document

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| DFD without trust boundaries | STRIDE analysis misses cross-boundary threats | Add trust boundaries first; every element's threat severity doubles when it crosses a boundary |
| Analysing only processes | Data stores and data flows omitted | Apply STRIDE-per-element to all DFD elements, not just processes |
| Accepting all threats as "low" to close the model | No actionable backlog items | Use the risk matrix; risk score ≥ 9 requires at least a documented mitigation plan |
| Never revisiting the model | Model diverges from the real system | Add a "did DFD change?" question to the PR template for new integrations |

## 10. Best practices

1. **Commit the threat model JSON alongside the code it describes** — a threat model in a wiki page gets stale; in version control it has a git blame and can be compared against the current DFD.
2. **Apply STRIDE to data flows, not just processes** — the most missed threats are on data flows crossing trust boundaries (e.g., API to database, CI pipeline to container registry).
3. **Map every threat to a control or a documented risk acceptance** — a threat with no decision is an unowned risk; it must be assigned to an owner with a due date.
4. **Revisit the threat model at every architectural milestone** — new external integrations, new data stores, and new network zones all change the threat surface.
5. **Time-box the STRIDE session** — a good threat model in 90 minutes is worth more than a perfect model that is never finished; use a facilitator to keep sessions from stalling.

## 11. Knowledge check

1. In a Brewbase data-flow diagram, a "trust boundary" represents:
   a) The boundary between dev and production environments
   b) A line in the diagram that separates zones of different trust levels, which a threat may cross
   c) The TLS termination point at the load balancer
   d) The boundary between microservices

2. STRIDE stands for Spoofing, Tampering, Repudiation, Information disclosure, Denial of service, and Elevation of privilege. Which STRIDE category applies to a customer denying that they placed an order?
   a) Spoofing
   b) Tampering
   c) Repudiation
   d) Denial of service

3. A threat with likelihood 4 and impact 5 has a risk score of:
   a) 9
   b) 16
   c) 20
   d) 25

4. The threat model must be revisited when:
   a) A new developer joins the team
   b) A new external integration is added, changing the DFD
   c) The CI pipeline is updated with a new version of an existing tool
   d) The application's load increases significantly

**Answers:** 1-b, 2-c, 3-c, 4-b

## 12. Practical assignment

1. Create a DFD for the Brewbase checkout flow: customer → web API → orders-api → PostgreSQL → Redis queue → worker → payment API. Add trust boundaries and label every data flow. Identify at least one threat per DFD element.
2. For each of the six STRIDE categories, write a Brewbase-specific threat that is NOT in the lesson's top-eight list. Assign a risk score and a proposed control.
3. Research OWASP Threat Dragon versus Microsoft Threat Modeling Tool versus Threagile. For a 5-person squad with no security engineer, which tool would you recommend, and why? Consider ease of use, CI/CD integration, and output format.

## 13. Lesson summary

Threat modelling answers four questions: what are we building, what can go wrong, what will we do, and did we do a good job. Data-flow diagrams with trust boundaries are the foundation. STRIDE per element generates threats across all six categories. Risk = likelihood × impact; a score ≥ 9 requires a mitigation plan. The top eight Brewbase threats map directly to controls taught across this course — giving every scanner and policy a reason to exist. Commit the threat model JSON to the repository so it evolves with the codebase. Revisit it whenever the DFD changes.

## 14. Further learning

- [OWASP Threat Dragon](https://owasp.org/www-project-threat-dragon/) — desktop and Docker versions
- [Threat modelling manifesto](https://www.threatmodelingmanifesto.org/) — values and principles
- [Adam Shostack: Threat Modeling book](https://www.oreilly.com/library/view/threat-modeling/9781118809990/) — the definitive reference
- [OWASP Threat Modeling Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Threat_Modeling_Cheat_Sheet.html) — quick reference
- [Threagile](https://threagile.io/) — threat-model-as-code with YAML input and PDF output
