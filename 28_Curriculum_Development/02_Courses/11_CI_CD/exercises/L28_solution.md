# C11-L28 Ship orders-api like production: reference solution

The full workflow and infrastructure scripts are in `labs/LAB28_Ship_Orders_API_Like_Production/`.

## Pipeline overview

```
PR push  → PR checks (lint + unit tests, < 3 min)
main     → Build (buildx + push, capture digest)
         → Security (Trivy SAST + image scan, Gitleaks, SBOM)
         → Schema (expand migration, check-migrations.sh gate)
         → Staging blue-green (deploy idle, smoke test, switch on pass)
         → [approval] Production canary (10%, Prometheus analysis 10 min)
         → Promote to 100% (update known-good.json, emit success event)
         → (on threshold exceeded) Automated rollback (read known-good.json, deploy, emit rollback event)
```

## Key implementation details

**Capturing and passing the digest:**
```yaml
- name: Push image
  id: push
  uses: docker/build-push-action@v6
  with:
    push: true
    tags: nexus.local:5000/orders-api:${{ github.sha }}
- name: Save digest
  run: echo "${{ steps.push.outputs.digest }}" > digest.txt
- uses: actions/upload-artifact@v4
  with:
    name: digest
    path: digest.txt
```

**Canary analysis script (simplified):**
```bash
#!/usr/bin/env bash
set -euo pipefail
THRESHOLD_ERROR=0.01   # 1%
THRESHOLD_P99=500      # ms
for i in $(seq 1 6); do
  sleep 100            # wait 100 s between checks (6 × 100 = 10 min)
  ERROR_RATE=$(curl -sG http://prometheus:9090/api/v1/query \
    --data-urlencode 'query=rate(http_request_errors_total{job="orders-api-canary"}[2m])/rate(http_requests_total{job="orders-api-canary"}[2m])' \
    | jq -r '.data.result[0].value[1] // "0"')
  P99=$(curl -sG http://prometheus:9090/api/v1/query \
    --data-urlencode 'query=histogram_quantile(0.99,rate(http_request_duration_seconds_bucket{job="orders-api-canary"}[2m]))*1000' \
    | jq -r '.data.result[0].value[1] // "0"')
  if (( $(echo "$ERROR_RATE > $THRESHOLD_ERROR" | bc -l) )) || \
     (( $(echo "$P99 > $THRESHOLD_P99" | bc -l) )); then
    echo "FAIL: error_rate=$ERROR_RATE p99=${P99}ms"
    exit 1
  fi
done
echo "PASS: canary analysis complete"
```

**Rollback job:**
```yaml
rollback:
  if: failure() && needs.canary.result == 'failure'
  needs: [canary]
  runs-on: [self-hosted, linux]
  steps:
    - name: Read known-good digest
      run: DIGEST=$(cat /app/known-good.json | jq -r .digest)
    - name: Deploy stable version
      run: |
        docker pull nexus.local:5000/orders-api@$DIGEST
        docker compose -f /app/docker-compose.yml up -d orders-api
    - name: Emit rollback event
      run: echo "{\"sha\":\"$DIGEST\",\"status\":\"rollback\",\"ts\":\"$(date -u +%s)\"}" >> /app/events.log
```

## Marking the lab

- The good release reaches 100% and the canary analysis shows "PASS" in the log.
- The bad release (`BAD_CONFIG_KEY` set) triggers rollback before reaching 50% canary weight; the rollback log shows the previous digest being deployed.
- `events.log` contains structured events for both runs; the DORA metrics table (from `dora-metrics.sh`) shows deployment frequency, lead time, change failure rate and MTTR from those events.
- The runbook is reviewed against the rubric: manual override, freeze, break-glass and on-call sections are all present.
