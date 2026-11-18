# C11-L21 Practical assignment: reference solution and marking notes

## Migrations

| File | Type | Content |
|---|---|---|
| `004_expand_add_status.sql` | expand, before deploy | `ALTER TABLE orders ADD COLUMN status TEXT; UPDATE orders SET status = status_text WHERE status IS NULL;` |
| `005_expand_index_status.sql` | expand, before deploy | `CREATE INDEX idx_orders_status ON orders(status);` |
| `006_contract_drop_status_text.sql` | contract, **separate later release** | `ALTER TABLE orders DROP COLUMN status_text;` (SQLite 3.35 or newer) |

## Compatibility results to expect

After 004 and 005: the previous version (reads and writes `status_text`) passes; v2.4 (writes both) passes. After 006 run too early: the previous version fails, v2.4 fails (it still writes `status_text`), and only a version that uses `status` alone passes. A learner who runs 006 together with the deploy should see the failure and explain it.

## rollout.sh

The reference is `files/solution/rollout.sh` in the lab. Marking points: the replica leaves the proxy before it is replaced; NGINX is tested and reloaded each time; the gate checks `/readyz` and `/version`; the wait is bounded; on failure the old tag is restored, the proxy is repaired and the exit status is 1; the other replicas are never touched after a failure.

## Release plan (what a good one says)

- **Strategy:** rolling update: three replicas, a schema change and a readiness change; blue-green is unnecessary cost for this risk.
- **Stages:** `migrate expand` (once), `deploy rolling`, `verify /version and error rate`, and later a separate `migrate contract`.
- **Rollback rule:** any failure before the contract step: roll back to the previous tag (the expanded schema still works with it); after the contract step: roll forward.
- **Cannot be rolled back:** the contract migration, and data written only to the new column afterwards.
- **Owner and date:** a named person owns the contract step; the date is after the longest-lived consumer (for example a nightly report) has been checked.

## Marking

| Criterion | Points |
|---|---|
| Migrations split correctly into expand and contract, contract flagged | 3 |
| Compatibility evidence for old and new versions at each step | 3 |
| `rollout.sh` meets the behaviour (checked by `check.sh`) | 3 |
| k6 shows zero failures; the bad build stops after the first replica | 3 |
| Release plan: strategy, order, rollback rule, irreversible items, owner | 3 |

Pass: 12 of 15 with no zero in the rollout criteria.
