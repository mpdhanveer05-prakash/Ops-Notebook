---
id: C22-L12
title: "Production readiness reviews"
course: C22
module: C22-M5
lesson_number: 12
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

A Production Readiness Review (PRR) is SRE's gate for new services entering production: a structured assessment that checks whether a service is reliable, observable, and operable enough to be supported on-call. Without a PRR, teams discover reliability problems in production — during incidents, with users affected. With a PRR, teams discover them during the review — when fixes are cheap and no one is paged. This lesson teaches how to design and run a PRR for Brewbase's new loyalty-points service.

## 2. Prerequisites

- C22-L11: Blameless postmortems and learning from incidents

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the purpose of a PRR and when it is required
2. Apply the standard PRR checklist to a new Brewbase service
3. Classify PRR findings as blockers vs. recommendations
4. Run a 30-minute PRR meeting for the loyalty-points service

## 4. Conceptual explanation

### What is a PRR?

A Production Readiness Review is a structured assessment conducted before a new service enters production (or before a major change to an existing service). It answers: "Is this service ready to be reliably operated on-call?"

A PRR is not:
- A code review (the code should already be reviewed)
- A security review (that happens in the DevSecOps pipeline)
- A performance benchmark (that happens in load testing)

A PRR is:
- An SRE review of the service's operational properties: observability, alerting, runbooks, capacity, failure modes, and dependency safety

### When a PRR is required

| Trigger | PRR type |
|---|---|
| New service entering production | Full PRR |
| Major architectural change (new dependency, new data store) | Partial PRR (affected sections) |
| SLO change | Abbreviated PRR (SLO section only) |
| Routine feature release | No PRR required |

### PRR checklist

```markdown
## Production Readiness Review: [Service Name]

**Reviewed by:** [SRE names]
**Date:** YYYY-MM-DD
**Version:** [Service version]
**Status:** Approved / Conditionally Approved / Blocked

---

### Section 1: Observability [MUST PASS]
- [ ] Service emits RED metrics: request rate, error rate, duration (histogram)
- [ ] All critical user journeys have SLI implementations
- [ ] SLO document exists and is approved by product and SRE
- [ ] Logs are structured (JSON), include correlation IDs, and ship to central aggregation
- [ ] Distributed traces are instrumented for the critical path

### Section 2: Alerting [MUST PASS]
- [ ] Burn-rate alerts configured for each SLO (using Sloth or equivalent)
- [ ] No alerts without runbooks
- [ ] No "informational" alerts routed to PagerDuty
- [ ] Alert tested in staging with fault injection

### Section 3: Runbooks [MUST PASS]
- [ ] Runbook exists for each alert
- [ ] Runbook includes: symptom, hypothesis list, evidence-gathering commands, mitigations
- [ ] Runbook has been walkthrough-tested (someone not on the team can follow it)

### Section 4: Capacity [SHOULD PASS]
- [ ] Load test run at 2× expected peak traffic
- [ ] Resource limits and requests set for all containers
- [ ] HPA (Horizontal Pod Autoscaler) configured with metrics-based scaling
- [ ] Database connection pool sized for peak load with 20% headroom

### Section 5: Failure modes and dependencies [MUST PASS]
- [ ] All external dependencies listed with their SLO
- [ ] Composite availability calculated; service SLO is below the dependency floor
- [ ] Graceful degradation implemented for each dependency (circuit breaker, fallback, timeout)
- [ ] Service behaves correctly when a dependency is slow (not just when it is down)

### Section 6: Change management [SHOULD PASS]
- [ ] Rollback procedure documented and tested
- [ ] Feature flags in place for high-risk changes
- [ ] Deployment canary or blue-green strategy in place for the launch

### Section 7: On-call [MUST PASS]
- [ ] On-call rotation configured and tested
- [ ] Escalation policy verified (test alert fired and acknowledged)
- [ ] Service owner identified for postmortem ownership
```

### Blockers vs. recommendations

| Rating | Meaning | Required to launch? |
|---|---|---|
| **Blocker** | Absent observability, alerting, or runbook; known failure mode with no mitigation | Yes — must be fixed before launch |
| **Recommendation** | Should be in place but won't cause an immediate incident (e.g., HPA not yet tuned) | No — must be completed within 30 days of launch |
| **Note** | Good to have; not a reliability risk | No timeline required |

### The PRR meeting

Format (30 minutes):
1. Service owner presents the service (5 min): what it does, dependencies, expected load
2. SRE reviewer walks through the checklist (15 min): yes/no for each item, evidence required for "yes"
3. Items classified (5 min): blockers vs. recommendations
4. Resolution documented (5 min): launch date conditional on blockers being closed

## 5. Architecture and working principles

```mermaid
graph LR
    DEV["Development complete\n(code reviewed, tested)"]
    PRR["PRR initiated\n(SRE + service owner)"]
    CHECK["Checklist review\n(7 sections)"]
    BLOCK["Blockers identified\nFixes required"]
    COND["Conditionally approved\nRecommendations tracked"]
    PROD["Production launch\nSRE on-call support"]
    POSTLAUNCH["Post-launch review\n30 days"]

    DEV --> PRR --> CHECK
    CHECK --> BLOCK --> PRR
    CHECK --> COND --> PROD --> POSTLAUNCH

    style BLOCK fill:#c62828,color:#fff
    style PROD fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The PRR that prevented the launch-day incident:** Brewbase's loyalty-points service was scheduled to launch on a Friday. The PRR ran the previous Tuesday. Finding: no timeout was configured on the loyalty-api's call to the external points redemption provider. If the provider was slow, the loyalty-api would hold connections open indefinitely, exhausting the pool. Blocker raised. Timeout added Thursday. Launch on Friday was clean. Without the PRR: the incident would have occurred at peak Friday traffic.

**The PRR that uncovered the missing SLO:** A team at a Bengaluru GCC launched a notification service without an SLO. SRE reviewed the service 3 months post-launch after an incident caused users to miss critical alerts. The PRR (retroactive) found: no SLI, no SLO, no burn-rate alert, no runbook for the alert that did fire. The incident postmortem action item: implement PRR before next major service launch.

**The 10-minute PRR that wasn't:** A startup team wrote their PRR checklist in 10 minutes by marking every item "Yes" without evidence. The SRE reviewer challenged three items: "structured logs?" — the logs were unformatted text. "Alert runbook?" — no runbook existed. "Rollback tested?" — rollback had never been run. The launch was delayed 48 hours while the three blockers were fixed. No incident occurred at launch. The team lead acknowledged: "10 minutes of review saved us 10 hours of incident."

## 7. Technical demonstration

```bash
# PRR checks that can be automated

# 1. Check RED metrics are emitted
kubectl exec -n brewbase-production deployment/loyalty-api -- \
  wget -qO- http://localhost:8080/metrics | grep -E "http_requests_total|http_request_duration"
# Expected: both metrics present

# 2. Check resource limits are set
kubectl get deployment loyalty-api -n brewbase-production -o json | \
  jq '.spec.template.spec.containers[] | {name:.name, limits:.resources.limits, requests:.resources.requests}'
# Expected: both limits and requests defined for CPU and memory

# 3. Check HPA exists
kubectl get hpa -n brewbase-production
# Expected: loyalty-api HPA listed

# 4. Verify burn-rate alert exists in Prometheus
kubectl get prometheusrule -n monitoring -l sloth_service=brewbase-loyalty-api
# Expected: rule exists

# 5. Test rollback procedure (PRR requirement: test before launch)
kubectl rollout undo deployment/loyalty-api --dry-run=client -n brewbase-production
# Expected: "deployment.apps/loyalty-api rolled back (dry run)"

# 6. Check timeout configuration in deployment config
kubectl get deployment loyalty-api -n brewbase-production -o json | \
  jq '.spec.template.spec.containers[].env[] | select(.name | contains("TIMEOUT"))'
# Expected: timeout env vars set for all external dependencies

# 7. Check circuit breaker configuration (application-specific)
kubectl exec -n brewbase-production deployment/loyalty-api -- \
  wget -qO- http://localhost:8080/health/dependencies
# Expected: all dependencies listed with status and timeout
```

## 8. Hands-on lab

See [labs/LAB12_prr/README.md](../labs/LAB12_prr/README.md).

**Goal:** Run a PRR for Brewbase's loyalty-points service using the standard checklist. The loyalty-api is deployed in the kind cluster with intentional gaps (missing runbook, untuned HPA, no dependency timeout). Identify all blockers and recommendations, classify them, and produce a PRR document with a launch condition.

**Success criteria:**
- PRR document completed with all 7 sections reviewed
- ≥2 blockers identified with evidence
- ≥2 recommendations with 30-day timeline
- Launch condition written (what must be true for the PRR to approve launch)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Marking items "Yes" without evidence | Blockers missed; PRR fails its purpose | Require evidence for every "Yes": a URL, a command output, or a screenshot |
| No distinction between blockers and recommendations | All findings treated equally; teams deprioritise non-blockers | Classify explicitly; blockers are launch conditions; recommendations are post-launch tracked items |
| PRR only by SRE, without service owner | Service owner does not understand the requirements; blockers not prioritised | PRR meeting requires the service owner to attend and present |

## 10. Best practices

1. **Run the PRR with the service owner present** — the SRE reviewer's job is to find gaps; the service owner's job is to understand and prioritise them.
2. **Require evidence for every checkmark** — a PRR where all items are "Yes" without evidence is a checkbox exercise, not a review.
3. **Time-box recommendations** — recommendations without deadlines are aspirations; set a 30-day post-launch deadline.
4. **Automate what you can** — resource limits, HPA, and alert existence can be checked automatically; focus manual review on runbooks, failure modes, and capacity.
5. **Post-launch review at 30 days** — PRR recommendations must be closed; the 30-day review confirms completion.

## 11. Knowledge check

1. A PRR is required primarily for:
   a) Every pull request merged to the main branch
   b) New services entering production or major architectural changes — not for routine feature releases
   c) Any change that takes more than 2 sprints to develop
   d) Services that have had a Sev-2 or higher incident

2. A PRR "blocker" differs from a "recommendation" in that:
   a) Blockers are more expensive to fix
   b) Blockers must be resolved before the service launches; recommendations must be completed within 30 days of launch
   c) Blockers are found by the SRE reviewer; recommendations by the service owner
   d) Blockers apply to the production environment; recommendations apply to staging

3. If the composite availability of a service's dependencies is 99.3%, the service's SLO should be:
   a) Higher than 99.3% — to push the dependency owners to improve
   b) Exactly 99.3% — to match the dependency floor
   c) Lower than 99.3% — the service cannot reliably achieve a target above its dependency floor
   d) Independently set — the dependency floor is not relevant to SLO target setting

4. The purpose of testing the rollback procedure before a PRR approves launch is:
   a) Kubernetes rollback commands are complex and engineers should practice them
   b) If the launch causes an incident, the rollback must work immediately — discovering a broken rollback during a launch-day incident doubles the time to recovery
   c) Rollbacks are required by the SRE policy but are rarely used
   d) Rollback testing is part of the CI/CD pipeline, not the PRR

**Answers:** 1-b, 2-b, 3-c, 4-b

## 12. Practical assignment

1. Using the PRR checklist from this lesson, review the Brewbase orders-api as if it were a new service entering production today. For each section, assess the current state and identify any items that would be blockers or recommendations.
2. The loyalty-points service is planning to launch with a dependency on an external SMS provider (for order confirmation notifications). The SMS provider has an SLA of 99.5%. Design the graceful degradation strategy: (a) what should the loyalty-api do if the SMS provider is slow (>500ms)? (b) what should it do if the SMS provider is down? (c) how should this be reflected in the SLO document?
3. Research how Netflix used the "Chaos Monkey" approach to production readiness. How does randomly terminating production instances at launch enforce production readiness? What PRR items would Chaos Monkey validate, and which would it NOT validate?

## 13. Lesson summary

A Production Readiness Review prevents launch-day incidents by checking observability, alerting, runbooks, capacity, failure modes, and change management before a service enters production. The PRR checklist distinguishes blockers (must be fixed before launch) from recommendations (must be fixed within 30 days). Automate the mechanical checks (resource limits, HPA, alert existence); focus manual review on failure modes, dependency timeouts, and runbook quality. Require the service owner to attend the PRR meeting. Post-launch, follow up on recommendations at 30 days. A PRR is an investment of hours that prevents an incident costing days.

## 14. Further learning

- [Google SRE book Ch. 32: Reliable Product Launches](https://sre.google/sre-book/reliable-product-launches/) — the production readiness model
- [Google SRE workbook: Production Readiness](https://sre.google/workbook/launching-simple-changes/) — practical checklist guidance
- [The PRR as a service contract](https://www.infoq.com/articles/production-readiness-review/) — industry perspective on PRR models
