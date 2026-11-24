---
id: C22-L19
title: "Running a game day"
course: C22
module: C22-M7
lesson_number: 19
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A game day is a planned, controlled exercise in which the team rehearses responding to a system failure — with the system actually failing, real metrics changing, and the full incident response procedure active. It combines chaos engineering (the fault injection) with incident simulation (the response practice). This lesson teaches how to plan, run, and debrief a Brewbase game day, including scope, logistics, participant roles, and post-game-day learning.

## 2. Prerequisites

- C22-L18: Chaos engineering on Kubernetes
- C22-L10: Full incident simulation with roles and communications

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Plan a game day: define scope, participants, scenarios, and success criteria
2. Run a 90-minute Brewbase game day with fault injection and live incident response
3. Facilitate the post-game-day debrief
4. Produce the game day report and action items

## 4. Conceptual explanation

### What is a game day?

A game day has three elements that distinguish it from simpler exercises:
1. **Real fault injection** — the system actually fails; this is not a hypothetical or tabletop
2. **Live incident response** — the team responds using real tools (Prometheus, Alertmanager, kubectl)
3. **Debrief and learning** — the game day ends with a structured retrospective and action items

A game day differs from:
- **Tabletop exercise** (C22-L08): verbal/discussion-based, no system changes
- **Chaos experiment** (C22-L18): focused on one fault, no full incident response practice
- **DR test** (C22-L17): focused on restoration from backup, not incident response

### Game day scope

Scope decisions before the game day:
- **Environment**: staging (lower risk, less realistic) or production (highest confidence, controlled window)
- **Participants**: on-call team only? Add product manager? Add customer support lead?
- **Faults**: predetermined (team knows what faults are coming) or unknown (more realistic, higher stress)
- **Blast radius**: limited to one service, one failure mode, or multiple cascading faults?
- **Duration**: 90 minutes for a standard game day; 3+ hours for a full-day exercise

For this lesson: staging environment, unknown faults (facilitator injects from a predefined list), 90 minutes, full incident response team (IC, TL, CL, Scribe).

### Game day plan structure

```markdown
## Game Day Plan: Brewbase SRE Q4 2026

**Date:** 2026-11-28, 10:00–12:00 IST
**Environment:** kind cluster (staging)
**Participants:**
  - IC: @alice (SRE lead)
  - TL: @bob (SRE)
  - CL: @carol (product manager)
  - Scribe: @dave (SRE)
  - Facilitator: @eve (SRE lead, does NOT participate in response)

**Scenario bank (facilitator only):**
  Scenario A: FAIL_DB_POOL_SIZE=true (Sev-2)
  Scenario B: WORKER_CRASH_RATE=0.9 (Sev-2)
  Scenario C: Chaos Mesh pod-kill all orders-api pods (Sev-1)
  Scenario D: NetworkChaos: 2000ms latency to inventory-api (Sev-2)

**Success criteria:**
  - All scenarios detected within 10 minutes of injection
  - Correct severity classification for each scenario
  - IC maintains one-change-at-a-time discipline
  - CL updates status page within 10 minutes of each declaration
  - All scenarios resolved within 30 minutes each

**Debrief:** 30 minutes immediately after the last scenario

**Rules:**
  1. Participants do NOT know which scenarios will run or in what order
  2. Facilitator may inject a second fault during the first scenario's investigation
  3. Abort condition: if Prometheus shows P99 latency > 10,000ms for more than 2 minutes, the facilitator aborts
```

### Running the game day

**Facilitator responsibilities:**
1. Inject faults from the scenario bank (without announcing which one)
2. Monitor the blast radius; abort if the abort condition is met
3. Take notes on team behaviour (role drift, communication, decision timing)
4. Time each phase: detection, severity declaration, first mitigation, resolution

**Participant responsibilities:**
- Respond exactly as they would to a real incident
- Do not ask the facilitator for hints
- Use real tools: Prometheus, Alertmanager, kubectl, the status page

### The debrief format

A structured 30-minute debrief immediately after the last scenario:

```
1. Facilitator presents the scenario bank (reveals what was injected and when) [5 min]
2. Each participant describes what they observed from their role [5 min]
3. What worked? (Facilitator reads their notes) [5 min]
4. What would have been different? (No blame — system-level) [10 min]
5. Action items (each with owner and due date) [5 min]
```

### Game day report

```markdown
## Game Day Report: Brewbase SRE Q4 2026

**Date:** 2026-11-28
**Duration:** 90 minutes
**Facilitator:** @eve

### Scenarios injected and timings
| Scenario | Injected at | Detected at | MTTD | Severity declared | Resolved at | MTTR |
|---|---|---|---|---|---|---|
| FAIL_DB_POOL_SIZE | 10:05 | 10:11 | 6 min | Sev-2 at 10:12 | 10:28 | 23 min |
| WORKER_CRASH_RATE=0.9 | 10:35 | 10:41 | 6 min | Sev-2 at 10:42 | 10:55 | 20 min |

### Metrics
- Mean time to detect: 6 minutes (target: < 10 minutes) ✓
- Mean time to resolve: 21.5 minutes (target: < 30 minutes) ✓
- Role drift incidents: 2 (TL drafted status page once; IC executed change without announcement once)
- Status page updates: 3 total; first update latency: 8 minutes (target: < 10 minutes) ✓

### What went well
- Both scenarios detected well within the 10-minute target
- IC maintained hypothesis-driven sequence for Scenario A
- Severity was correctly classified (Sev-2) for both scenarios

### What could be better
- IC executed one change without announcing it in the incident channel (scribe missed it)
- TL drafted the first status page update before CL had been briefed
- No explicit "monitoring watch" period declared after Scenario A mitigation

### Action items
| Action | Owner | Due |
|---|---|---|
| IC to announce all changes in the incident channel before executing | @alice | No date (practice) |
| CL briefing in the first 2 minutes of incident declaration | @carol | No date (practice) |
| Add "monitoring watch" step to incident runbook | @bob | 2026-12-01 |
```

## 5. Architecture and working principles

```mermaid
graph TD
    PLAN["Game day plan\n(scope, participants, scenarios, success criteria)"]
    INJECT["Facilitator injects fault\n(unknown to participants)"]
    DETECT["Team detects via alert\n(SLI drops, PagerDuty fires)"]
    RESPOND["Incident response\n(IC, TL, CL, Scribe — real tools)"]
    RESOLVE["Resolution declared"]
    DEBRIEF["Structured debrief\n(30 min, blameless)"]
    REPORT["Game day report\n(metrics, what worked, action items)"]

    PLAN --> INJECT --> DETECT --> RESPOND --> RESOLVE --> DEBRIEF --> REPORT
    DEBRIEF --> INJECT

    style INJECT fill:#c62828,color:#fff
    style DEBRIEF fill:#1565c0,color:#fff
    style REPORT fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The game day that promoted the product manager:** A Brewbase-equivalent team included the product manager in their game day as the Communications Lead. The PM had never written a status page update or joined a war room before. Post-game-day: the PM volunteered to serve as CL during all future Sev-2 incidents. The game day gave them the confidence and practice to take on the role, which previously had been covered by an SRE.

**The two-fault game day:** A team planned a game day with one fault. The facilitator injected a second fault (latency on a dependency) while the team was 15 minutes into investigating the first fault. The team's IC panicked and tried to handle both simultaneously, breaking the one-change-at-a-time discipline. After the debrief: a "pivot rule" added to the runbook: "If a second fault appears during an active incident, IC explicitly decides to either ignore the second fault (if impact is minor) or escalate to Sev-1 and add a second TL."

**The annual game day metrics:** A platform team at a GCC tracked their game day metrics annually:
- Year 1 MTTD: 18 minutes → Year 3 MTTD: 6 minutes
- Year 1 MTTR: 45 minutes → Year 3 MTTR: 19 minutes
- Year 1 role drift incidents: 7 → Year 3 role drift incidents: 1

The game days were directly responsible for the improvement. No production SLO breach in Year 3.

## 7. Technical demonstration

```bash
# Game day facilitator script
# Run from a separate terminal; DO NOT show to participants

# --- Pre-game-day: verify steady state ---
echo "=== STEADY STATE ==="
kubectl get pods -n brewbase-production
# Verify: all pods Running

# Record baseline SLIs
echo "=== Check Prometheus SLIs before injection ==="
echo "Open: http://localhost:9090"
echo "Query: slo:error_budget:ratio{sloth_service='brewbase-orders-api'}"
echo "Expected: near 1.0 (full budget)"

# --- Scenario A: FAIL_DB_POOL_SIZE ---
echo "=== SCENARIO A: Injecting FAIL_DB_POOL_SIZE at $(date) ==="
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=true \
  -n brewbase-production

# Record injection time for MTTD calculation

# Wait for participants to detect and respond
# [Facilitator observes and takes notes]

# Abort condition check every minute:
# kubectl get pods -n brewbase-production | grep -v Running | grep -v Completed

# --- After Scenario A resolves ---
# Allow 10 minutes of steady state
sleep 600

# --- Scenario B: WORKER_CRASH_RATE ---
echo "=== SCENARIO B: Injecting WORKER_CRASH_RATE=0.9 at $(date) ==="
kubectl set env deployment/worker WORKER_CRASH_RATE=0.9 \
  -n brewbase-production

# [Wait for participants to respond]

# --- After all scenarios: debrief ---
echo "=== GAME DAY COMPLETE ==="
echo "Scenarios injected:"
echo "  A: FAIL_DB_POOL_SIZE at [TIME A]"
echo "  B: WORKER_CRASH_RATE at [TIME B]"
echo ""
echo "MTTD for each scenario:"
echo "  A: [DETECTION_TIME - TIME_A] minutes"
echo "  B: [DETECTION_TIME_B - TIME_B] minutes"
```

## 8. Hands-on lab

See [labs/LAB19_game_day/README.md](../labs/LAB19_game_day/README.md).

**Goal:** Run a 90-minute Brewbase game day with four participants (IC, TL, CL, Scribe) and one facilitator. The facilitator injects two unknown scenarios from the scenario bank. All participants respond using the full incident response procedure. Run the debrief and produce the game day report.

**Success criteria:**
- Both scenarios detected within 10 minutes
- Status page updated within 10 minutes of each declaration
- Debrief conducted within 30 minutes of the last scenario
- Game day report with MTTD, MTTR, role drift incidents, and ≥2 action items

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Participants know the scenarios in advance | Less realistic; team practises known faults, not unknown ones | Facilitator keeps scenario bank confidential; use an external facilitator |
| No facilitator (team members run their own game day) | No independent observer; team cannot accurately assess their own behaviour | Always have one person who does not participate in the response |
| Debrief skipped or shortened | Action items lost; learning does not happen | Debrief is non-negotiable; schedule 30 minutes immediately after the last scenario |

## 10. Best practices

1. **Use an external facilitator** — a facilitator who is not responding to the incident can observe behaviour that participants cannot see while they are under pressure.
2. **Define success criteria in advance** — MTTD, MTTR, role compliance targets — make the game day pass/fail measurable.
3. **Run the debrief immediately** — memories are clearest within 30 minutes of the exercise; delay reduces the quality of the debrief.
4. **Track game day metrics over time** — MTTD and MTTR from each game day form a learning curve; share the trend with the whole team.
5. **Rotate the IC role** — every senior engineer should practice as IC; not just the team lead.

## 11. Knowledge check

1. A game day differs from a chaos experiment in that:
   a) Game days use Chaos Mesh; chaos experiments use custom scripts
   b) Game days combine fault injection with full incident response practice (IC, TL, CL, Scribe, real tools, real metrics, debrief); chaos experiments focus on fault injection alone
   c) Game days are run in production; chaos experiments are run in staging
   d) Game days test the entire system; chaos experiments test one service

2. The facilitator in a game day should:
   a) Participate as the IC to demonstrate best practices
   b) Inject faults, observe and take notes on team behaviour, monitor the abort condition, and reveal the scenario bank in the debrief — not participate in the incident response
   c) Manage the incident channel alongside the IC
   d) Write the incident document during the game day

3. The debrief question "What could have been better?" should be answered with:
   a) Individual assessments: "Alice should have been faster to respond"
   b) System-level observations: "The runbook does not have a step for declaring a second concurrent fault; this caused role confusion"
   c) A vote on who performed best under pressure
   d) A list of tools the team needs to buy

4. Tracking MTTD and MTTR from each game day is valuable because:
   a) These metrics are required for the SLO document
   b) They form a learning curve that shows whether game days are improving the team's incident response capability over time — the primary goal of the game day programme
   c) They are used to calculate the error budget impact
   d) They are required for the Production Readiness Review

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Plan a complete game day for Brewbase with the following parameters: (a) four scenarios from the Brewbase failure switch set, (b) one scenario is a cascading fault, (c) participants know the fault will come from the Brewbase failure switch set but not which one or when, (d) a 30-minute debrief. Write the facilitator's script, the participant briefing, and the success criteria.
2. After completing the lab game day, write the game day report using the template from this lesson. Include: scenario bank (now revealed), timing table with MTTD and MTTR, what went well, what could be better, and three action items with owners and due dates.
3. Research how Google conducts DiRT (Disaster Recovery Testing) exercises vs. game days. How large are Google's DiRT exercises (in terms of participants and duration)? What is the approval process for a DiRT exercise? How would you scale the Brewbase game day model to a team of 50 engineers supporting 10 services?

## 13. Lesson summary

A game day is the highest-fidelity reliability practice available outside of a real production incident: real faults, real metrics, real tools, and full incident response procedure. The facilitator injects unknown faults and observes without responding. Participants use the full IC/TL/CL/Scribe structure. The debrief immediately after is as important as the exercise itself: it converts the experience into documented learning and system-level action items. Track MTTD and MTTR from each game day to measure whether the programme is improving the team's incident response capability.

## 14. Further learning

- [Google DiRT exercises](https://www.usenix.org/conference/lisa11/dirt-lessons-learned-googles-disaster-recovery-testing) — large-scale game days
- [The game day playbook](https://www.honeycomb.io/blog/game-days-chaos-engineering-and-disaster-recovery-testing) — practical guide
- [PagerDuty game day guide](https://response.pagerduty.com/training/game_days/) — open-source game day template
