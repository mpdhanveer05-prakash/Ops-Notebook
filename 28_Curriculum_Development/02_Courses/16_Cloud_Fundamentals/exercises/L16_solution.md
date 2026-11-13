# C16-L16 Cloud identity and access management concepts: reference solution

The policy file and test file below were run on 2026-11-13 with the lab's `policy_eval.py` (Windows Git Bash, CPython 3.13): `python policy_eval.py --policies policies/mine.json --tests tests/mine_tests.json` printed `12/12 tests passed` and exited 0. They were not run on Ubuntu 24.04.

## Part 1: `actors.md` (shape)

| Actor | Identity type | Permissions in words |
|---|---|---|
| Asha, developer | Human user in `developers`, MFA | Read databases from the VPN; deploy to staging; deploy to prod only with MFA |
| On-call operator | Human user in `operators` | Restart services; read logs; no direct data access |
| `orders-api` | Workload identity | Send to the order queue; read and write the orders database |
| `worker` | Workload identity | Receive and delete from the order queue; read and write orders |
| `inventory-api` | Workload identity | Read and write the inventory database; read its own secret |
| CI pipeline | Role assumed through federation | Push the `orders-api` image; update staging only |
| Backup job | Workload identity | Put objects into the backup bucket; never delete |

## Part 2: `policies/mine.json`

```json
{
 "identity_policies": {
  "role/orders-api": [
   {"sid": "api-queue-send", "effect": "Allow", "actions": ["queue:Send"], "resources": ["queue/order-processing"]},
   {"sid": "api-db", "effect": "Allow", "actions": ["db:Read", "db:Write"], "resources": ["db/orders"]}
  ],
  "role/worker": [
   {"sid": "worker-queue", "effect": "Allow", "actions": ["queue:Receive", "queue:Delete"], "resources": ["queue/order-processing"]},
   {"sid": "worker-db", "effect": "Allow", "actions": ["db:Read", "db:Write"], "resources": ["db/orders"]}
  ],
  "role/inventory-api": [
   {"sid": "inv-db", "effect": "Allow", "actions": ["db:Read", "db:Write"], "resources": ["db/inventory"]},
   {"sid": "inv-secret", "effect": "Allow", "actions": ["secret:Read"], "resources": ["secret/inventory-db"]}
  ],
  "role/backup-job": [
   {"sid": "backup-put", "effect": "Allow", "actions": ["storage:PutObject"], "resources": ["bucket/brewbase-backups/*"]}
  ]
 },
 "resource_policies": {
  "bucket/brewbase-backups": [
   {"sid": "backups-immutable", "effect": "Deny", "principals": ["*"], "actions": ["storage:DeleteObject*"],
    "resources": ["bucket/brewbase-backups/*"]}
  ]
 }
}
```

## Part 3: `tests/mine_tests.json` (twelve cases)

Each case has the lab's shape: `{"name": ..., "expect": "Allow"|"Deny", "request": {"principal", "action", "resource", "context"}}`. The twelve cases used for the verification run:

| # | Name | Expect |
|---|---|---|
| 1 | api sends orders (`role/orders-api`, `queue:Send`, `queue/order-processing`) | Allow |
| 2 | worker receives orders | Allow |
| 3 | inventory reads its secret (`secret:Read`, `secret/inventory-db`) | Allow |
| 4 | backup uploads a dump (`storage:PutObject`, `bucket/brewbase-backups/2026-11-13.dump`) | Allow |
| 5 | worker cannot send to the queue | Deny (implicit) |
| 6 | worker cannot read the inventory secret | Deny (implicit) |
| 7 | inventory cannot read the orders database | Deny (implicit) |
| 8 | backup cannot delete a dump (`storage:DeleteObject`) | Deny (explicit, resource policy) |
| 9 | api cannot write to the backup bucket | Deny (implicit) |
| 10 | unknown role `role/nobody` reads orders | Deny (implicit) |
| 11 | api cannot read secrets | Deny (implicit) |
| 12 | worker cannot delete the database (`db:Delete`) | Deny (implicit) |

Case 8 is the explicit-deny demonstration: no Allow in `mine.json` gives the backup job `storage:DeleteObject`, so for a stricter proof temporarily add `"storage:*"` to `backup-put`, observe that case 8 still returns Deny with reason "explicit deny in resource", and revert.

## Marking notes

- Full marks need all five acceptance criteria. The most common loss is a wildcard resource or action in a convenience statement.
- Accept any correct variation in naming. Do not accept a policy that passes only because a wildcard was added and the must-deny cases were weakened; read the test file.
- Typical weak answers: tests that are all "must allow"; a Deny test that passes for the wrong reason (the role simply has no Allow, so it is an implicit deny, not the explicit deny the criterion asks for).
- The actor table is judged on reasons, not on matching these exact rows.
