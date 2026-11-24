---
id: C22-L22
title: "Building and running an SRE practice"
course: C22
module: C22-M8
lesson_number: 22
status: draft
validated_on: null
level: advanced
type: concept
estimated_minutes: 100
---

## 1. Lesson introduction

The technical skills of SRE — SLOs, error budgets, blameless postmortems, chaos engineering — are only half the work. The other half is organisational: getting the team structure right, earning trust from product and development, sustaining the practice through growth and leadership change. This final lesson synthesises the course into a blueprint for building and sustaining an SRE practice, with particular focus on the GCC and Indian product engineering context.

## 2. Prerequisites

- C22-L01: What SRE is and how it implements DevOps
- C22-L02: Measuring and eliminating toil

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose the right SRE engagement model for a given team and org structure
2. Build an SRE onboarding programme for new engineers
3. Run the core SRE ceremonies: error budget review, game day, production readiness review
4. Navigate common organisational challenges: earning trust, handling the toil trap, managing scope creep

## 4. Conceptual explanation

### The SRE engagement models

Google defines three engagement models. Most GCC SRE teams use a hybrid.

| Model | Description | When to use |
|---|---|---|
| **Embedded SRE** | SREs are assigned to a product team full-time; they own the team's SLOs and reliability practices | Early-stage product, or a product with a history of repeated incidents |
| **Consulting SRE** | A central SRE team serves product teams on request (PRRs, SLO design, incident response) | Mature teams with strong reliability culture; SRE provides expertise, not ownership |
| **Enabling SRE** | SRE builds tools and platforms that allow product teams to operate reliably without SRE involvement | Scale problem: too many teams for embedded or consulting; invest in internal tooling |

For Brewbase (a single-product team, early SRE practice): start with **embedded SRE**, transition to **consulting** as the product team matures.

### The 50% rule

Google's SRE teams operate with a hard constraint: **no more than 50% of time on operational work (toil)**. The other 50% must be engineering work: building automation, improving observability, eliminating toil. This constraint is enforced by measuring toil (C22-L02) and refusing to allow toil to grow beyond 50%.

If the team exceeds 50% toil:
1. Measure what is causing the toil (alert noise, manual deployments, manual on-call tasks)
2. Freeze feature work temporarily and address the toil
3. If toil cannot be reduced, escalate to leadership: the team is under-resourced

The 50% rule is not aspirational. It is an operational constraint that keeps SRE sustainable.

### SRE team sizing

Minimum viable SRE team: **4 engineers**. This is the minimum for a sustainable on-call rotation (C22-L07). Below 4 engineers, the on-call burden is unsustainable and the team burns out.

Growth model:
```
4 engineers: basic on-call, SLO ownership, incident response
6 engineers: add project work (reliability automation, platform improvements)
8 engineers: add consulting capacity for other product teams
12+ engineers: add enabling SRE capacity (internal tooling, shared infrastructure)
```

For a GCC team supporting a single product (Brewbase): 4–6 engineers is the right size.

### The SRE onboarding programme

New SRE engineers need structured onboarding into the reliability culture and tools:

```markdown
## Week 1: Shadow and observe
- Day 1-2: Read the SLO document, error budget policy, and last 3 postmortems
- Day 3-4: Shadow on-call without paging responsibility
- Day 5: Run the error budget review meeting as a silent observer

## Week 2: Participate
- Day 1-5: Join the on-call rotation as secondary (non-primary)
- Run one chaos experiment in staging (from C22-L18)

## Week 3: First ownership
- Take a primary on-call shift (with experienced secondary)
- Own one action item from the most recent postmortem

## Week 4: Full participation
- Primary on-call rotation
- Own one SLO from end to end (specification, Prometheus recording rule, Grafana panel)
```

**Onboarding certificate:** At the end of week 4, the new SRE presents the SLO they owned (specification, implementation, alerting) in a 20-minute team review. This is the onboarding gate.

### The SRE ceremony calendar

The SRE practice is sustained through recurring ceremonies:

| Ceremony | Frequency | Duration | Participants | Output |
|---|---|---|---|---|
| **On-call handoff** | Weekly | 15 min | Outgoing + incoming on-call | Handoff notes (C22-L07 template) |
| **Error budget review** | Monthly | 60 min | SRE + product manager | Error budget status; policy actions if triggered |
| **Production readiness review** | Before major releases | 90 min | SRE + dev team | PRR checklist approval or blockers (C22-L12) |
| **Postmortem review** | After every Sev-1/Sev-2 | 60 min | SRE + dev + product | Postmortem document; action items (C22-L11) |
| **Game day** | Quarterly | 3 hours | SRE + dev + product | Game day report (C22-L19) |
| **Toil audit** | Quarterly | 60 min | SRE team | Toil percentage; toil reduction plan (C22-L02) |

### The error budget review meeting

The monthly error budget review is the most important SRE ceremony. It is the accountability mechanism that keeps SLOs real.

**Agenda (60 minutes):**
1. **Budget status** (10 min): What is the current error budget? How much has been consumed this month?
2. **Incident review** (15 min): Review the incidents that consumed the most budget. What pattern do they follow?
3. **Policy check** (10 min): Is any threshold from the error budget policy triggered? If so, what actions are required?
4. **SLO health** (10 min): Are the SLO targets still appropriate? Are they too tight (always burning) or too loose (never triggered)?
5. **Next 30 days** (15 min): What planned work might consume budget? What reliability improvements are planned?

**Output:** A written budget status (sent to product, engineering, and SRE mailing list within 24 hours).

### Earning trust from product and development

SRE is a partnership with product and development, not a police function. Trust is built through:

1. **Saying yes to releases** — the goal is not to block releases; it is to have an agreed process (PRR + SLO-driven canary) that makes releases safer
2. **Being present in incidents** — when an incident happens, SRE shows up and helps; they do not stand aside and critique
3. **Fixing toil collaboratively** — toil reduction projects (from C22-L02) are done with the development team, not imposed on them
4. **Sharing the postmortem** — a blameless postmortem that leads to real improvements builds trust; a postmortem that becomes blame assignment destroys it

### Handling the toil trap

The toil trap: a team that is good at operations gets assigned more operational work, until operations is 100% of the job and reliability does not improve. The 50% rule is the structural protection.

Signals that the team is in the toil trap:
- Toil audit shows >60% operational work for 2+ consecutive quarters
- SRE engineers are spending >4 hours/shift on manual on-call tasks
- Engineering projects are consistently deprioritised in favour of "urgent operational needs"

Response:
1. Quantify the toil (C22-L02) and present the numbers to leadership
2. Propose specific automation projects with estimated time savings
3. Set a hard boundary: "We will not onboard a new service unless we have capacity below 50% toil"

### The GCC SRE context

SRE teams at India-based GCCs face specific organisational challenges:

**Time zone overlap:** With the product and business stakeholders in US or Europe, the GCC SRE team may be on-call during their night. Mitigation: follow-the-sun rotation (C22-L07); ensure the GCC team owns the primary on-call during their business hours.

**Toil delegation from parent org:** The parent org may send toil to the GCC team under the assumption that it is "operational support." The 50% rule applies equally — document and escalate if the toil exceeds the threshold.

**Scope creep toward DevOps:** The GCC SRE team may gradually absorb deployment automation, CI/CD ownership, and infrastructure provisioning that is outside SRE scope. Maintain the boundary: SRE owns reliability (SLOs, incident response, postmortems); DevOps tooling belongs to a platform team.

**Career development:** SRE is a specialisation that is growing rapidly in the Indian product engineering market. Senior SRE engineers are increasingly finding leadership tracks within GCCs. Build a skills matrix and a levelling rubric from day one.

### SRE skills matrix (Brewbase team)

| Skill | L1 (Junior) | L2 (Mid) | L3 (Senior) |
|---|---|---|---|
| SLI/SLO design | Implements SLOs from spec | Designs SLOs for a service | Designs SLOs across services; identifies gaps |
| Alerting | Maintains existing alerts | Writes burn-rate alerts | Designs multi-window alert strategy |
| Incident response | Secondary on-call | Primary on-call IC | Incident commander for Sev-1 |
| Automation | Extends existing runbooks | Writes new runbooks + automation | Designs the automation strategy; sets 50% rule |
| Reliability design | Participates in PRR | Conducts PRR | Designs PRR process for new services |
| Chaos engineering | Runs existing experiments | Writes new experiments | Designs chaos programme |

## 5. Architecture and working principles

```mermaid
graph TD
    TRUST["Trust with product + dev\n(PRR, postmortems, joint releases)"]
    SLOS["SLO ownership\n(specification, implementation, alerting)"]
    ONCALL["Sustainable on-call\n(≤4 events/shift, 50% rule)"]
    CEREMONIES["SRE ceremonies\n(error budget review, game day, PRR)"]
    ONBOARDING["Onboarding programme\n(4-week, with certificate)"]
    SKILLS["Skills growth\n(skills matrix, levelling)"]

    TRUST --> SLOS & ONCALL
    SLOS & ONCALL --> CEREMONIES
    CEREMONIES --> ONBOARDING --> SKILLS

    style TRUST fill:#1565c0,color:#fff
    style CEREMONIES fill:#34a853,color:#fff
    style SKILLS fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The GCC SRE team that grew from 4 to 12 in two years:** A Bengaluru GCC started with a 4-person embedded SRE team for a single product. After 18 months: toil was at 35% (down from 65% at start), all Sev-1 incidents had postmortems, and the error budget review was the most attended meeting in the engineering organisation. The team was given 2 additional engineers and responsibility for a second product (consulting model). The key was the error budget review: by making budget consumption visible to product, the product team became invested in reliability improvements.

**The team that escaped the toil trap:** A platform engineering team was spending 80% of their time on operational work. The SRE lead quantified the toil (C22-L02): 45 manual deployment steps per week, 12 manual alert responses per week, 8 manual capacity scaling actions per week. They presented this to the VP of Engineering with a proposal: 4 months of project work would eliminate 60% of the toil. The VP approved. After 4 months: toil was at 42% and the team had capacity for a game day programme.

**The postmortem that rebuilt the relationship:** A development team had a poor relationship with SRE — they felt SRE was blocking their releases. After a Sev-1 incident (which was caused by an infrastructure change, not a code change), the SRE team ran a blameless postmortem that explicitly noted: "this incident was caused by a configuration change, not the application code; the development team's last 3 releases were within SLO." The postmortem action items were owned by SRE, not development. The relationship improved immediately.

## 7. Technical demonstration

```bash
# Monthly error budget report script (run after the error budget review)

# error_budget_report.sh — generate the monthly error budget status

NAMESPACE="brewbase-production"
PROMETHEUS_URL="${PROMETHEUS_URL:-http://localhost:9090}"
MONTH=$(date "+%Y-%m")

echo "=== Brewbase Error Budget Report: $MONTH ==="
echo ""

# Query current error budget remaining
echo "--- Availability SLO (target: 99.9%) ---"
echo "Query Prometheus:"
echo "  slo:error_budget:ratio{sloth_service='brewbase-orders-api'}"
echo "  (1.0 = full budget; 0.0 = fully consumed; negative = breach)"
echo ""

echo "--- Latency SLO (target: 99.5% under 500ms) ---"
echo "Query Prometheus:"
echo "  slo:error_budget:ratio{sloth_service='brewbase-orders-api-latency'}"
echo ""

echo "--- Active alerts ---"
curl -s "${PROMETHEUS_URL}/api/v1/alerts" | \
  python3 -c "
import json, sys
data = json.load(sys.stdin)
alerts = [a for a in data['data']['alerts'] if 'brewbase' in a['labels'].get('sloth_service','').lower()]
if not alerts:
    print('  No active SLO alerts')
for a in alerts:
    print(f'  ALERT: {a[\"labels\"][\"alertname\"]} ({a[\"state\"]})')
"

echo ""
echo "--- On-call summary (last 30 days) ---"
echo "  Review PagerDuty / Alertmanager history manually"
echo "  Count: significant events, escalations, pages outside business hours"
echo ""
echo "Report date: $(date '+%Y-%m-%d')"
echo "Generated by: error_budget_report.sh"
echo "To: sre-brewbase@team.example.com, product-brewbase@team.example.com"
```

## 8. Hands-on lab

This lesson's lab is a practice exercise, not a technical lab.

**Goal:** Conduct a 30-minute simulated SRE quarterly review. Using the Brewbase game day report from C22-L19 and the error budget mathematics from C22-L04, produce: (1) a one-page error budget status document, (2) a proposed toil audit report (30-minute time study), (3) a 90-day roadmap for the SRE practice.

**Success criteria:**
- Error budget status document with current budget, consumption trend, and policy action (if triggered)
- Toil audit report with percentage breakdown (by category) and ≥2 toil reduction proposals
- 90-day roadmap with ≥3 specific reliability improvements, each tied to a lesson from C22

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| SRE team takes ownership of all operational problems | The team becomes a catch-all for operational issues not in their scope; toil exceeds 50% | Define scope clearly: SRE owns reliability (SLOs, incident response, postmortems); other operational work belongs elsewhere |
| Error budget review is cancelled when budget is healthy | The ceremony loses cadence; product team loses visibility into reliability | Run the error budget review every month, even when the budget is at 100%; use healthy months to plan reliability improvements |
| SRE enforces PRRs without explaining them | Development team sees PRR as a gate, not a collaboration | Run the first PRR as a workshop, not an audit; explain what each section is testing |

## 10. Best practices

1. **The 50% rule is non-negotiable** — measure toil quarterly and enforce the ceiling; a team that cannot enforce it is under-resourced.
2. **Error budget reviews are the accountability mechanism** — make them visible to product, run them monthly, and always produce a written output.
3. **Hire for the culture, not just the skills** — SRE requires psychological safety (to admit uncertainty in an incident, to run a blameless postmortem); hire people who demonstrate intellectual honesty.
4. **Build a skills matrix from day one** — levelling criteria for SRE are not universal; build your own and use it for career development conversations.
5. **SRE is a partnership with product** — the best signal that the SRE practice is working is when the product manager asks to attend the error budget review.

## 11. Knowledge check

1. The "50% rule" in SRE means:
   a) SRE engineers should spend 50% of their time on each product they support
   b) No more than 50% of an SRE team's time should be on operational work (toil); the other 50% must be engineering work to improve reliability and reduce toil
   c) An SRE team should not take ownership of more than 50% of a product's services
   d) Error budget should be preserved to 50% at the end of every sprint

2. The embedded SRE model is most appropriate when:
   a) The organisation has 20+ product teams with mature reliability cultures
   b) A product is early-stage or has a history of repeated incidents and needs SRE embedded full-time to build the reliability practice
   c) The SRE team needs to scale to support many products without growing linearly
   d) The SRE team wants to build shared internal tools

3. The error budget review meeting is the most important SRE ceremony because:
   a) It is mandated by the Google SRE book for all SRE teams
   b) It makes budget consumption visible to product, creates accountability for reliability decisions, and triggers policy actions when thresholds are crossed — connecting SLO mathematics to real organisational decisions
   c) It replaces the sprint retrospective for the SRE team
   d) It is required before every production release

4. When a GCC SRE team is told to absorb deployment automation and CI/CD ownership "because they already manage the infrastructure," the correct response is:
   a) Accept the work; the SRE team should own all operational functions
   b) Measure the new work as toil, include it in the quarterly toil audit, and escalate if it pushes toil above 50%; clarify that SRE's scope is reliability (SLOs, incident response, postmortems), not all operational work
   c) Refuse the work and escalate immediately to the VP of Engineering
   d) Accept the work if it is less than 20% of the team's time

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design the SRE onboarding programme for Brewbase's first new SRE hire. Using the 4-week template from this lesson, fill in every day: what the hire reads, who they shadow, what they produce. Include: the week 4 "onboarding certificate" presentation topic, the two skills areas you would prioritise based on the hire's starting level (junior), and the success criteria for each week.
2. Write a one-page "SRE practice charter" for Brewbase: (a) scope (what SRE owns, what it does not own), (b) the 50% rule and how toil is measured, (c) the ceremony calendar, (d) the engagement model (embedded → consulting transition criteria). This document should be shareable with the product and development teams.
3. Research how the SRE practice has evolved at Indian product companies. How is SRE implemented at Flipkart, Swiggy, Zepto, or similar companies? What is different about SRE at a GCC (supporting a global product) versus an Indian product company (building for the domestic market)? What reliability challenges are specific to the Indian internet context (mobile-first, variable connectivity, regional infrastructure)?

## 13. Lesson summary

The SRE practice is built on three foundations: a clear scope (SLOs, incident response, postmortems — not all operational work), a sustainable team structure (minimum 4 engineers, 50% toil ceiling), and recurring ceremonies that make reliability visible to the whole organisation (error budget review, game day, PRR). Trust with product and development is built by running blameless postmortems, saying yes to releases through a clear PRR process, and showing up at incidents. The SRE practice is sustainable when it is constantly measuring toil, reducing it, and reinvesting the saved time into reliability improvements.

## 14. Further learning

- [Google SRE book](https://sre.google/sre-book/) — the foundational text; free online
- [Google SRE workbook](https://sre.google/workbook/) — practical implementation guide; free online
- [The SRE at Swiggy](https://bytes.swiggy.com/sre) — Indian product engineering SRE case studies
- [SREcon talks (USENIX)](https://www.usenix.org/conferences/srecon) — annual conference; all talks free online
- [SLO Book (Alex Hidalgo)](https://www.oreilly.com/library/view/implementing-service-level/9781492076803/) — depth on SLOs from a Google SRE practitioner
