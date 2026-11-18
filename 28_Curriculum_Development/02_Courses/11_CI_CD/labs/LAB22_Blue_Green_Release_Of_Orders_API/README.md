# C11-LAB22 Blue-green release of orders-api

> Lesson: [C11-L22 Blue-green deployment](../../lessons/L22_Blue_Green_Deployment.md) · Tier: `local-containers` · Cost: free · About 120 minutes · Status: draft, not yet run with Docker

## Objective

Release a new `orders-api` version to the idle colour, smoke-test it on a private port, switch NGINX atomically, verify the new version from outside, and roll back by switching back. Success: k6 shows no failed requests across the switch and the rollback, and the pipeline refuses to switch when the idle colour's smoke test fails.

## Environment and cost

Ubuntu 24.04 with Docker Engine, Compose v2, `curl`, `python3`. Free, no accounts. Ports 8080 (public router), 3201 (blue, private) and 3202 (green, private) on 127.0.0.1.

The original lab description builds on the runner from C11-LAB18 (an ephemeral self-hosted GitHub Actions runner). Everything that matters for blue-green runs from the script `bluegreen.sh`, which you can run by hand or from that runner. The workflow wiring is an optional manual step (step 9), because it needs a GitHub account and the runner.

## Prerequisites

Sections 1 to 8 of C11-L22 and the rolling update from C11-LAB21 (same stand-in application and NGINX layout).

## Tools and versions

Record `docker compose version` and `docker --version`. The application is the course stand-in `orders_api.py`; `v3-bad` is built with `BAD_CONFIG_KEY=true`, so it starts and reports ready but every `/orders` call fails with 500. That is what makes it a good test of a smoke test.

## What you will build

```text
~/c11-lab22/
  compose.yaml         blue and green (identical apart from tag and name) + nginx
  nginx/conf.d/        default.conf (fixed) and active.conf (the switch: which colour is live)
  bluegreen.sh         status | deploy | smoke | switch | rollback | release   (you write switch, verify and rollback)
  state/               active colour, tag per colour, history.log
```

## Steps

1. `bash setup.sh`, then `cd ~/c11-lab22`. `./bluegreen.sh status` should print `active=blue blue=v1 green=v1`.
2. Read `bluegreen.sh` and `nginx/conf.d/active.conf`. Blue is live; the router sends everything to `blue:3000`. Green is idle and also reachable on private port 3202.
3. Implement the three functions in the marked learner section:
   - `verify_outside`: 20 fresh requests to `http://127.0.0.1:8080/version` must all report the expected version.
   - `cmd_switch COLOUR`: write a new `active.conf` pointing at that colour into a temporary file **in the same directory**, rename it over the old one, test and reload NGINX, record the active colour and a line in `state/history.log`, then verify from outside.
   - `cmd_rollback`: smoke-test the previous colour and, only if it is healthy, switch back to it.
4. Release a good version by hand, step by step:
   ```bash
   ./bluegreen.sh deploy v2          # starts v2 on the idle colour (green)
   ./bluegreen.sh smoke green v2     # four checks on the private port
   curl -s localhost:8080/version    # still v1: nobody sees v2 yet
   ./bluegreen.sh switch green
   curl -si localhost:8080/version | grep -i '^x-'
   ```
   Expected: after the switch `X-Version: v2` and `X-Served-By: green`.
5. Roll back: `./bluegreen.sh rollback`, then `curl -si localhost:8080/version | grep -i '^x-'` should show `v1` from `blue`. Why is this rollback instant, and what would make it unsafe? Write two sentences.
6. Try the bad build: `./bluegreen.sh release v3-bad`. Expected: `SMOKE FAIL: cannot create an order on ...`, the line `REFUSING to switch`, a non-zero exit, and `curl localhost:8080/version` unchanged. Look at `docker compose logs green | tail` to see the 500s the smoke test caught.
7. Run it under load: in one terminal `./run-k6.sh 60s`, in another (after 3 seconds) `./bluegreen.sh release v2`, then `./bluegreen.sh rollback`. k6 should report zero failed requests.
8. Long-lived connections: run `curl -s "localhost:8080/events?n=30" &` (a 15-second stream), switch colours while it runs, and watch it. The stream keeps reporting the version of the colour it started on until it ends, while new requests already get the new version. Explain why, and what `worker_shutdown_timeout` in NGINX is for.
9. Optional, manual (needs GitHub and the LAB18 runner): copy `workflows/bluegreen.yml` to `.github/workflows/` in your repository, run it with `action: release` and a tag, and confirm the run log shows the same output as steps 4 to 6.

## Validation

```bash
bash check.sh
```

It checks the start state, a release of `v2` (exit 0, public port serves v2 from green, active colour recorded), a rollback (v1 from blue), zero k6 failures across both, a release of `v3-bad` that must exit non-zero with a REFUSING message and leave users on v1, and that `history.log` has exactly two switches. About three minutes.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| After the switch `/version` still reports the old version | NGINX not reloaded, or the reload was rejected | Run `docker compose exec nginx nginx -t`; check that you reload after writing the file |
| Switch works once, not the second time | You replaced the file with a method that changes its identity while mounting a single file (not the directory) | Keep the directory mount in `compose.yaml`; write the temp file in the same directory |
| `nginx: [emerg] host not found in upstream "green:3000"` | The green container does not exist when NGINX tests | Deploy green first; the active upstream must name a running service |
| k6 reports failures at the switch | The reload was replaced by a restart, or the old colour was stopped at once | Use `nginx -s reload`; keep the old colour running |
| Smoke test passes on a bad build | Smoke checks only `/readyz` | Add a synthetic transaction: create and list an order |
| `rollback` says the previous colour is not healthy | The previous colour was recreated by a later deploy | Remember that `deploy` always overwrites the idle colour: rollback is only possible until the next deploy |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Add a keep-warm timer: after 10 minutes without rollback, stop the old colour; show what rollback needs after that.
- Make the smoke test mark its synthetic orders so they can be removed, and explain why that matters against a real database.
- Replace the upstream-file switch with a `map` variable and compare the two designs.
