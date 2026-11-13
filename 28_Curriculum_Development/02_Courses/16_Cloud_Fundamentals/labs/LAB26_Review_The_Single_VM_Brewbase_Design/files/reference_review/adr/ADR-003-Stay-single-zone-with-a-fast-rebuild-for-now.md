# ADR-003: Stay on one VM for now, with a documented rebuild and a decision trigger for a second zone

## Status

Proposed (2026-11-13), owner: engineering-manager. Addresses R04 and R09.

## Context

A single VM in one zone is a single point of failure. A two-zone design (second VM, load balancer, managed database with a standby) removes it but, using the estimates from C16-L24, can cost several times more per month. The owner can pay "a little more" but not "double the bill", and has accepted about two hours of downtime in a bad month. The trade-off is **reliability** against **cost optimisation**, with an **operational excellence** component (a rebuild must actually work).

## Decision

Do not build the second zone yet. Instead: write down RTO 2 hours and RPO 24 hours; capture the VM build as a script so a replacement VM can be created and restored from the latest backup within the RTO (practised once a quarter); add an uptime alert (R08). Re-open this decision when any trigger occurs: a second month with an outage over one hour, more than twice the current order volume, or a contract that demands higher availability.

## Consequences

- Positive: keeps the bill low; the recovery path becomes real and tested; forces the RTO and RPO conversation with the owner.
- Negative: any zone failure still means up to two hours of downtime, including possibly before opening time; recovery depends on the backup (ADR-001) and on someone being available.
- The next review must check the triggers; if one fires, the design moves to the capstone's two-zone architecture.

## Rejected alternatives

- Two zones with a load balancer and managed database now: removes the single point of failure but multiplies the monthly cost and the operating surface before the need is proven.
- A warm standby VM in a second zone that is kept stopped: cheaper than two active VMs, but needs the same rebuild automation to be useful and adds disks, address and snapshot cost; consider after the rebuild script exists.
- Do nothing: no tested recovery path and no agreed RTO/RPO; rejected as the status quo that caused the review.
