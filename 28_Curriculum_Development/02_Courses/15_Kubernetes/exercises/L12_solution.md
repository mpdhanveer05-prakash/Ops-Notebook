# C15-L12 Break the cluster: reference solution and marking notes

`labs/LAB12_Break_The_Cluster_Brewbase_Returns_404_And_503/solution.sh` applies all five fixes and writes a reference `incident.md`. The scripts passed `bash -n` but were **not run** against Docker during authoring.

## The five faults

| # | Fault | Symptom | Evidence | Fix |
|---|---|---|---|---|
| 1 | `web` Service `targetPort: 8080`, container listens on 5678 | `/` 503 with endpoints present | `get svc web -o jsonpath='{.spec.ports}'` vs container args | targetPort 5678 |
| 2 | `inventory` Service selector `app: inventry` | `/api/inventory` 503, empty EndpointSlice | `get svc -o wide`, `get pods --show-labels` | selector `app: inventory` |
| 3 | `orders` route `sectionName: http-internal` (listener hostname differs) | `/api/orders` 404 | route `Accepted False`, `NoMatchingListenerHostname` | sectionName `https` |
| 4 | no ReferenceGrant in `brewbase-orders` | 500 after fix 3 | `ResolvedRefs False`, `RefNotPermitted` | ReferenceGrant from HTTPRoute in `brewbase` to Services |
| 5 | CoreDNS Corefile `kubernetes cluster.locl` | 502 after fix 4; `nslookup kubernetes.default` fails | CoreDNS ConfigMap, nslookup | restore `cluster.local`, restart CoreDNS |

## Marking guide for incident.md

- Timeline shows one change per retest and the symptom changing 404, 500, 502, 200 for the orders path.
- Each cause has a command and output line, not an assertion.
- Prevention is concrete: a post-deploy status check, selector/label policy, DNS probe, error-rate alert. "Be more careful" earns no credit.
- Mark down: restarting pods as a fix, `-k` in evidence, changing `containerPort` for fault 1, deleting the route and recreating it without understanding why it failed.
