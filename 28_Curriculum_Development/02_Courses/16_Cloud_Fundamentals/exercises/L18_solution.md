# C16-L18 Troubleshooting: access denied: reference solution

The broken set, the fixes and the tests below were run on 2026-11-13 with the lab's `policy_eval.py` (Windows Git Bash, CPython 3.13). The broken set was built by mutating the C16-L16 policy set `brewbase.json`. Results: before the fixes, the five requests were denied for five different reasons (shown below) and the nine must-deny tests passed (`9/9 tests passed`); after the fixes, all five requests were allowed and `9/9 tests passed`. Not run on Ubuntu 24.04.

## Part 1: the five faults (mutations of `brewbase.json`)

| # | Fault added | Failing request |
|---|---|---|
| 1 | In `role/orders-api`, `api-queue-send` resource typo: `queue/order-procesing` | `role/orders-api` `queue:Send` on `queue/order-processing` |
| 2 | In `role/worker`, a stale `Deny` statement `old-freeze` for `db:Write` on `db/*` | `role/worker` `db:Write` on `db/orders` |
| 3 | Guardrail `G-EU-ONLY`: Deny `*` on `*` unless `region` is `eu-west-1` or `eu-central-1` | `role/ci-deploy` `image:Push` on `image/orders-api` with `region: us-east-1` |
| 4 | Resource policy `images-vpc-only` on `bucket/brewbase-menu-images`: Deny `storage:*` unless `source_ip_in` is `10.0.0.0/16` | `role/web-frontend` `storage:GetObject` on `bucket/brewbase-menu-images/latte.png` from `10.9.0.4` |
| 5 | `role/ci-deploy` statement `ci-staging` (`deploy:Update` on `env/staging`) now has the condition `mfa: true` | `role/ci-deploy` `deploy:Update` on `env/staging` with `mfa: false` |

## Part 2: evaluator output before the fixes

```text
  1 DENY  role/orders-api queue:Send queue/order-processing  [implicit deny: no statement allows this; -]
  2 DENY  role/worker db:Write db/orders  [explicit deny in identity; identity:role/worker:old-freeze]
  3 DENY  role/ci-deploy image:Push image/orders-api  [explicit deny in guardrail; guardrail:G-EU-ONLY:G-EU-ONLY]
  4 DENY  role/web-frontend storage:GetObject bucket/brewbase-menu-images/latte.png  [explicit deny in resource; resource:bucket/brewbase-menu-images:images-vpc-only]
  5 DENY  role/ci-deploy deploy:Update env/staging  [implicit deny: no statement allows this (an allow exists but its condition failed); -]
        near miss: identity:role/ci-deploy:ci-staging failed ['mfa']
```

## Part 3: the fixes

| # | Category | Safe fix |
|---|---|---|
| 1 | missing allow | Correct the typo: `queue/order-processing` |
| 2 | explicit deny | Delete `old-freeze` (the migration is over); if the freeze must stay for one database, narrow the resource to that database |
| 3 | guardrail | Do not touch the guardrail; run the job in `eu-west-1` (change the request's region) |
| 4 | resource policy | Add the application's new range to the exception: `unless: {source_ip_in: ["10.0.0.0/16", "10.9.0.0/16"]}` |
| 5 | condition | Replace the MFA condition on the pipeline's statement with the CI runner subnet: `condition: {source_ip_in: ["10.20.0.0/24"]}` (and keep MFA for humans) |

Result after the fixes: five `ALLOW` lines, with deciding statements `api-queue-send`, `worker-status`, `ci-push`, `web-reads-images` and `ci-staging`.

## Part 4: nine must-deny tests (all still deny after the fixes)

worker cannot send to the queue; developer cannot delete the orders database (guardrail); backup job cannot delete a dump (resource deny); CI cannot deploy to production without MFA; CI cannot read the orders database; web front end cannot write images; orders-api cannot deploy; orders-api in `us-east-1` is denied (guardrail); web front end from `203.0.113.5` is denied (resource deny).

## Part 5: runbook (shape)

1. Reproduce and write down who, action, resource, conditions; confirm the identity with the provider's "who am I" call.
2. Read the reason class in the message.
3. Find the deciding statement with the simulator or evaluator.
4. Classify into the five categories (table: category, evidence, safe fix, as in Part 3).
5. Ask: should this request succeed at all?
6. Apply the smallest fix; run the failing requests and the must-deny suite.
7. Record the change: what, which statement, why.

## Marking notes

- Five different categories are required; two faults of the same category lose a mark.
- The guardrail fault must be fixed by changing the request or documenting an exception request, not by editing the guardrail.
- Reject fixes that add `"*"` to actions or resources, and fixes that delete a Deny without checking its intent.
- A good runbook includes the "should this succeed at all?" step and names the near miss as the evidence for condition failures.
