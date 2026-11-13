# C16-L02 Service models and the shared-responsibility line: reference solution

Verified on 2026-11-13: `solution.sh` was run followed by `check.sh` in Git Bash (Windows); all checks passed. Not run on Ubuntu 24.04.

## The matrix

The full reference `matrix.csv` is written by `labs/LAB02_Place_Brewbase_On_The_Service_Model_Map/solution.sh`. Summary by option:

| Component | A (all VMs) | B (managed DB + VMs) | C (containers + managed) |
|---|---|---|---|
| web, orders-api, inventory-api, worker | IaaS: customer patches, backs up, scales, secures | same as A | CaaS: patches shared, backs up customer (images and config in a repository), scales provider, secures customer |
| postgres | IaaS, all customer | PaaS: patches provider, backups shared, scales shared, access customer | same as B |
| cache | IaaS, all customer | IaaS | PaaS: patches provider, backups shared (state is disposable), scales shared, access customer |
| queue | IaaS, all customer | IaaS | PaaS: as cache; portability note for RabbitMQ |

Other defensible choices: `web` as static hosting (PaaS), `worker` as FaaS, `scales=shared` for CaaS where you configure min and max instances. The checks accept any combination that respects the rules; the rubric rewards the justification.

## Reference recommendation (summary)

Option C. Reasons: scaling moves to the provider (`orders-api/C`, `web/C`); `postgres/C` removes OS patching and gives a backup mechanism to test; `queue/C` and `cache/C` remove two stateful servers to patch and back up. Risk: lock-in and platform limits, mitigated by provider-neutral images and an ADR with a leave plan, plus load tests against limits. Shared items are tested: a quarterly restore drill, a twice-yearly building-loss drill, load tests at six times afternoon rate. Unchanged: data classification, access policy, identity.

The full text is in `solution.sh` (344 words).

## Marking notes

- Rubric (`files/rubric.md`): pass is 12 of 16.
- Common errors: marking `secures_access` as `provider`; choosing option A "for control" without counting staff time; claiming that a managed database needs no backup testing; no mitigation for the main risk.
- A learner choosing B or A can score full marks if the reasons cite rows and address all four owner goals honestly (for example choosing A with a clear plan for automation and patching).
