# C15-L11 Route Brewbase through a Gateway: reference solution and marking notes

`labs/LAB11_Route_Brewbase_Through_A_Gateway/solution.sh` does the whole lab. The scripts passed `bash -n` but were **not run** against Docker during authoring.

## Reference sequence

```bash
helm install eg oci://docker.io/envoyproxy/gateway-helm --version v1.10.0 -n envoy-gateway-system --create-namespace
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.21.3/cert-manager.yaml
kubectl apply -f apps.yaml && kubectl apply -f platform.yaml && kubectl apply -f routes.yaml
kubectl -n infra wait gateway/brewbase-gw --for=condition=Programmed
ingress2gateway print --providers=ingress-nginx --input-file legacy-ingress.yaml > converted.yaml
```

## Marking guide

| Criterion | Evidence |
|---|---|
| Roles respected | GatewayClass and Gateway (and the Certificate) are in `infra`; the HTTPRoute is in `brewbase`; the ReferenceGrant is in `brewbase-canary` |
| TLS | Gateway listener HTTPS with `certificateRefs` to a cert-manager Secret; curl verifies with the issued CA |
| Routing | `/` web, `/api/orders` orders, `/api/inventory` inventory; header rule listed before the weighted rule |
| Split | 300 requests give about 30 (acceptable 10-60) v2 responses |
| Status | `Accepted` and `ResolvedRefs` true; removing the grant gives `RefNotPermitted` (the learner should have tried it) |
| Migration notes | Every ingress2gateway warning addressed or explained; class name changed to `eg`; annotation inventory |

Mark down: `-k` in the evidence, `from: All` without justification, a ReferenceGrant in the wrong namespace, weights described as percentages that "must sum to 100".
