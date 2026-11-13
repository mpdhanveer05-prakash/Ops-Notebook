#!/usr/bin/env bash
# C10-LAB05 reference solution: writes a blameless incident summary that the check accepts.
set -euo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c10-lab05}"
cat > "$LAB_DIR/incident_summary.md" <<'EOF'
# Blameless incident summary: checkout outage during the orders-api 2.14 release

## Summary

During the Friday evening release window, a database migration that differed from the one the change advisory board approved locked the production orders table and stopped card checkout for 185 minutes (3 hours 5 minutes, T08 to T20). Recovery was slow because the people who could see and change the database were in different teams, reached by queues, and nobody who owned the migration saw the problem for the first hour. This summary describes the system that made that outcome likely. It does not assign fault to any person.

## Impact

Customers could not pay by card from 20:36 to 23:41 on 30 October (T08, T20). Support took the first complaint at 21:05 (T10). Four teams then sent leadership accounts that pointed at each other (T21), which shows the organisation had no shared picture of the event.

## Timeline

- T02: the board approved migration v1 with the database team absent from the meeting.
- T03: the migration changed to v2 (a backfill of 4,200,000 rows in one transaction) and the approval was not revisited.
- T04: staging tests used 40,000 rows and migration v1, so they could not show the lock.
- T07, T08: the manual runbook applied v2 to production and checkout writes began to time out.
- T09: the latency alert went to an unwatched mailbox, 16 minutes after impact began.
- T12: the owning team first engaged, 54 minutes in, from a support thread.
- T13, T14, T16: three hand-offs (queue ticket, best-effort phone, emergency approval) before the lock could be ended.
- T18, T19: the session ended at 23:12 and the rollback finished at 23:32.

## Contributing causes

1. **Ownership is split across the change.** The team that wrote the migration cannot see production, the team that runs production did not know what the migration did, and the team that can diagnose the database was not told (T02, T13, T15). Nobody owned the outcome of the change end to end.
2. **The approval is attached to a ticket, not to the artifact.** The board approved v1; v2 reached production through an attachment edit (T02, T03, T07). The control checked paperwork and could not detect a changed script.
3. **Hand-offs and queues dominate recovery.** Of 185 minutes, 60 were spent waiting for ticket acceptance in the incident (INC-9021 45 minutes, INC-9022 15 minutes), plus the time the phone rang out (T13, T14, T16, T17).
4. **Feedback did not reach the people who could act.** The alert went to a mailbox (T09), developers have no dashboards, and the first signal for the owning team was a chat thread (T12).
5. **Testing did not resemble production.** Staging held 40,000 rows against 4,200,000, and tested the earlier script (T04, T07).
6. **The release is a 23-step manual runbook** last updated a year earlier, which had no step for a backfill or for a lock check (T06, T07).

## What went well

- Support noticed customers quickly and phoned the duty contact (T10, T11).
- The database engineer found the lock within about 15 minutes of engaging (T15) and the emergency approval took 15 minutes (T17).
- The team recorded timestamps and tickets, which made this review possible.

## Recommendations

- R1. Make one stream-aligned team own orders-api from code to production, including its migrations, with read access to production metrics and a rota for on-call. Owner: head of engineering. Evidence: T03, T12, T13.
- R2. Replace approval of a ticket with checks on the artifact: build the migration into the release package so the approved bytes are the deployed bytes, run it against a production-sized copy in the pipeline, and require review by a database engineer inside the pull request instead of a weekly board. Owner: ordering team lead with the database team. Evidence: T02, T03, T04.
- R3. Route alerts to the owning team's on-call and put the dashboards in front of developers; page on customer-facing latency and failed payments, and give support a direct escalation route to that rota. Owner: operations manager. Evidence: T09, T11, T12.
- R4. Give the database team a staffed on-call rota and a pre-approved emergency procedure for ending a runaway session, so recovery does not wait for a queue or for a phone approval. Owner: database team manager. Evidence: T14, T16, T17.
## Target structure

- Ordering, Inventory and Storefront are stream-aligned teams; each owns its service from code to production, including migrations, on-call and dashboards.
- A platform team provides the pipeline (migration checks against production-sized data, artifact-bound approval), environments and alert routing, in X-as-a-Service mode with the three streams.
- A database practice acts as an enabling team: it facilitates the Ordering team for a fixed period, then hands over review guidance and a pre-approved emergency procedure.
- Ordering and Storefront collaborate only while they design the pickup-time feature, ending when the contract is agreed.
- Hand-offs T13, T14 and T16 disappear: the owning rota sees production, is first responder, and holds a pre-approved emergency action.
EOF
echo "Wrote $LAB_DIR/incident_summary.md"
