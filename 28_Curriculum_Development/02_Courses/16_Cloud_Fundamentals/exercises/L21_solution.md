# C16-L21 Designing for high availability: reference solution

The script below was run on 2026-11-13 on the author's machine (Windows, Git Bash, CPython 3.13) and printed exactly the numbers shown. Prices are the invented prices of the assignment; they say nothing about any provider.

## Part 1: single points of failure of the current design (`ha_review.md`)

| Component | If only this fails | What removes the weakness |
|---|---|---|
| The one VM running `orders-api` and `web` | Orders stop | Two or more instances in two zones behind a load balancer |
| PostgreSQL on that VM | Orders and data unavailable | Replica in a second zone and a promotion procedure, or a managed multi-zone database |
| The load balancer (if there is a single-zone one) | No entry point | A managed load balancer configured over two zones |
| Outbound path (one NAT gateway) | Private machines cannot reach updates or payment providers | One NAT per zone |
| The single availability zone | Everything above at once | Copies in at least two zones |
| The person who knows the restore and failover steps | Recovery waits for them | A written runbook, practised by two people |
| The last release | A bad deployment takes everything | Staged rollout, one zone at a time, rollback |

## Part 2: instance counts

- Peak 80 requests per second, 20 per instance: 80 / 20 = 4 instances carry the peak.
- Two zones: after losing one zone, one zone must carry all 4, so each zone needs 4 / 1 = **4 instances**, 8 in total.
- Three zones: after losing one zone, two zones must carry 4, so each needs 4 / 2 = **2 instances**, 6 in total.

## Parts 3 and 4: costs and availability (script `ha_review.py`)

```python
import math
from math import comb
PEAK, CAP, PRICE, HOURS = 80, 20, 0.05, 730
NAT = 0.045
z = 0.999
need = math.ceil(PEAK / CAP)            # instances needed to carry the peak
def per_zone(zones):                    # after losing one zone, (zones-1) zones must carry the peak
    return math.ceil(need / (zones - 1))
for zones in (2, 3):
    k = per_zone(zones)
    total = k * zones
    cost = total * PRICE * HOURS
    nat = zones * NAT * HOURS
    need_zones = math.ceil(need / k)    # zones that must be up to carry the peak
    avail = sum(comb(zones, up) * z**up * (1 - z)**(zones - up) for up in range(need_zones, zones + 1))
    down_min = (1 - avail) * HOURS * 60
    print(f"{zones} zones: {k} per zone, {total} instances, instances {cost:.2f}, NAT {nat:.2f}, total {cost+nat:.2f}; availability {avail:.9f}, downtime {down_min:.3f} min ({down_min*60:.1f} s) per month")
```

```text
2 zones: 4 per zone, 8 instances, instances 292.00, NAT 65.70, total 357.70; availability 0.999999000, downtime 0.044 min (2.6 s) per month
3 zones: 2 per zone, 6 instances, instances 219.00, NAT 98.55, total 317.55; availability 0.999997002, downtime 0.131 min (7.9 s) per month
```

(The version of the script used for the run did not import `comb` at the top; it is shown here with the import in the normal place and produces the same numbers.)

## Part 5: recommendation

Three zones are about 40.15 per month cheaper (317.55 against 357.70) because each zone only has to carry half the peak after a loss, so total capacity is 6 instances instead of 8, even after paying for a third NAT gateway. Two zones are slightly more available on paper (2.6 seconds against 7.9 seconds of expected downtime a month) because a three-zone design needs two of three zones, which fails more often than needing one of two.

**Recommendation:** three zones if the team can operate three (the saving grows with load), two zones if simplicity matters more; both differences are tiny against any realistic target such as 99.9 percent. The important point is that "more zones" does not automatically mean "more cost": the cost of static stability falls as the number of zones rises.

**An assumption that real systems violate:** zones fail independently and failover is instant. A bad release or a regional control-plane problem hits all zones at once, and promotion is not instant. The numbers are ceilings. To test the assumption, run a zone-loss drill (as in the lab) and measure the outage, and deploy one zone at a time.

## Part 6: graceful degradation for `inventory-api`

When `inventory-api` is unavailable, `orders-api` accepts the order and marks the reservation "pending"; the shop sees the order with a small "stock to be confirmed" note. We accept a rare oversell, which the operations manager has agreed is cheaper than refusing sales, and a reconciliation job closes the pending reservations when inventory returns.

## Marking notes

| Criterion | What full marks look like |
|---|---|
| SPOF table | At least six rows, one about a person or process, each with a removal |
| Instance counts | 4 per zone (8) and 2 per zone (6), with the "remaining zones" reasoning |
| Numbers | Costs 292.00 / 219.00 for instances; NAT 65.70 / 98.55; availability 0.999999 and 0.999997002; produced by a running script |
| Recommendation | Names the trade-off (cost against complexity, tiny availability difference) and an assumption (independence, instant failover) |
| Honesty | No provider claim without "check the current documentation"; invented prices labelled as such |

Common faults: dividing by the number of zones instead of the number of *remaining* zones; computing three-zone availability as 1 - z^3 (which would be right only if one surviving zone could carry the peak); forgetting that the NAT cost scales with zones.
