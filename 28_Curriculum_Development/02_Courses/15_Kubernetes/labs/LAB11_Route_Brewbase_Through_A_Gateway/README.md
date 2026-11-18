# C15-LAB11: Route Brewbase through a Gateway

## Objective

Install Envoy Gateway and cert-manager on kind, publish `brewbase.localtest.me` over HTTPS, route `/api/orders` and `/api/inventory` to separate APIs, send 10% of order traffic to a v2 backend in another namespace, and convert a legacy Ingress with `ingress2gateway`.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 4 GB free RAM. The scripts install pinned `kind`, `kubectl`, `helm` and `ingress2gateway` into `~/.local/bin` when missing. Time: 75-90 minutes.

## Prerequisites

C15-L11 and C15-L09. The services here are tiny echo servers (`hashicorp/http-echo:1.0`) that reply with their own name, so no Brewbase images are needed.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2, Envoy Gateway v1.10.0 (chart `oci://docker.io/envoyproxy/gateway-helm`), cert-manager v1.21.3, ingress2gateway v1.2.0.

> Authoring note: written without Docker; **not run end to end**. `bash -n` and YAML parsing only. Two things to confirm on first run: the ingress2gateway flags (`--providers`, `--input-file`) and the label `gateway.envoyproxy.io/owner-gateway-name` on the proxy Service.

## What you will build

```text
curl --resolve --> port-forward :18443 --> Envoy proxy (Gateway brewbase-gw, TLS) --> HTTPRoute --> web | orders-v1 90% / orders-v2 10% | inventory
```

## Steps

1. `chmod +x *.sh && ./setup.sh` creates the cluster and copies the manifests to `~/c15-lab11`.
2. Install Envoy Gateway with the Helm command of lesson section 7.1 and wait for the deployment; install cert-manager and wait for the webhook.
3. Apply `apps.yaml` (namespaces and four stand-in services). Check `kubectl -n brewbase get pods`.
4. Apply `platform.yaml` (GatewayClass, issuer, Certificate, Gateway). Expected: `Certificate READY True`; Gateway `Programmed True`.
5. Apply `routes.yaml`. Expected: HTTPRoute `Accepted True`, `ResolvedRefs True`. Try removing the ReferenceGrant to see `RefNotPermitted`, then restore it.
6. Port-forward the Envoy Service and run the curl commands of lesson 7.4. Count the split over 300 requests.
7. Run `ingress2gateway print --providers=ingress-nginx --input-file legacy-ingress.yaml > converted.yaml`; read the warnings; write `migration-notes.md`.
8. `./check.sh`. (`./solution.sh` does steps 2-7 for you.)

## Validation

`./check.sh` prints PASS/FAIL for: Gateway Programmed; route Accepted; refs resolved; `/` returns `web` over TLS verified with the issued CA; `/api/inventory` returns `inventory`; `x-canary: true` returns `orders-v2`; 300 requests give v2 between 10 and 60 (expected about 30); `converted.yaml` has an HTTPRoute.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Gateway never Programmed | Certificate not Ready, or controller not up | `kubectl -n infra describe gateway,certificate`; wait for cert-manager webhook |
| `Internal error occurred: failed calling webhook` when applying the issuer | cert-manager webhook not ready | Wait, then re-apply |
| Route `Accepted False` | Namespace lacks `gateway-access=true` | Label the namespace |
| curl `SSL certificate problem` | Missing `--cacert` | Extract `ca.crt` from the Secret |
| curl connection refused | Port-forward not running or wrong port | Restart `kubectl port-forward` |
| `ingress2gateway: unknown flag` | Version differences | `ingress2gateway print --help` and adapt |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Add a `RequestRedirect` filter that sends `/old-orders` to `/api/orders`.
2. Add `cloud-provider-kind` so the Gateway Service gets an address and drop the port-forward.
3. Add a second Gateway listener on port 80 that redirects to HTTPS.
