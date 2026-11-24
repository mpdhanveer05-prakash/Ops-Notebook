---
id: C21-L01
title: "Secure delivery as an engineering system"
course: C21
module: C21-M1
lesson_number: 1
status: draft
validated_on: null
level: intermediate
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

Security and delivery are often treated as competing forces: security slows things down; delivery shortcuts security. This lesson reframes them as one engineering system. The cost of fixing a vulnerability grows by an order of magnitude at every stage — design, build, deploy, run — which means shifting security left is not about bureaucracy, it is about being cheaper and faster. This lesson maps where controls live, who owns them, and what the NIST Secure Software Development Framework says every programme needs.

## 2. Prerequisites

- C11-L25: Security scanning in CI/CD pipelines
- C12-L18: Container image security basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how the cost and probability of a security defect change between design, build, deploy and run
2. Map the four NIST SSDF practice groups to concrete activities in a Brewbase pipeline
3. Compare blocking gates, warnings and asynchronous review, and justify which to use for a given control
4. Describe the responsibilities of developers, platform teams, security teams and security champions

## 4. Conceptual explanation

### The cost of finding a defect late

The relative cost of fixing a defect increases at each stage of the software lifecycle:

| Stage | Relative cost | Who finds it | Time to fix |
|---|---|---|---|
| **Design** | 1× | Threat model, design review | Hours |
| **Code review** | 5× | PR review, SAST in IDE | Hours to days |
| **CI pipeline** | 10× | Automated scanners | Hours to days |
| **Production** | 100× | Monitoring, incident, bug report | Days to weeks |
| **After breach** | 1000× | Forensics, regulators, customers | Weeks to months |

**Shift left** means moving controls earlier (finding it in code review, not production). **Shield right** means runtime detection and response for the things that cannot be stopped earlier. Both are needed.

### NIST SSDF (SP 800-218)

The NIST Secure Software Development Framework has four practice groups:

| Group | Code | Key activities |
|---|---|---|
| **Prepare the Organisation** | PO | Establish roles, train staff, define tools, manage third-party risk |
| **Protect the Software** | PS | Protect code repos, build/deploy pipelines, build environments |
| **Produce Well-Secured Software** | PW | Threat model, secure design, code review, SAST, SCA, test, verify |
| **Respond to Vulnerabilities** | RV | Monitor, triage, remediate, disclose, audit |

For Brewbase, concrete examples:
- **PO**: security champions on each squad; Semgrep/Trivy in developer tooling
- **PS**: branch protection with required PR reviews; signed commits; protected CI runners
- **PW**: threat model at milestone; Gitleaks and Semgrep in pre-commit; Trivy in every image build
- **RV**: DefectDojo for vulnerability tracking; CVE SLAs; responsible disclosure policy

### Gates, guardrails and paved roads

Three approaches for introducing security controls:

| Approach | What it does | When to use |
|---|---|---|
| **Blocking gate** | Pipeline fails; PR cannot merge | High confidence findings; critical CVEs; leaked secrets |
| **Guardrail (warning)** | Pipeline passes with annotation; visible to developer | Medium confidence; informational findings; new patterns |
| **Paved road** | The secure path is the easy path; insecure paths require deliberate deviation | Defaults in frameworks; opinionated templates; shared libraries |

**The false-positive economy:** A gate that fires on 50 false positives per day will be bypassed or disabled within a week. Developer trust is the most important security metric for a pipeline control. Start with low noise; tune before escalating severity.

### Team topology for DevSecOps

| Role | Owns |
|---|---|
| **Developer** | Code security, fixing findings, writing security tests |
| **Platform team** | Scanner toolchain, pipeline templates, paved roads, admission policy |
| **Security team** | Threat intelligence, policy decisions, pen testing, risk acceptance |
| **Security champion** | Embedded in squads; bridge between security and delivery teams |

Security champions are typically senior developers (1–2 per squad) with dedicated security training time (20% allocation). They review threat models, approve exception requests and triage findings before they reach the security team.

### Regulatory drivers

- **EU Cyber Resilience Act (2024)**: requires documented vulnerability management, SBOM, and security updates for 5–10 years for connected products
- **US secure software attestations (Executive Order 14028)**: US federal suppliers must attest SSDF compliance via self-attestation or third-party assessment
- **India DPDP Act (2023)**: requires personal data protection, security measures and breach notification within 72 hours for digital platforms serving Indian users

## 5. Architecture and working principles

```mermaid
graph LR
    subgraph "Shift Left"
        D[Design\nThreat model]
        C[Code\nSAST · Secrets · SCA]
        PR[PR Review\nSecurity checklist]
        CI[CI Pipeline\nAll scans · gates]
    end

    subgraph "Shield Right"
        DEPLOY[Deploy\nIaC scan · Image scan · Admission]
        RUN[Runtime\nFalco · OPA · RBAC audit]
        MONITOR[Monitor\nAlerts · DefectDojo · RV]
    end

    D --> C --> PR --> CI --> DEPLOY --> RUN --> MONITOR

    style D fill:#34a853,color:#fff
    style C fill:#34a853,color:#fff
    style PR fill:#34a853,color:#fff
    style CI fill:#fbbc04,color:#000
    style DEPLOY fill:#ff9900,color:#000
    style RUN fill:#ea4335,color:#fff
    style MONITOR fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The scanner that nobody trusted:** A platform team added Semgrep to the CI pipeline and set all findings to `error`. On the first day, 1,200 findings were reported across the monorepo. Developers added `# nosemgrep` to every line and opened a PR to remove the step. The platform team had not tuned the rules or engaged developers. Resolution: rules were narrowed to 15 high-confidence findings, all others moved to `warning`, and a security champion ran a 1-hour session showing real examples. Adoption improved within 2 weeks.

**The design review that prevented six months of rework:** A new feature for Brewbase orders required passing payment details through three services. A 2-hour threat model review at design time identified that one intermediate service would be logging full request bodies — including payment data. Fixing the design cost 2 days. If discovered after launch, it would have required a full GDPR/PCI notification, service rearchitecture, and a data-wipe exercise estimated at 6 months. Cost ratio: 2 days vs 6 months.

**The security champion that became the multiplier:** A squad at a fintech built their own authentication library. The embedded security champion attended a Semgrep training and wrote a custom rule that detected incorrect JWT signature verification (a common library misuse). The rule found 4 live vulnerabilities across 8 repositories, all in production, before anyone else noticed. Time to find: 20 minutes after rule deployment.

## 7. Technical demonstration

```bash
# NIST SSDF practice mapping for Brewbase
# This is a documentation exercise, not a command

# PO: Prepare the Organisation
# - Security champion assigned per squad (documented in team.yaml)
# - Tools defined and version-pinned in .devcontainer/security-tools.txt
# - Third-party components catalogued in SBOM (C21-L14)

# PS: Protect the Software
# Branch protection: enforce in GitHub/Forgejo settings
# - Require PR reviews (minimum 1)
# - Require status checks (security pipeline)
# - Restrict push to main

# PW: Produce Well-Secured Software
# In CI pipeline (GitHub Actions or Forgejo):
# .github/workflows/security.yml:
# jobs:
#   secrets:    gitleaks scan
#   sast:       semgrep or opengrep
#   sca:        osv-scanner
#   image:      trivy image
#   iac:        checkov
#   dast:       zap (on PR to staging)

# RV: Respond to Vulnerabilities
# - DefectDojo: centralised finding management (C21-L10)
# - SLA: critical CVE = 48h; high = 7d; medium = 30d; low = 90d
# - Responsible disclosure policy in SECURITY.md

# Check the false-positive rate of your gates
# Metric: (suppressed findings / total findings) × 100
# Target: < 20% suppression rate (more = gate is too noisy)
# Action: review weekly for first month; monthly after
```

## 8. Knowledge check

1. According to the relative cost model, finding a vulnerability in production costs approximately how much more than finding it at design time?
   a) 2× more
   b) 10× more
   c) 100× more
   d) 1,000× more

2. The NIST SSDF practice group "Respond to Vulnerabilities" (RV) covers:
   a) Threat modelling and secure coding practices
   b) Protecting repositories and build pipelines from unauthorized access
   c) Monitoring, triaging, remediating and disclosing vulnerabilities
   d) Establishing security training and tool policies

3. A security pipeline gate that blocks 50 builds per day on false positives will most likely:
   a) Be accepted as the cost of better security
   b) Be bypassed by developers adding suppression comments or removed from the pipeline
   c) Generate a team-wide security training requirement
   d) Increase developer security knowledge over time

4. The most appropriate enforcement approach for a low-confidence SAST finding category is:
   a) Blocking gate — always block uncertain findings
   b) Warning with annotation — visible to developer, pipeline passes
   c) Silent suppression — don't distract developers
   d) Email to security team — route around developers entirely

**Answers:** 1-c, 2-c, 3-b, 4-b

## 9. Best practices

1. **Measure the false-positive rate before setting gates to `error`** — start with `warning`, establish baseline noise, tune to <20% suppression, then promote to blocking.
2. **Map every control to a threat** — a control without a mapped threat is likely either redundant or mis-scoped; trace every scanner to a category from the threat model.
3. **Train security champions before deploying new tools** — a champion who can explain "why this finding matters" for their squad's context is worth more than the tool itself.
4. **Fix findings in the same sprint they are introduced** — a vulnerability backlog that grows by 50 per week is an unowned risk; teams without time-to-fix SLAs will deprioritise security indefinitely.
5. **Review the security posture at every architecture milestone** — a threat model is a living document; it must be revisited when the data model, trust boundaries or external integrations change.

## 10. Practical assignment

1. Map the Brewbase CI/CD pipeline (from the C11 course) to the four NIST SSDF practice groups. For each practice group, identify at least one control that already exists and at least one gap that this course will fill.
2. Write a one-page "security champion charter" for a Brewbase squad. Include: scope of responsibility, escalation path to the security team, time allocation expectation, and three metrics the champion will track.
3. Research the EU Cyber Resilience Act's requirements for vulnerability management. What does "coordinated vulnerability disclosure" require under CRA Article 13? How does that change the Brewbase SECURITY.md?

## 11. Lesson summary

Security and delivery are one system, not competing forces. The cost of fixing a vulnerability grows 100× from design to production. NIST SSDF provides four practice groups (PO, PS, PW, RV) that map directly to Brewbase pipeline controls. Use blocking gates for high-confidence, high-impact findings; warnings for medium confidence; paved roads for making the secure path the easy path. Developer trust is the most important metric for a gate — a gate that fires on false positives will be bypassed. Security champions embedded in squads multiply the security team's reach and reduce the cost of finding issues early.

## 12. Further learning

- [NIST SP 800-218 SSDF](https://csrc.nist.gov/publications/detail/sp/800-218/final) — the full framework
- [OWASP SAMM](https://owaspsamm.org/) — Software Assurance Maturity Model for measuring programme maturity
- [EU Cyber Resilience Act](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX%3A32024R2847) — full regulation text
- [Google: Building Secure and Reliable Systems](https://sre.google/books/building-secure-reliable-systems/) — Chapter 2 on security culture
- [OWASP DevSecOps Guideline](https://owasp.org/www-project-devsecops-guideline/) — practical DevSecOps integration guidance
