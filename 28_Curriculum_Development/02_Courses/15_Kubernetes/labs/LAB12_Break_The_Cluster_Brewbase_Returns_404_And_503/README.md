# C15-LAB12: Break the cluster: brewbase.localtest.me returns 404 and 503

## Objective

Starting from the symptoms only, find and fix five networking faults in a Gateway-fronted Brewbase stack using the outside-in method, then write an incident note with evidence.

## Environment and cost

Free. Linux with Docker Engine, internet access, about 4 GB free RAM. Time: 60-90 minutes. **Do not read `files/*.yaml`, `setup.sh` or `solution.sh` before you try**: they contain the faults and the answers.

## Prerequisites

C15-L12, C15-L11, C15-L10, C15-L09.

## Tools and versions

kind v0.33.0 (node `kindest/node:v1.37.0`, digest pinned in `files/lib.sh`), kubectl v1.37.2, Helm v4.3.2, Envoy Gateway v1.10.0, cert-manager v1.21.3, `hashicorp/http-echo:1.0`, `nginx:1.27-alpine`.

> Authoring note: written without Docker; **not run end to end**. Only `bash -n` and YAML parsing were run. This is a broken-start lab: `check.sh` is designed to fail right after `setup.sh` and pass after `solution.sh`.

## What you will build

```text
client -> Gateway (https listener) -> HTTPRoutes -> web | inventory | orders-api (other namespace) -> inventory (via DNS)
```

## Steps

1. `chmod +x *.sh && ./setup.sh`. It builds the stack (several minutes) and prints the symptoms: `/` 503, `/api/inventory` 503, `/api/orders` 404.
2. Reach the Gateway: find the Envoy Service in `envoy-gateway-system` (label `gateway.envoyproxy.io/owner-gateway-name=brewbase-gw`), `kubectl port-forward` it to local port 18443, and extract the CA from `secret/brewbase-tls` in `infra`.
3. For each failing path walk the outside-in flow of the lesson. Record the command and output that proves each cause.
4. Fix **one** thing at a time and retest from outside. Expect the `/api/orders` symptom to change as you go.
5. Write `~/c15-lab12/incident.md` with sections `## Symptom`, `## Timeline`, `## Causes`, `## Fix`, `## Prevention`.
6. `./check.sh`.

## Validation

`./check.sh` makes three HTTPS requests (`GET /` expects `web`; `GET /api/inventory` expects `reserved`; `POST /api/orders` expects `reserved`, which proves orders-api could resolve and reach inventory) and checks `incident.md` (five headings, at least 150 words, mentions of the selector, `targetPort`, listener/`sectionName`, `ReferenceGrant` and CoreDNS/Corefile).

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` stops waiting for the Gateway | Controller or certificate slow, or images not pulled | Re-run `./setup.sh` (idempotent); inspect pods in `envoy-gateway-system` |
| `check.sh` says no Envoy Service | Label name differs on your Envoy Gateway version | `kubectl -n envoy-gateway-system get svc --show-labels` and adjust the selector in `check.sh` |
| Port 18443 busy | Another port-forward | Set `CHECK_PORT` |

## Cleanup

`./cleanup.sh && ./check.sh --cleaned`

## Stretch goals

1. Add a post-deploy script that fails unless every HTTPRoute is `Accepted` and every Service has at least one ready endpoint.
2. Reproduce the `ndots` latency: time `nslookup api.example.com` from a pod, then with a trailing dot.
