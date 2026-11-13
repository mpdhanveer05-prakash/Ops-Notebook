# C16-L01 From a back-office server to the cloud: reference solution

The arithmetic below was computed with Python 3.13 on 2026-11-13. All prices are the illustrative ones from the lesson, not real provider prices.

## Part A: classification

| # | Verdict | Reasoning |
|---|---|---|
| 1 | Cloud | Engineers add machines themselves (self-service), reached over the network, run on a shared provider pool, scale by adding machines and billed per machine-hour (measured). |
| 2 | Not cloud | Provisioning needs an e-mail and about a week: fails on-demand self-service and rapid elasticity. A fixed budget means no metering by use. It is virtualisation, not cloud. |
| 3 | Cloud (SaaS) | Anyone self-registers; usage (storage) is measured with a free allowance; served over the network from a pooled platform; capacity grows with stored photos without customer action. |
| 4 | Not cloud | Ticket-based provisioning fails self-service; dedicated physical servers fail pooling; monthly rental fails measured service and elasticity. |
| 5 | Cloud (private) | Portal self-service in minutes, network access, shared pool of hardware, elastic requests, and charge-back reports provide measured service. Ownership of the hardware does not matter to the definition. |

## Part B: where owning wins

Keep the festival (24 units for 2 weeks) and raise normal load to 20 units for 50 weeks:

```text
used     = 20 x 168 x 50 + 24 x 168 x 2 = 168,000 + 8,064 = 176,064 unit-hours
metered  = 176,064 x INR 4 = INR 7,04,256
owned    = INR 6,00,000
```

Owning is now cheaper by INR 1,04,256. Break-even normal load n: `(n x 8,400 + 8,064) x 4 = 600,000` gives `n = (150,000 - 8,064) / 8,400 = 16.9` units. One sentence: when normal load is about 17 of the 24 peak units (about 70 percent of the peak) or more, the valley is too shallow for elasticity to pay for the per-hour premium.

(Any other consistent change is acceptable if the arithmetic is shown.)

## Part C: five sentences

1. *Bad architecture:* `orders-api` stores sessions in process memory, so it cannot run as six copies at 07:30 until sessions move to the `cache` or the database.
2. *Backups:* `postgres` holds all orders; a managed disk replica would copy an accidental `DROP TABLE` too, so Brewbase still needs scheduled backups and a dated restore test.
3. *Identity:* the `worker`'s cloud credentials, if shared or stored in code, let a thief create servers on Brewbase's bill, so each component gets its own least-privilege identity.
4. *Cost:* a test copy of the whole stack left running after the festival promotion bills every hour, so every resource carries an owner and expiry tag and a budget alert is created first.
5. *Knowing the system:* the manual steps the IT manager performs after reboot (starting the queue before the worker) are invisible and will break the migrated system unless written as scripts.

## Part D: acceptance criteria (example)

1. Peak: a load test at 6 times mid-afternoon order rate, held for 2 hours, ends with p95 order-placement latency under 2 seconds and no failed orders (thresholds agreed with the owner).
2. Building loss: in a drill, the system is rebuilt in another zone or region within 4 hours with no more than 15 minutes of orders missing.
3. Backup: a restore of `postgres` into a fresh instance has succeeded; date and duration are recorded.
4. Not one person: a second engineer rebuilds the test environment from the repository alone, without help, and records the time.
5. Cost: a monthly report shows cost per component with every resource tagged; unexplained cost is under 5 percent.
6. Data location: the architecture document lists each data store's region and every one is in India, or has an approved exception.

## Marking notes

Part A: 1 mark per correct verdict with a named characteristic (5 marks). Part B: 2 marks for arithmetic, 1 for the sentence (3 marks). Part C: 1 per sentence naming a Brewbase fact (5 marks). Part D: 1 per testable criterion (6 marks). A pass is 14 of 19, and Part A must be at least 4 of 5.
