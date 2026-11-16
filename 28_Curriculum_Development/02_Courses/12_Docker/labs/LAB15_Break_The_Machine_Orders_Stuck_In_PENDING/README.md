# C12-LAB15 Break the machine: orders stuck in PENDING

> Lesson: [C12-L15 Troubleshooting a multi-container application](../../lessons/L15_Troubleshooting_A_Multi_Container_Application.md) · Tier: `local-containers` · Cost: free · About 60 to 90 minutes · Status: draft, not yet run with Docker · Broken start: yes

## Objective

A script starts the Brewbase stand-in stack with four hidden faults. Users report that orders never confirm and that the web page shows intermittent 502 errors. Follow the request path service by service, find every fault, restore service, and write an incident note with the cause and the prevention for each.

## Environment and cost

Ubuntu Server 24.04 with Docker Engine and Compose v2, about 2 GB of free RAM, public images and one `pip install` during the build, no accounts, free. Port 8080 must be free. The stack is the LAB13 stand-in stack (one Python file playing four roles), **not** the real Brewbase code.

## Prerequisites

C12-LAB13 and C12-LAB14, and C12-L15 sections 1 to 8 (symptom-first triage, the request path, the command set).

## Tools and versions

`docker compose version`, `curl`, `jq` (optional), `python3`.

## What you will build

Nothing new: you restore a stack and produce evidence.

```text
Request path (healthy):
 browser -> web (nginx) -> orders-api -> PostgreSQL (row PENDING) + queue (message)
 worker <- queue ; worker -> inventory-api (reservation) ; worker -> PostgreSQL (CONFIRMED)
```

## Steps

1. `bash setup.sh`. It starts the stack in `~/c12-lab15` and prints the user report. Do not read `compose.yaml` yet.
2. Reproduce the symptom as a user would: open `http://localhost:8080`, press the button several times, and place orders from the command line:
   ```bash
   curl -s -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
   curl -s localhost:8080/api/orders/1
   ```
3. Triage from the symptom down the request path. For every hop write in `~/c12-lab15/incident.md` (section "Timeline") what you checked, what you saw and what you concluded. Useful commands: `docker compose ps -a`, `docker compose logs --since 5m <service>`, `docker compose events --since 10m` (leave it running in a second terminal while you reproduce), `docker compose exec <service> env`, `docker inspect --format '{{json .State.Health}}' <container>`, `docker compose exec postgres psql -U brewbase -d brewbase -c 'select status, count(*) from orders group by 1'`, `docker stats --no-stream`.
4. Fix one fault at a time with the smallest change, run `docker compose up -d` and re-test. After each fix record what changed in the symptom: a fault can hide behind another one.
5. When you believe the stack is healthy, place 20 orders four at a time to test concurrency:
   ```bash
   seq 1 20 | xargs -P4 -I{} curl -s -o /dev/null -w '%{http_code}\n' -X POST -H 'Content-Type: application/json' -d '{"item":"latte","qty":1}' localhost:8080/api/orders
   ```
   Every line must be `201`, and the orders must reach `CONFIRMED`.
6. Finish `incident.md`: sections Symptom, Timeline, Causes, Fix, Prevention (at least 150 words in total; delete the template lines in parentheses).

## Validation

```bash
bash check.sh
```

It requires every service to be running and healthy, 20 concurrent orders all accepted with HTTP 201, the 20 newest orders all `CONFIRMED` within 30 seconds, and a completed `incident.md`. It must fail right after `setup.sh` and pass after `solution.sh`.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| You fixed a setting but nothing changed | The container was not recreated | `docker compose up -d` recreates changed services; check `docker compose config` shows your change |
| `docker compose logs` shows nothing for a service | The container never started (state `Created`) | `docker compose ps -a`, then read why its dependency did not become healthy |
| Port 8080 already allocated | Another program uses it | Stop it, or change the published port in `compose.yaml` and set `BASE_URL` for `check.sh` |
| Everything is healthy but a few orders stay PENDING | Orders created during the faulty period were lost or never processed | Only the 20 newest orders are checked; explain in the note what happened to the old ones |
| `check.sh` reports no `incident.md` sections | Headings changed | Keep the five `## ` headings from the template |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Re-introduce `ORDERS_MEMORY_LEAK=1` with a `mem_limit` on `orders-api`, send orders in a loop, and use `docker stats` and `docker inspect` (`OOMKilled`) to prove the cause.
- Add `INVENTORY_LATENCY_MS=1500` to `inventory-api` and describe the effect on order confirmation time and on the web page.
- Write a 10-line smoke test script that would have caught all four faults before release.
