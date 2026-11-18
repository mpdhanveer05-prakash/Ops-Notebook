# C15-L22 NetworkPolicy and protecting Secrets: reference solution and marking notes

Not run against a cluster during authoring (no Docker or kubectl was available); `labs/LAB22_*/files/fix.yaml` shows the policy style used in the lab. The lab's own reference fix is applied by `solution.sh`.

## Lab marking table

| Fault | Evidence | Cause | Fix |
|---|---|---|---|
| DNS | `nslookup` fails in the worker; logs show `000` for every call | Egress to CoreDNS denied by default deny | `allow-dns-egress`: UDP and TCP 53 to `k8s-app=kube-dns` in `kube-system` |
| Worker to inventory-api and queue | After DNS works, `curl -m 3` to the IPs times out | No egress rule at the worker (ingress is already allowed by the same-namespace policy) | `worker-egress` rules for TCP 5000 and TCP 5672 |
| Worker to API server | ConfigMap call still `000` | No egress to the API server address | `ipBlock` `/32` of the `kubernetes` EndpointSlice address on TCP 6443 |
| Monitoring scrape | `scrape=000` in `monitoring` | Ingress from another namespace is denied | `monitoring-to-orders-api`: `namespaceSelector` and `podSelector` in one item, TCP 8080 |
| RBAC | `config=403`; `can-i` says `no` | Role names `brewbase-config-v1` | Role allows `get` on `brewbase-config` |
| Encryption | etcd value readable | Encryption not configured | `EncryptionConfiguration` with `secretbox` first, `identity` last; flag, volume, mount; rewrite Secrets; value starts with `k8s:enc:secretbox:v1:key1` |

Marking: credit diagnosis in layers (DNS, then connectivity, then API access, then RBAC), least-privilege fixes (no deleting default deny, no `0.0.0.0/0` allows), and noticing that the RBAC error only appears after the network is fixed.

## Assignment reference

- Policies: `default-deny-all`; `allow-dns-egress`; `web-from-gateway` (ingress to `web` from the `gateway-system` namespace, TCP 8080); `web-to-orders` (egress from `web`) and `orders-from-web` (ingress to `orders-api`); `orders-to-postgres` (egress from `orders-api` to `postgres` on TCP 5432) and `postgres-from-orders` (ingress to `postgres` from `orders-api` only).
- A good `deny-test.sh` includes: allowed `web`-labelled test Pod to `orders-api` expects `200`; allowed `orders-api`-labelled test Pod to `postgres:5432` expects a connection; a test Pod with no labels to `postgres` expects `000`; a Pod in another namespace to `orders-api` expects `000`; exit code equals the number of wrong results.
- Secrets comparison: PostgreSQL password with SOPS (age) or Sealed Secrets (risks: private key backup and distribution; per-cluster sealing); notification API key with ESO (risks: dependency on the external store, credentials to reach it, the synced Secret still stored in etcd, so encrypt at rest).
- A common error is `podSelector` and `namespaceSelector` in separate list items (OR), which allows every Pod in the other namespace.
