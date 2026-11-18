# C11-LAB24 Green pipeline, broken production

> Lesson: [C11-L24 Troubleshooting deployments](../../lessons/L24_Troubleshooting_Deployments.md) · Tier: `local-containers` · Cost: free · About 150 minutes · Status: draft, not yet run with Docker · Broken-start lab

## Objective

The deployment environment from C11-LAB22 and C11-LAB23 has been corrupted. Every pipeline run is green, and production is wrong. Find four faults using evidence, fix each, and add a guard to the pipeline so that a replay of the fault is caught. Write an incident note with a prevention item per fault. Success: `check.sh` passes, which means every replayed fault is caught by the pipeline.

## Symptoms (all you are told)

1. After a "successful" blue-green release, `curl localhost:8080/version` still reports the old version.
2. A dashboard that holds an event stream open (`./dashboard.sh`) keeps showing the old version for minutes after a switch.
3. A canary with 100 percent errors "passed" analysis.
4. The rollback job restored a broken build.

## Environment and cost

Ubuntu 24.04, Docker Engine, Compose v2, `curl`, `python3`. Images: `python:3.12-slim`, `nginx:stable-alpine`, `registry:2`, `prom/prometheus` (default `v3.5.0`). Free. Ports 8080, 9090, 5000, 3201, 3202 on 127.0.0.1.

## Prerequisites

C11-L21 to C11-L23 and their labs; sections 1 to 8 of C11-L24.

## What you start with

`bash setup.sh` creates `~/c11-lab24` with: a stack (two colours, NGINX, Prometheus, a local registry), pipeline scripts in `pipeline/` (`publish.sh`, `release-bluegreen.sh`, `switch.sh`, `rollback.sh`, `canary-check.sh`), `tools/analyze_faulty.py` (today's analysis) and `tools/analyze.py` (the full analysis from LAB23). v1 is live on blue.

## Steps

1. Run `bash setup.sh`, then `cd ~/c11-lab24` and run `bash check.sh` once to see the starting failures (it takes minutes; you may skip this and run individual commands instead). Re-run `setup.sh` afterwards to reset.
2. **Symptom 1.** Release v2: `./pipeline/publish.sh v2 && ./pipeline/release-bluegreen.sh v2`; it prints success. Gather evidence: `curl -si localhost:8080/version | grep -i '^x-'`; `cat nginx/active.conf` (what the host file says); `docker compose exec nginx cat /etc/nginx/active.conf` (what the container sees); `docker compose exec nginx nginx -T | grep -A3 'upstream orders'`. Write down what differs and why (read `compose.yaml` volumes and how `switch.sh` writes the file). Read `switch.sh` for any command that hides a failure.
3. Fix it: mount the **directory**, include the file from `conf.d`, make `switch.sh` stop and restore the old file if `nginx -t` fails, and add a verification step to the release that asks the public port (20 fresh requests) and fails the release if any answer is not the new version.
4. **Symptom 2.** Run `./dashboard.sh &`, release a version, and watch `tail -f dashboard.log`. Look inside NGINX: `docker compose exec nginx ps` shows old workers marked "shutting down". Explain which connections keep them alive. Fix with `worker_shutdown_timeout` in `nginx/main/nginx.conf` (choose a value and justify it).
5. **Symptom 3.** Run `./pipeline/canary-check.sh v3-bad`; it exits 0. Compare `tools/analyze_faulty.py` with `tools/analyze.py`. In Prometheus (`http://127.0.0.1:9090`) run `up`, then `http_requests_total{track="canary"}` and compare the label `job` with the one the script uses. Fix: correct the label, make no data a failure, enforce a minimum sample, and use `analyze.py`. Add a test: a deliberately wrong label must fail the stage.
6. **Symptom 4.** Look at the registry: `curl -s localhost:5000/v2/orders-api/tags/list`; compare the digests behind `v1` and `stable` (`curl -sI -H 'Accept: application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json' localhost:5000/v2/orders-api/manifests/stable | grep -i digest`). Which tag points at the broken build? Fix: `publish.sh` refuses an existing tag and no longer moves `stable`; releases record `tag digest colour` in `state/releases.log`; `rollback.sh` redeploys the previous digest, never a tag.
7. Run `bash check.sh`. All lines must pass.
8. Write an incident note (template in the hints): for each fault, symptom, evidence you collected, cause, fix, and the guard that now catches it.

## Validation

```bash
bash check.sh
```

It replays: a good canary passes while a 100-percent-error canary and a no-data query fail (C); a release really changes what the router serves and the dashboard stream moves to the new version within 45 seconds (A, B); a release fails when `nginx -t` rejects the configuration and users stay on the old version (A); an existing tag cannot be overwritten, and a rollback restores the known-good version even after its tag was overwritten behind the pipeline's back (D). After `setup.sh` it must fail; after your fixes (or `solution.sh`) it must pass.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `docker compose exec nginx ...` says the service is not running | Router crashed after a bad config | `docker compose logs nginx`; restore the config; `docker compose up -d nginx` |
| Canary analysis reports no data after your fix | Prometheus has not scraped the new container yet | Wait one scrape (5 s) after the container is ready, as the script does |
| `publish.sh` refuses a tag you want | The immutable-tag guard | Publish a new tag; never overwrite |
| Pull of a digest fails | Registry restarted without its volume | Re-run `setup.sh` |

## Cleanup

```bash
bash cleanup.sh
```

## Stretch goals

- Make the release job derive the live colour from the router instead of `state/active`, and fail when they disagree.
- Add a registry garbage-collection rule and say what it would do to a rollback by digest.
- Add an alert on "release succeeded but error ratio rose within 10 minutes".
