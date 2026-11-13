# C16-L26 Well-architected reviews and architecture decisions: reference solution

Verified on 2026-11-13 on Windows Git Bash with CPython 3.13.17: `setup.sh`, `check.sh` (fails on the empty workspace), `solution.sh`, `check.sh` (25 PASS lines, exit 0), and `cleanup.sh`. A negative test (deleting one ADR) makes the checker fail as expected. Not run on Ubuntu 24.04. The checker validates structure; the quality of reasoning below was reviewed by the author only.

## The reference review (in the lab folder)

`labs/LAB26_Review_The_Single_VM_Brewbase_Design/files/reference_review/` contains:

- `risks.csv`: 15 risks, R01 to R15.

| Pillar | Risks (severity) |
|---|---|
| security | R01 SSH open and shared key (High), R02 plaintext secrets (High), R03 internal ports published (High), R10 manual patching (Medium) |
| reliability | R04 single VM single zone (High), R05 backups on the same disk, never restored (High), R06 no log rotation or disk alert (Medium) |
| operational-excellence | R08 no monitoring (High), R07 manual deploy without rollback (Medium), R09 no infrastructure as code (Medium) |
| performance-efficiency | R11 no load test, shared resources (Medium), R12 static files from the VM (Low) |
| cost-optimization | R13 no budget, tags or owner (Medium), R14 guessed size, no snapshot retention (Low) |
| sustainability | R15 always-on oversized VM, default region (Low) |

- `adr/ADR-001`: move backups off the VM and test restores (R05). `adr/ADR-002`: close SSH, per-person keys, secret store, bind internal ports (R01, R02, R03). `adr/ADR-003`: stay single-zone with a tested rebuild and explicit triggers for a second zone (R04, R09). Each has status, context, decision, consequences and three rejected alternatives.
- `backlog.csv`: 15 items ranked High (R05, R01, R02, R08, R04, R03), then Medium (R13, R07, R06, R10, R09, R11), then Low (R15, R14, R12), with effort estimates.

## Summary for the owner (model answer)

> **Top five risks:** (1) backups sit on the same disk and were never restored; (2) anyone with the shared key can log in from anywhere; (3) database and queue passwords are in a plain file and in the code history; (4) nobody is alerted when the shops cannot order; (5) one machine in one zone is the whole system.
> **Recovery targets proposed:** RTO 2 hours, RPO 24 hours (the owner's informal tolerance, now written). The current design **does not demonstrably meet them**: the backup has never been restored and there is no rebuild script.
> **First three fixes:** off-VM backups with a restore test (about 1 day plus a few cents to a few dollars a month of object storage, to be priced in a calculator), SSH and MFA changes (half a day, no cost), secret store and rotation (1 day, a small monthly fee).
> **Triggers for a two-zone design:** a second outage over an hour within a quarter, doubling of order volume, or a contract with a stated availability target.

## Marking notes

- Accept different severity ratings if justified by impact and likelihood; reject a register where more than half the risks are High with no reasoning.
- Reject ADRs without rejected alternatives or without naming the pillars in tension.
- Accept different choices for the three ADRs if they are trade-offs between pillars and are hard to reverse.
- The checker ensures structure; mark the reasoning with the rubric: evidence, specificity, owner, actionable mitigation, honest trade-off.
