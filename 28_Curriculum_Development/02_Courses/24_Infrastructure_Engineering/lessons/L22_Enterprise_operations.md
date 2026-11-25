---
id: C24-L22
title: "Enterprise operations"
course: C24
module: C24-M7
lesson_number: 22
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Building infrastructure is engineering; running it is operations. Enterprise operations formalises the processes that keep the estate stable, predictable, and continuously improving: change management to prevent unauthorised or untested changes, incident management to restore service quickly, problem management to fix root causes, and capacity planning to prevent surprise outages. This final lesson uses these ITIL 4 practices to run the Brewbase estate and closes with a multi-fault scenario lab that tests all skills from C24.

## 2. Prerequisites

- C24-L18: Disaster recovery engineering
- C24-L20: Patch management at scale
- All preceding C24 lessons

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply ITIL 4 change management, incident management, and problem management practices to infrastructure changes
2. Distinguish between reactive monitoring (alerting) and proactive capacity planning
3. Write a change request (CR) template that satisfies enterprise change management requirements
4. Conduct a multi-fault scenario combining storage failure, service crash, and network partition simultaneously

## 4. Conceptual explanation

### ITIL 4 overview

ITIL (Information Technology Infrastructure Library) 4 is a framework for IT service management. The relevant practices for infrastructure engineering are:

| Practice | Purpose | Key outputs |
|---|---|---|
| Change Enablement | Authorise and control changes to the estate | Change requests, CAB decisions, change schedule |
| Incident Management | Restore service as fast as possible | Incident tickets, SLAs, postmortems |
| Problem Management | Eliminate recurring incidents by fixing root causes | Problem records, known errors, permanent fixes |
| Capacity and Performance Management | Ensure the estate can meet current and future demand | Capacity reports, scaling triggers |
| Service Level Management | Agree and monitor service levels | SLAs, SLOs, error budgets |

### Change management

**Change types:**
- **Standard change:** Pre-approved, low-risk, frequently performed (patch weekly servers, restart a service). No CAB approval needed; follows a checklist.
- **Normal change:** Reviewed and approved before implementation. Categories: minor (< 1 hour, one system), significant (< 4 hours, multiple systems), major (> 4 hours, broad impact).
- **Emergency change:** Implements an urgent fix bypassing normal review. Post-implementation review required.

**Change Request template:**

```markdown
## Change Request CR-20261125-001

**Change title:** Upgrade PostgreSQL 15 → 16 on brew-orders01
**Category:** Significant
**Requested by:** Infrastructure Team
**Planned date/time:** 2026-11-29 02:00 UTC (maintenance window)
**Duration:** 2 hours

### Description
Upgrade PostgreSQL from version 15.4 to 16.4 to resolve CVE-2024-10978 (critical SQL injection vulnerability in PL/pgSQL).

### Impact
- brew-orders01 (orders-api) will be unavailable during upgrade
- brew-orders02 (HAProxy backend) will serve all traffic during upgrade (~2× normal load)

### Risk assessment
| Risk | Probability | Mitigation |
|---|---|---|
| Upgrade fails, requires rollback | Low | VM snapshot taken before upgrade; tested in Ring 2 |
| Application incompatibility with PostgreSQL 16 | Low | Tested in staging (brew-orders-stg01) for 7 days with no issues |
| brew-orders02 overloaded | Low | Load tested at 2× normal load in staging |

### Pre-change checklist
- [ ] VM snapshot taken (brew-orders01, before upgrade)
- [ ] Ring 2 staging upgrade successful (documented in CR-20261119-003)
- [ ] HAProxy health check confirms brew-orders02 is healthy
- [ ] Database backup completed (pg_dump + WAL archive current as of 01:50 UTC)
- [ ] Stakeholders notified (email sent 72 hours prior)

### Implementation steps
1. Disable brew-orders01 in HAProxy (`echo "disable server web-servers/api01" | socat stdio /var/run/haproxy/admin.sock`)
2. Wait for active connections to drain (< 5 connections)
3. Stop orders-api service
4. Take VM snapshot: `Checkpoint-VM -VMName brew-orders01 -SnapshotName pre-pg16-upgrade`
5. Run upgrade: `dnf upgrade postgresql15-server postgresql15 → postgresql16-server postgresql16`
6. `postgresql-16-setup upgrade` (pg_upgrade in-place)
7. Start PostgreSQL 16, verify service starts
8. Run smoke test: `psql -U postgres -c "SELECT COUNT(*) FROM orders;"` (expect > 0)
9. Re-enable brew-orders01 in HAProxy
10. Monitor error rate for 15 minutes

### Rollback plan
If smoke test fails or error rate spikes:
1. Stop PostgreSQL 16
2. Restore VM snapshot (`Restore-VMCheckpoint -VMName brew-orders01 -Name pre-pg16-upgrade`)
3. Start PostgreSQL 15
4. Re-enable brew-orders01 in HAProxy
5. Notify stakeholders and raise problem record

### Post-change verification
- Orders API health endpoint: `curl http://brew-orders01/health` → 200
- PostgreSQL version: `psql -U postgres -c "SELECT version();"` → PostgreSQL 16.4
- Error rate: Prometheus alert silent for 30 minutes
```

### Incident management

**SLA tiers:**
- P1 (Critical): Complete service outage. Response in 15 minutes; resolution in 2 hours.
- P2 (High): Significant degradation. Response in 30 minutes; resolution in 4 hours.
- P3 (Medium): Partial impact. Response in 2 hours; resolution next business day.
- P4 (Low): Cosmetic or no user impact. Resolution within 1 week.

**Incident lifecycle:**
1. **Detection:** Alert fires (Prometheus/Grafana) or user reports
2. **Triage:** Assign severity, alert on-call engineer
3. **Response:** Acknowledge within SLA; begin investigation
4. **Mitigation:** Restore service (restart service, enable DR, roll back change)
5. **Resolution:** Root cause identified and fixed (or deferred to problem record)
6. **Postmortem:** Written within 48 hours for P1/P2; blameless; facts only

**Postmortem template:**

```markdown
## Incident Postmortem: INC-20261124-001

**Severity:** P1
**Duration:** 47 minutes (02:14 — 03:01 UTC)
**Impact:** Complete orders API outage. ~2,400 customers unable to place orders.

### Timeline
| Time (UTC) | Event |
|---|---|
| 02:14 | Prometheus alert: `orders_api_up = 0` fires, PagerDuty notification sent |
| 02:19 | On-call engineer acknowledges |
| 02:23 | Engineer SSH to brew-orders01; PostgreSQL process not running |
| 02:28 | Checks PostgreSQL logs: `PANIC: could not write to file "pg_wal/00000001...": No space left on device` |
| 02:31 | Finds /var partition 100% full (WAL archive accumulation) |
| 02:33 | Clears old WAL files from /backups/pg/wal/; PostgreSQL restarts |
| 02:38 | Orders API health check passes; HAProxy re-enables brew-orders01 |
| 03:01 | Monitoring confirms sustained recovery; incident resolved |

### Root cause
The WAL archive directory on /var/backups grew unbounded. No retention policy was configured for `/backups/pg/wal/`. After 48 days, /var reached 100% capacity, and PostgreSQL crashed with a PANIC when it could not write a WAL segment.

### Contributing factors
- No disk space alert for /var on brew-orders01
- WAL archiving configured but no WAL cleanup job
- No capacity review scheduled

### Corrective actions
| Action | Owner | Due |
|---|---|---|
| Add disk space alert for /var > 85% on all servers | Infrastructure | 2026-11-26 |
| Configure `find /backups/pg/wal/ -mtime +7 -delete` cron job | Infrastructure | 2026-11-26 |
| Add WAL disk usage to weekly capacity review | Infrastructure | 2026-12-01 |
```

### Problem management

A problem record is raised when:
- An incident recurs (same root cause, same symptoms more than twice)
- A P1 incident has a root cause that has not been fully remediated
- A known error is documented (a workaround is in place but the root cause is not fixed)

```markdown
## Problem Record: PRB-2026-012

**Title:** PostgreSQL WAL archive disk exhaustion (recurring)
**Related incidents:** INC-20261124-001, INC-20261103-002
**Status:** Known error (workaround in place; permanent fix pending)

**Root cause:** No retention policy for WAL archive files on brew-orders01.

**Workaround:** Manually delete WAL files older than 7 days when disk usage exceeds 90%.

**Permanent fix:** Implement automated WAL retention (find cron + restic prune for WAL backups). ETA: 2026-11-30.

**Problem owner:** Infrastructure Team
**Next review:** 2026-12-01
```

### Capacity planning

Capacity planning ensures the estate can meet current and future demand without surprise outages.

**Metrics to track:**
- CPU utilisation (p95 and p99 by server)
- Memory utilisation (p95; alert at 85%)
- Disk usage trend (rate of growth; project 90-day outlook)
- Network throughput (peak vs capacity)
- Database size growth (project when storage tier must increase)

```bash
# PostgreSQL table size growth tracking
psql -U postgres -d brewbase_orders -c "
SELECT
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) AS total_size,
    pg_total_relation_size(schemaname||'.'||tablename) AS raw_bytes
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY raw_bytes DESC
LIMIT 10;"

# Disk usage trend (collect daily, graph in Grafana)
df -BG /var | awk 'NR==2{print $3}' | \
    curl -s --data-binary @- "http://pushgateway:9091/metrics/job/disk_usage/instance/brew-orders01/path/var"
```

**Capacity review cadence:** Monthly review for critical services; quarterly for all others. Outputs: scaling decisions (add more RAM to brew-orders01?), procurement requests (order a new disk shelf), and risk register entries (database will fill in 60 days at current growth rate).

## 5. Architecture and working principles

```mermaid
graph TD
    CHANGE["Change Management\n(CAB approval before\nmajor changes)"]
    INCIDENT["Incident Management\n(P1-P4 SLAs\npagerduty + postmortem)"]
    PROBLEM["Problem Management\n(root cause\npermanent fixes)"]
    CAPACITY["Capacity Planning\n(monthly review\nscaling decisions)"]
    ESTATE["Brewbase estate\n(running services)"]

    CHANGE -->|"approved changes"| ESTATE
    ESTATE -->|"alerts → incidents"| INCIDENT
    INCIDENT -->|"recurring → problems"| PROBLEM
    PROBLEM -->|"fix → change request"| CHANGE
    CAPACITY -->|"scaling needs → change"| CHANGE

    style INCIDENT fill:#c62828,color:#fff
    style CHANGE fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The change without a rollback plan:** A team deployed a new application version on a Friday afternoon without a rollback plan. The deployment broke the payment flow. By the time they wrote a rollback script, 45 minutes had passed. The P1 lasted 90 minutes. Fix: no deployment without a rollback plan. The CR template requires a documented rollback procedure with estimated time.

**The incident that was closed too early:** An engineer restarted a crashed service and closed the incident. The service crashed again 2 hours later (the same root cause: a memory leak). The second crash also caused a P1. Fix: do not close an incident until the root cause is identified and either fixed or a problem record raised; a mitigation (restart) is not a resolution.

**The capacity review that prevented a disk outage:** During the monthly capacity review, the team projected that the orders database disk would fill in 55 days at the current growth rate (order volume growing 15% per month). They ordered additional storage and expanded the LV before the disk filled. Fix: a capacity review with a 90-day projection catches issues that would otherwise become P1 incidents.

## 7. Technical demonstration

```bash
# Multi-fault scenario: storage failure + service crash + network partition (lab simulation)

# Fault 1: Fill /var to trigger PostgreSQL PANIC (simulated with dd)
# (This recreates INC-20261124-001 deliberately for training)
dd if=/dev/zero of=/var/tmp/filler bs=1M count=5000 2>/dev/null &
# PostgreSQL will crash when /var fills

# Fault 2: Simulate HAProxy crash (remove from keepalived health check)
systemctl stop haproxy   # VIP should move to brew-proxy02 within 3s

# Fault 3: Simulate network partition (block VRRP between proxy nodes)
iptables -A INPUT -p 112 -s 10.0.1.21 -j DROP   # block VRRP from brew-proxy02

# Resolution sequence (timed):
time (
    # Fix Fault 2 first (restore HAProxy, verify VIP)
    systemctl start haproxy
    sleep 5
    echo "HAProxy restored, VIP status:"
    ip addr show | grep 10.0.1.20

    # Fix Fault 3 (restore VRRP communication)
    iptables -D INPUT -p 112 -s 10.0.1.21 -j DROP
    sleep 3

    # Fix Fault 1 (clear disk space, restart PostgreSQL)
    rm -f /var/tmp/filler
    systemctl start postgresql
    sleep 5
    psql -U postgres -c "SELECT 'PostgreSQL OK';"
)
```

## 8. Hands-on lab

**Lab C24-LAB22: Multi-fault scenario**

This is the capstone lab for C24. The lab environment has three faults simultaneously:
1. The orders database disk is 95% full (WAL accumulation)
2. HAProxy on brew-proxy01 has crashed (VIP should be on brew-proxy02 — verify it is)
3. brew-orders01 is not in the AD domain (realm list is empty)

Diagnose and resolve each fault. Document your diagnosis steps, resolution commands, and total time per fault. Raise an incident ticket (using the template) for the highest-severity fault. After resolution, write a 1-page postmortem and identify two preventive actions.

**Success criteria:**
- All three faults resolved with documented evidence (command output screenshots or logs)
- Incident ticket raised for P1 fault with correct timeline
- Postmortem includes at least 2 specific preventive actions (not generic advice)
- Total resolution time documented for each fault

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Closing incidents without root cause | Same incident recurs; total downtime accumulates | Root cause must be documented before closing; if unknown, raise a problem record |
| Change without stakeholder notification | Unexpected downtime for dependent teams | CR template requires notification list and 72-hour advance notice for significant changes |
| No capacity trend tracking | Disk/memory fills without warning | Collect utilisation metrics daily; project 90-day trend; add alerting for >85% utilisation |
| Postmortem names individuals for blame | Engineers hide incidents; culture of blame reduces incident reporting | Postmortems are blameless; focus on systemic issues, not individual errors |

## 10. Best practices

1. **Every P1 incident gets a postmortem, every postmortem gets corrective actions** — a postmortem without actions is a document that changes nothing.
2. **Never close an incident with "I restarted it and it's working"** — a mitigation is not a resolution; document the workaround and raise a problem record for the root cause.
3. **Change management is a safety net, not a bureaucratic hurdle** — the CAB process exists because uncoordinated changes are the leading cause of P1 incidents; a CR template that takes 15 minutes to fill in prevents 2-hour outages.
4. **Capacity planning is cheaper than incidents** — a monthly 1-hour capacity review prevents the majority of disk-full, OOM, and network-saturation P1 incidents.
5. **Review your problem record backlog monthly** — problem records that are never resolved accumulate into a risk backlog; track age and severity; force resolution or accept the risk in writing.

## 11. Knowledge check

1. The difference between an incident and a problem in ITIL 4 is:
   a) An incident is more severe than a problem
   b) An incident is an unplanned interruption to a service (the event, the symptom, the outage); a problem is the underlying root cause of one or more incidents; an incident is managed to restore service quickly (mitigation); a problem is managed to fix the root cause permanently (elimination); the same problem can generate multiple incidents until it is resolved; raising a problem record from a P1 incident is the bridge between incident management (fast restore) and problem management (permanent fix)
   c) Problems affect multiple systems; incidents affect only one
   d) Incidents are reported by users; problems are found by engineers

2. A "standard change" in ITIL change management can be performed without CAB approval because:
   a) Standard changes are always low-impact and reversible
   b) Standard changes are pre-approved recurring changes with a defined procedure, known risk profile, and documented test record; they have been reviewed and approved once at a policy level (e.g., "weekly OS patching on Ring 1 servers is a standard change"); engineers follow the procedure without seeking case-by-case approval; this reduces change management overhead for routine work while maintaining governance for novel or high-risk changes
   c) Standard changes are made outside business hours
   d) Standard changes do not require a rollback plan

3. Capacity planning's 90-day disk projection is based on:
   a) The maximum disk size available for purchase
   b) The rate of disk growth measured over a historical period (typically 30-90 days); by extrapolating the current growth rate forward 90 days, the team can identify when a disk will reach a threshold (e.g., 90% full) with enough lead time to procure storage, expand an LV, or archive old data before it becomes an incident; a linear projection is a minimum; a growth-rate-adjusted projection (accounting for seasonal increases like pre-holiday order spikes) is more accurate for business-critical systems
   c) The expected lifetime of the physical disks
   d) The number of servers in the estate

4. A blameless postmortem focuses on:
   a) Identifying which engineer made the error and what training they need
   b) The systemic factors that made the incident possible (missing monitoring, insufficient testing, unclear runbooks, inadequate capacity review) rather than individual errors; blameless postmortems encourage honest reporting of all contributing factors, including actions taken during the incident, because engineers know they will not be blamed; cultures of blame cause under-reporting, hidden incidents, and slow learning; blameless analysis produces better preventive actions because it addresses the system, not the person
   c) Measuring the financial cost of the incident
   d) Documenting the incident for the regulator

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a full change request for the following scenario: you plan to migrate `brew-orders01` from a single VM on `brew-hvhost01` to a Hyper-V HA pair with Pacemaker (lessons L16-L17 combined). Include: description, impact, risk table, pre-change checklist, implementation steps (numbered, with rollback for each step), rollback plan, and post-change verification. Peer-review the CR with another team member: identify any missing steps or risks.
2. Design a capacity planning dashboard in Grafana (design only, no live data required): specify which metrics to show (CPU, memory, disk, network), which servers to include, what alert thresholds to configure, and what 90-day projections to surface. Write a Prometheus alerting rule YAML block for three capacity alerts: disk usage > 85% for 1 hour, memory usage > 90% for 30 minutes, and PostgreSQL table size growing > 20% per week.
3. Run the multi-fault lab (Lab C24-LAB22) and write a complete postmortem for the P1 fault you identified. The postmortem must include: timeline (at least 5 events with timestamps), root cause analysis (5 Whys technique), contributing factors, corrective actions (at least 3, with owner and due date), and a summary of what went well.

## 13. Lesson summary

Enterprise operations formalises the processes that keep infrastructure stable and improving. ITIL 4 change management requires a CR with rollback plan and CAB approval before major changes; standard changes (pre-approved procedures) bypass CAB for routine work. Incident management restores service within SLA tiers (P1: 2-hour resolution); postmortems after P1/P2 incidents are blameless and produce corrective actions. Problem management addresses recurring incidents by fixing root causes — a problem record bridges fast mitigation to permanent fix. Capacity planning prevents disk, memory, and CPU incidents through 90-day projections and monthly reviews. The multi-fault lab applies all C24 skills simultaneously: storage troubleshooting, HA failover, AD domain operations, and incident documentation.

## 14. Further learning

- [ITIL 4 Foundation (official guide)](https://www.axelos.com/best-practice-solutions/itil)
- [Google SRE Book — Chapter 14: Managing Incidents](https://sre.google/sre-book/managing-incidents/)
- [Google SRE Book — Chapter 15: Postmortem Culture](https://sre.google/sre-book/postmortem-culture/)
- [Atlassian Incident Management Guide](https://www.atlassian.com/incident-management)
