# ADR-001: Move database backups off the VM and test restores

## Status

Accepted (2026-11-13), owner: platform-engineer. Addresses R05.

## Context

The nightly `pg_dump` lands on the same disk as the database. If the disk or the VM is lost, data and backups are lost together. Nobody has tried a restore. The owner accepts losing about a day of data (an informal recovery point objective of 24 hours) and about two hours of downtime, so a nightly off-VM copy fits the target. This decision trades **reliability** against **cost** and a little **operational excellence** effort.

## Decision

Keep the nightly `pg_dump`, but copy each file to an object storage bucket in the same region but with versioning on, and a lifecycle rule that keeps 30 daily copies. A monthly calendar task restores the newest dump into a scratch container and runs a row-count check.

## Consequences

- Positive: losing the VM or disk no longer loses the backups; the restore procedure is proven monthly. Recovery point stays at 24 hours.
- Negative: a small monthly storage cost and a transfer step that needs credentials (kept in the secret store, see ADR-002). One more job that can fail, so it needs an alert (R08).
- Does not protect against loss of the whole region; accepted for now.

## Rejected alternatives

- Disk snapshots only: simple, but crash-consistent snapshots of a running database are a weaker guarantee and stay in the same account and zone family; kept as an extra, not the main backup.
- A second disk on the same VM: protects against one disk failing but not against VM loss, deletion or ransomware; does not remove the main risk.
- Managed database with automated backups: a good long-term answer and a candidate for the next architecture, but it changes the design and the cost far more than the problem needs today.
