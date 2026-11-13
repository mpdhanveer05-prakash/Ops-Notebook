# ADR 0001: Compute model for each Brewbase component

Status: proposed

## Context

TODO: what Brewbase must run, the traffic pattern (lunch peak, idle night), the team size and skills, and the budget. Cite your measurements (start seconds and memory MB) from measurements.csv.

## Decision

Fill the table: one row per component, one compute model from: vm, container, managed kubernetes, function, managed service. Start the Compute model cell with the model name.

| Component | Compute model | Why (scaling unit, cost shape) |
|---|---|---|
| `web` | TODO | TODO |
| `orders-api` | TODO | TODO |
| `inventory-api` | TODO | TODO |
| `worker` | TODO | TODO |
| `postgres` | TODO | TODO |
| `cache` | TODO | TODO |
| `queue` | TODO | TODO |

## Alternatives considered

TODO: at least two rejected options and why (for example "Kubernetes for everything").

## Consequences

TODO: what gets easier, what gets harder, the operational burden (who patches, who is paged), and when to revisit this decision.
