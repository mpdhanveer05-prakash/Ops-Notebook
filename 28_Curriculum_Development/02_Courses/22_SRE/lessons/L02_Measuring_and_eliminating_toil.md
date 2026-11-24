---
id: C22-L02
title: "Measuring and eliminating toil"
course: C22
module: C22-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 130
---

## 1. Lesson introduction

Toil is the work that keeps a system running but doesn't make it better. Every hour spent running a manual database backup, re-queuing a stuck order, or responding to a noisy alert that doesn't require action is an hour not spent building automation that eliminates the next hundred instances of the same task. This lesson teaches how to identify toil, measure how much of the team's capacity it consumes, and implement a guarded automation for Brewbase's most common toil task.

## 2. Prerequisites

- C22-L01: What SRE is and how it implements DevOps
- C05-L21: Python scripting for automation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Classify operational work as toil or engineering using the standard criteria
2. Measure toil from ticket and time data and calculate its share of team capacity
3. Prioritise automation candidates by frequency, duration, risk, and ROI
4. Implement a guarded automation for a repetitive Brewbase task with dry-run mode

## 4. Conceptual explanation

### What is toil?

Toil has six defining characteristics (from the Google SRE book):

1. **Manual** — a human performs it; it cannot happen without human action
2. **Repetitive** — the same task occurs again and again
3. **Automatable** — a machine could do it without ongoing human judgment
4. **Tactical** — it reacts to an event (a ticket, an alert, a schedule) rather than advancing a goal
5. **No enduring value** — completing it leaves the system in the same state it was before
6. **Scales with load** — the more orders Brewbase processes, the more stuck-order re-queues the team runs

Work that is manual but requires judgment, creativity, or design is not toil — it is engineering work, even if it is hard. Responding to a novel incident for the first time is not toil. Writing the runbook after is engineering. Running the runbook the tenth time is toil.

### Overhead vs toil vs engineering

| Category | Definition | Examples | Action |
|---|---|---|---|
| **Engineering work** | Advances the product or platform | Adding SLO alerts; automating a toil task; DR testing | Invest; protect from toil |
| **Overhead** | Required but not toil or engineering | Team meetings; planning; on-call reviews | Minimise; timeboxed |
| **Toil** | Manual, repetitive, automatable | Re-queuing orders; manual deployments; deleting stale resources | Automate; push back to teams |

### Measuring toil

Sources of toil data:
- **Ticket tags**: if the team tags tickets as `toil`, volume per category is directly measurable
- **Time sampling**: a week-long diary where engineers categorise their time in 30-minute blocks
- **On-call logs**: count pages per alert per shift; classify alert action (automated, manual, no action)
- **Deployment records**: count manual steps in a deployment runbook

**Toil percentage formula:**
```
toil% = (toil hours per week) / (total working hours per week) × 100
```

### Prioritising automation candidates

For each toil task, estimate:
- **Frequency**: how often it occurs per month
- **Duration**: how long it takes each time (minutes)
- **Risk**: what happens if the automation fails?
- **Difficulty**: engineering hours to automate

**Automation ROI:**
```
monthly toil hours saved = frequency × duration / 60
break-even time (months) = automation hours / monthly hours saved
```

A task that takes 15 minutes and occurs 40 times/month costs 10 hours/month. A 4-hour automation effort breaks even in 2.4 weeks.

### The automation ladder

```
Level 0: Undocumented — someone knows how to do it
Level 1: Documented procedure — a runbook exists
Level 2: Script — a human runs a script that does the steps
Level 3: Self-service — a team member triggers it without SRE involvement
Level 4: Autonomous — a system triggers it in response to an event
```

Most toil starts at Level 0. Moving to Level 1 is the fastest win. Level 4 requires safeguards.

### Safety in automation

Automation that runs without human oversight can cause incidents. Safeguards:

1. **Dry-run mode** — `--dry-run` flag; logs what it would do without doing it
2. **Rate limits** — the automation can run at most N times per hour/day
3. **Idempotency** — running the automation twice has the same effect as running it once
4. **Kill switches** — a flag or environment variable disables the automation immediately
5. **Audit log** — every action is logged with timestamp, actor, and result

**The bot that made things worse:** A common incident pattern is an automation that is correct in normal conditions but amplifies a failure. The re-queue bot (Level 4) detects stuck orders and re-queues them. If the database is overloaded, re-queuing makes it worse. The bot needs a circuit breaker: stop re-queuing if the queue depth exceeds a threshold.

## 5. Architecture and working principles

```mermaid
graph TD
    TICKET[Operations ticket\nstuck order alert]
    CLASSIFY[Classify: toil or engineering?]
    MEASURE[Measure: frequency × duration]
    PRIORITISE[Prioritise: ROI rank]
    AUTOMATE[Automate with safeguards]
    MONITOR[Monitor: time saved, incidents caused]
    
    TICKET --> CLASSIFY --> MEASURE --> PRIORITISE --> AUTOMATE --> MONITOR --> CLASSIFY

    style AUTOMATE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The 847 deployments:** A platform team at an Indian e-commerce company measured their toil and found that 23% of their time was spent on manual deployment steps: running a script, checking a Slack channel, confirming a database migration, clicking approve in Jenkins. The automation effort took 2 sprints. Six months later, the team's toil percentage was 11%. The freed capacity went into autoscaling and DR testing — both of which prevented incidents.

**The alert that always fired at 3 AM:** A team had a nightly batch job that sometimes stalled. The alert fired at 3 AM. The on-call engineer's response was always the same: SSH to the batch server, kill the job, restart it. This happened 3-4 times per month. Total on-call disruption: ~2 hours per month of interrupted sleep. Automation: a script that detected the stall condition and restarted the job automatically, with a Slack notification and an audit entry. Time to implement: 90 minutes. Post-implementation: the alert fired zero times in the next 6 months.

**The automation that deleted production:** A team automated the cleanup of old Kubernetes namespaces. The script selected namespaces older than 30 days with the label `environment=staging`. A developer had labelled a production namespace `environment=staging` by accident. The automation ran on a Monday morning and deleted the production namespace. Post-incident: dry-run mode added; exclusion list for all production namespaces; human approval step for any namespace matching `app=brewbase`.

## 7. Technical demonstration

```python
# toil_audit.py — analyse a ticket CSV and identify toil

import pandas as pd
import sys

def classify_toil(row):
    """Classify a ticket as toil based on tags and resolution."""
    toil_keywords = ['restart', 'requeue', 'manual', 'clear', 'delete stale', 'rotate']
    description = str(row.get('description', '')).lower()
    tags = str(row.get('tags', '')).lower()
    
    for keyword in toil_keywords:
        if keyword in description or keyword in tags:
            return 'toil'
    return 'engineering'

def compute_toil_report(csv_path):
    df = pd.read_csv(csv_path)
    df['category'] = df.apply(classify_toil, axis=1)
    
    # Time spent per category
    df['duration_hours'] = df['duration_minutes'] / 60
    summary = df.groupby('category')['duration_hours'].agg(['sum', 'count'])
    summary.columns = ['total_hours', 'ticket_count']
    
    total_hours = df['duration_hours'].sum()
    summary['percentage'] = (summary['total_hours'] / total_hours * 100).round(1)
    
    print(f"\n=== Toil Audit Report ===")
    print(f"Total tickets: {len(df)}")
    print(f"Total hours: {total_hours:.1f}")
    print(summary.to_string())
    
    # ROI ranking of toil tasks
    toil_df = df[df['category'] == 'toil']
    roi = toil_df.groupby('description').agg(
        frequency=('ticket_id', 'count'),
        avg_duration_min=('duration_minutes', 'mean')
    ).reset_index()
    roi['monthly_hours'] = roi['frequency'] * roi['avg_duration_min'] / 60
    roi = roi.sort_values('monthly_hours', ascending=False)
    
    print(f"\n=== Top toil tasks by monthly hours ===")
    print(roi.head(5).to_string(index=False))

if __name__ == '__main__':
    compute_toil_report(sys.argv[1] if len(sys.argv) > 1 else 'tickets.csv')
```

```python
# requeue_bot.py — guarded automation for stuck Brewbase orders

import argparse
import logging
import time
import requests
import os
from datetime import datetime

logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s %(levelname)s %(message)s',
    handlers=[
        logging.FileHandler('requeue_audit.log'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

RATE_LIMIT = int(os.environ.get('REQUEUE_RATE_LIMIT', 10))  # max per hour
REQUEUE_COUNT = 0
LAST_HOUR_START = time.time()

def get_stuck_orders(api_url):
    """Get orders stuck in PENDING for more than 10 minutes."""
    response = requests.get(f"{api_url}/api/orders?status=PENDING&stuck=true")
    response.raise_for_status()
    return response.json()

def requeue_order(api_url, order_id, dry_run=False):
    """Requeue a single order. Returns True on success."""
    if dry_run:
        logger.info(f"[DRY-RUN] Would requeue order {order_id}")
        return True
    
    response = requests.post(f"{api_url}/api/orders/{order_id}/requeue")
    if response.status_code == 200:
        logger.info(f"[ACTION] Requeued order {order_id}")
        return True
    else:
        logger.error(f"[ERROR] Failed to requeue {order_id}: {response.text}")
        return False

def check_rate_limit():
    """Return True if we are under the rate limit."""
    global REQUEUE_COUNT, LAST_HOUR_START
    
    now = time.time()
    if now - LAST_HOUR_START > 3600:  # reset every hour
        REQUEUE_COUNT = 0
        LAST_HOUR_START = now
    
    if REQUEUE_COUNT >= RATE_LIMIT:
        logger.warning(f"Rate limit reached ({RATE_LIMIT}/hour). Skipping.")
        return False
    return True

def main():
    parser = argparse.ArgumentParser(description='Requeue stuck Brewbase orders')
    parser.add_argument('--api-url', default='http://localhost:3000')
    parser.add_argument('--dry-run', action='store_true',
                        help='Log what would be done without doing it')
    parser.add_argument('--max-requeue', type=int, default=5,
                        help='Maximum orders to requeue per run')
    args = parser.parse_args()
    
    if args.dry_run:
        logger.info("[DRY-RUN MODE] No orders will be modified")
    
    # Circuit breaker: check queue depth first
    queue_response = requests.get(f"{args.api_url}/api/queue/depth")
    queue_depth = queue_response.json().get('depth', 0)
    if queue_depth > 1000:
        logger.warning(f"Queue depth {queue_depth} > 1000. Circuit breaker active. Skipping.")
        return
    
    stuck_orders = get_stuck_orders(args.api_url)
    logger.info(f"Found {len(stuck_orders)} stuck orders")
    
    requeued = 0
    for order in stuck_orders[:args.max_requeue]:
        if not check_rate_limit():
            break
        
        if requeue_order(args.api_url, order['id'], dry_run=args.dry_run):
            REQUEUE_COUNT += 1
            requeued += 1
    
    logger.info(f"Requeued {requeued} orders (dry_run={args.dry_run})")

if __name__ == '__main__':
    main()
```

## 8. Hands-on lab

See [labs/LAB02_toil_audit/README.md](../labs/LAB02_toil_audit/README.md).

**Goal:** Analyse a provided CSV of one month of Brewbase operations tickets with Python, compute the toil percentage and rank candidates, then write a guarded re-queue script with dry-run mode.

**Success criteria:**
- Toil report: total hours, percentage, top-5 tasks ranked by monthly hours
- Requeue script passes provided unit tests with dry-run, rate-limit, and circuit-breaker behaviour
- Break-even analysis for the top-3 automation candidates

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Automating at Level 4 before Level 2 | Automation causes incident; root cause unknown | Build dry-run and logging first; run manually several times before autonomous execution |
| No circuit breaker | Bot makes a failing system worse | Add a health check or queue depth check before each automation run |
| Rate limit not persisted | Bot resets its counter on restart; runs unconstrained | Store the rate limit counter in a file or database |

## 10. Best practices

1. **Measure before automating** — the most visible toil is not always the highest-volume; measure to find the highest-ROI targets.
2. **Build dry-run mode first** — a script without dry-run will eventually run in the wrong context.
3. **Implement idempotency** — running the automation twice must produce the same result as running it once.
4. **Log every action** — the audit log is the forensic record when the automation does something unexpected.
5. **Add a circuit breaker** — the automation should detect when the system is in a failure state and stop, rather than amplifying the failure.

## 11. Knowledge check

1. Which of the following is NOT toil?
   a) Manually restarting the Brewbase worker every Monday morning to clear a known memory leak
   b) Running a rollback script when a deployment causes errors
   c) Designing and implementing an automated rollback that detects errors and rolls back without human action
   d) Responding to a PagerDuty alert by SSHing into a pod and running a cleanup command

2. The automation ROI calculation shows a task costs 10 hours/month and will take 20 hours to automate. The break-even time is:
   a) 2 months
   b) 10 months
   c) 20 hours
   d) Cannot be determined without knowing the incident risk

3. A guarded automation's "circuit breaker" is:
   a) An electrical protection device for the automation server
   b) A condition check that stops the automation from running when the system is already in a failure state (e.g., queue depth too high), preventing amplification of the problem
   c) The rate limit that prevents the automation from running more than N times per hour
   d) The kill switch that a human can flip to disable the automation

4. The "automation ladder" progression from Level 0 to Level 4 is valuable because:
   a) It is the most cost-effective path: each level builds on the previous
   b) It allows incremental investment and validation at each step; teams can capture value early (documentation, scripts) while building toward autonomous operation safely
   c) It is required by the Google SRE book
   d) Higher levels require less engineering time than lower levels

**Answers:** 1-c, 2-a, 3-b, 4-b

## 12. Practical assignment

1. Conduct a toil audit on your team's last month of tickets (or use the provided CSV). Compute the toil percentage. Identify the top-3 automation candidates by ROI. For each, estimate the break-even time and describe the safeguards you would build.
2. The requeue_bot.py has a rate limit of 10/hour stored in memory. If the process crashes and restarts during an alert storm, the rate limit resets to zero and the bot could run 10 more times. Redesign the rate-limit mechanism to persist across restarts using a file. Add a test that verifies the rate limit is enforced across a simulated restart.
3. Research the concept of "automation as a cause of incidents." Find one real-world example (from postmortems, conference talks, or public incident reports) where an automation amplified or caused an incident. Describe what safeguard was missing and what should have been added.

## 13. Lesson summary

Toil is manual, repetitive, automatable work that scales with load and has no enduring value. Measure it from ticket tags, time diaries, and on-call logs. Prioritise automation candidates by monthly hours wasted (frequency × duration). Use the automation ladder: document, script, self-service, autonomous — each step adds value while keeping risk manageable. Every automation needs dry-run mode, rate limits, idempotency, and a circuit breaker. Automation without safeguards is an incident waiting to happen. The 50% toil limit is SRE's forcing function: above it, teams must push work back to development or build automation to eliminate it.

## 14. Further learning

- [Google SRE book Ch. 5: Eliminating Toil](https://sre.google/sre-book/eliminating-toil/) — the definitive reference
- [The automation ladder](https://medium.com/google-cloud/automation-ladder-sre-approach-to-operations-91e6f96c78d9) — progression model
- [Guarded automation patterns](https://sre.google/workbook/eliminating-toil/) — SRE workbook section
