# C10-L05 Team structures and collaboration: reference solution

Status: `setup.sh`, `check.sh` (fails before the summary exists), `solution.sh` and `check.sh` (passes) and `cleanup.sh` were run in Git Bash on Windows with Python 3.13.17 on 2026-11-13. Not run on Ubuntu 24.04 or in CI. The quality of the reasoning is judged by a person using the marking notes below.

## Reference summary

`labs/LAB05_The_Release_Night_That_Went_Wrong/solution.sh` writes the reference `incident_summary.md`. Its key content:

- **Why the failure was likely (before T08):** the approval covered a ticket, not the deployed artifact (T02, T03); the database team was not at the board (T02); staging held 40,000 rows and the tested script was the earlier version (T04); the change of script was announced in a channel its reader did not use (T05); the release was a 23-step manual runbook that ran whatever was attached (T06, T07).
- **Why recovery took 185 minutes (after T08):** alert routed to a mailbox nobody watched (T09, 16 minutes after impact); the owning team first engaged 54 minutes in, from a support thread (T12); developers had no production access so they raised a ticket (T13); the database queue was staffed in business hours and the on-call phone rang out (T14); the database engineer needed an emergency approval from another team (T16, T17); the session was ended at T18 and the rollback finished at T19. Waiting in incident tickets was 60 of 185 minutes (INC-9021 45, INC-9022 15).
- **Structural recommendations:** R1 end-to-end ownership of orders-api by one stream-aligned team; R2 approval attached to the artifact and a pipeline check against production-sized data; R3 alert routing and dashboards to the owning team; R4 a staffed database on-call and a pre-approved emergency procedure.

## Reference target structure (Part B)

| Team | Type | Owns | Interaction |
|---|---|---|---|
| Ordering | stream-aligned | orders-api, its migrations and on-call | consumes the platform as a service; collaborates with Storefront while designing pickup-time (end: when the contract is agreed) |
| Inventory | stream-aligned | inventory-api, worker | consumes the platform as a service |
| Storefront | stream-aligned | web, barista board | consumes the platform as a service |
| Platform | platform | pipeline templates (including migration checks), environments, alert routing, dashboards, database operations tooling | X-as-a-Service to the three streams |
| Database practice | enabling | review guidance and pre-approved emergency procedures, then moves on | facilitating the Ordering team for a fixed period |

This removes T13 (developers can see production metrics and run a vetted procedure), T14 (the owning team's rota is first responder, with the database practice as escalation) and T16 (emergency actions are pre-approved with an audit trail). Other designs can be correct if they remove these hand-offs and say how.

## Marking notes

- 4 marks: `check.sh` passes (sections, evidence, 185 minutes, owners, no names).
- 4 marks: causes are properties of the system and cite events; both "likely to fail" and "slow to recover" causes found.
- 4 marks: at least three structural recommendations, each with owner and evidence; none is exhortation.
- 4 marks: Part B uses the four team types, names interaction modes with an end condition for collaboration, and removes at least two of T13, T14, T16 with an explanation.
- 2 marks: blameless wording throughout; what went well recorded honestly.
- Pass: 14 of 18. A summary that names or blames an individual caps the grade at 10 until rewritten.
- Common wrong answer: "Ops ran the wrong script" or "Dev changed it". Both describe what happened, neither explains why the system allowed it.
