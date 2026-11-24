---
id: C22-L21
title: "Automating incident response safely"
course: C22
module: C22-M8
lesson_number: 21
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Automated incident response closes the loop between detection and mitigation — but only when implemented safely. An automation that fires without safeguards can amplify an incident instead of resolving it. This lesson teaches how to build a webhook-based alert response automation for Brewbase, with the full set of safeguards from C22-L02 (dry-run, rate limit, idempotency, circuit breaker) applied to the more complex incident response context.

## 2. Prerequisites

- C22-L09: Systematic troubleshooting under pressure
- C22-L02: Measuring and eliminating toil

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a safe automated incident response workflow with explicit safeguards
2. Implement a webhook receiver that handles Alertmanager alerts
3. Apply circuit breakers, rate limits, and dry-run mode to automated mitigations
4. Test the automation against the Brewbase failure switches

## 4. Conceptual explanation

### When to automate incident response

Automation is appropriate when:
1. **The mitigation is deterministic** — the same fix works every time for this alert
2. **The fix is reversible** — if the automation applies the wrong fix, it can be undone
3. **The risk of action is lower than the risk of delay** — waiting for a human takes 5+ minutes; the automation can respond in 30 seconds
4. **The automation has been human-tested multiple times** — the same fix applied manually ≥5 times before automating

Automation is NOT appropriate when:
- The mitigation requires judgment (what level of pod restart is needed?)
- The alert fires for multiple different root causes
- The fix is irreversible (data deletion, billing changes)

### The Brewbase re-queue automation

**Context:** The orders-api stuck-order alert fires when orders are in PENDING state for >10 minutes. The fix is always the same: re-queue the orders via the API. This is a valid automation candidate.

**Safe automation requirements:**
1. **Webhook receiver**: receives Alertmanager webhooks, verifies the alert name
2. **Alert deduplication**: if the same alert fires multiple times, do not re-queue the same orders twice
3. **Dry-run mode**: `REQUEUE_DRY_RUN=true` logs what it would do without doing it
4. **Rate limit**: maximum 10 re-queues per hour (prevents amplification during a storm)
5. **Circuit breaker**: if queue depth > 1000, the system is overloaded — do not re-queue
6. **Idempotency check**: before re-queuing an order, check if it was already re-queued in the last 15 minutes
7. **Audit log**: every action logged to a durable log (file + structured output)

### Alertmanager webhook configuration

Alertmanager can POST to a webhook URL when an alert fires:

```yaml
# alertmanager-config.yaml (addition)
receivers:
  - name: auto-remediation
    webhook_configs:
      - url: "http://alert-webhook:8080/alert"
        send_resolved: false
        http_config:
          authorization:
            credentials: "${WEBHOOK_TOKEN}"

route:
  routes:
    - match:
        alertname: BrewbaseOrdersStuck
        severity: warning
      receiver: auto-remediation
      group_wait: 2m
      group_interval: 15m
      repeat_interval: 1h
```

### The alert webhook service

```python
# alert_webhook.py — safe automated remediation for Brewbase

from flask import Flask, request, jsonify
import requests
import os
import time
import logging
import json
from datetime import datetime, timedelta
from functools import wraps

app = Flask(__name__)

logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s %(levelname)s %(message)s',
    handlers=[
        logging.FileHandler('/var/log/alert-webhook/audit.log'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

# --- Configuration ---
API_URL = os.environ.get('BREWBASE_API_URL', 'http://orders-api:3000')
WEBHOOK_TOKEN = os.environ.get('WEBHOOK_TOKEN', '')
DRY_RUN = os.environ.get('REQUEUE_DRY_RUN', 'false').lower() == 'true'
RATE_LIMIT = int(os.environ.get('REQUEUE_RATE_LIMIT', '10'))  # per hour
CIRCUIT_BREAKER_THRESHOLD = int(os.environ.get('CIRCUIT_BREAKER_QUEUE_DEPTH', '1000'))

# --- In-memory state (use Redis in production) ---
rate_limit_window = {'count': 0, 'window_start': time.time()}
idempotency_cache = {}  # order_id → timestamp of last re-queue

def check_auth(f):
    @wraps(f)
    def decorated(*args, **kwargs):
        auth = request.headers.get('Authorization', '')
        if WEBHOOK_TOKEN and auth != f'Bearer {WEBHOOK_TOKEN}':
            logger.warning(f"[AUTH] Unauthorized webhook request from {request.remote_addr}")
            return jsonify({'error': 'unauthorized'}), 401
        return f(*args, **kwargs)
    return decorated

def check_rate_limit():
    global rate_limit_window
    now = time.time()
    if now - rate_limit_window['window_start'] > 3600:
        rate_limit_window = {'count': 0, 'window_start': now}
    if rate_limit_window['count'] >= RATE_LIMIT:
        logger.warning(f"[RATE_LIMIT] Rate limit reached ({RATE_LIMIT}/hour)")
        return False
    return True

def check_circuit_breaker():
    try:
        resp = requests.get(f"{API_URL}/api/queue/depth", timeout=5)
        depth = resp.json().get('depth', 0)
        if depth > CIRCUIT_BREAKER_THRESHOLD:
            logger.warning(f"[CIRCUIT_BREAKER] Queue depth {depth} > {CIRCUIT_BREAKER_THRESHOLD}")
            return False
    except Exception as e:
        logger.error(f"[CIRCUIT_BREAKER] Could not check queue depth: {e}")
        return False  # fail safe
    return True

def is_idempotent(order_id):
    last_queued = idempotency_cache.get(order_id)
    if last_queued and time.time() - last_queued < 900:  # 15 minutes
        logger.info(f"[IDEMPOTENT] Order {order_id} already re-queued within 15 minutes")
        return False  # skip: already re-queued
    return True  # safe to re-queue

def requeue_order(order_id):
    if not is_idempotent(order_id):
        return False
    if DRY_RUN:
        logger.info(f"[DRY_RUN] Would re-queue order {order_id}")
        return True
    try:
        resp = requests.post(f"{API_URL}/api/orders/{order_id}/requeue", timeout=10)
        if resp.status_code == 200:
            idempotency_cache[order_id] = time.time()
            rate_limit_window['count'] += 1
            logger.info(f"[ACTION] Re-queued order {order_id}")
            return True
        else:
            logger.error(f"[ERROR] Failed to re-queue {order_id}: {resp.status_code}")
            return False
    except Exception as e:
        logger.error(f"[ERROR] Exception re-queuing {order_id}: {e}")
        return False

@app.route('/alert', methods=['POST'])
@check_auth
def handle_alert():
    payload = request.json
    if not payload:
        return jsonify({'error': 'no payload'}), 400

    for alert in payload.get('alerts', []):
        alert_name = alert.get('labels', {}).get('alertname', '')
        status = alert.get('status', '')

        logger.info(f"[ALERT] Received: {alert_name} status={status}")

        if alert_name != 'BrewbaseOrdersStuck' or status != 'firing':
            continue

        if not check_circuit_breaker():
            return jsonify({'message': 'circuit breaker open; no action taken'}), 200

        if not check_rate_limit():
            return jsonify({'message': 'rate limit reached; no action taken'}), 200

        # Get stuck orders and re-queue up to 5
        try:
            resp = requests.get(
                f"{API_URL}/api/orders?status=PENDING&stuck=true",
                timeout=10
            )
            stuck_orders = resp.json()[:5]
        except Exception as e:
            logger.error(f"[ERROR] Could not fetch stuck orders: {e}")
            return jsonify({'error': str(e)}), 500

        requeued = sum(1 for o in stuck_orders if requeue_order(o['id']))
        logger.info(f"[SUMMARY] Re-queued {requeued}/{len(stuck_orders)} stuck orders (dry_run={DRY_RUN})")

    return jsonify({'message': 'processed'}), 200

@app.route('/health', methods=['GET'])
def health():
    return jsonify({'status': 'ok', 'dry_run': DRY_RUN}), 200

if __name__ == '__main__':
    logger.info(f"Alert webhook starting (dry_run={DRY_RUN})")
    app.run(host='0.0.0.0', port=8080)
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROM["Prometheus\nBrewbaseOrdersStuck fires"]
    AM["Alertmanager\nwebhook receiver"]
    WEBHOOK["alert_webhook.py\n(Flask service)"]
    AUTH["Auth check\n(Bearer token)"]
    RATELIMIT["Rate limit check\n(10/hour)"]
    CB["Circuit breaker\n(queue depth < 1000)"]
    IDEMP["Idempotency check\n(not re-queued in 15 min)"]
    REQUEUE["Re-queue order\nvia orders-api"]
    LOG["Audit log\n(/var/log/alert-webhook/audit.log)"]

    PROM --> AM --> WEBHOOK --> AUTH --> RATELIMIT --> CB --> IDEMP --> REQUEUE --> LOG

    style AUTH fill:#c62828,color:#fff
    style REQUEUE fill:#34a853,color:#fff
    style LOG fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The automation that caused a cascade:** A team built an auto-remediation for a "high queue depth" alert: when queue depth exceeded 1000, the automation increased the worker pod count by 2. During a database outage, the queue depth was high because the database was down — adding more workers just caused more failed database connection attempts. The automation amplified the incident. Post-incident: circuit breaker added — if database health check fails, do not add workers.

**The dry-run week:** A team deployed their auto-remediation with `REQUEUE_DRY_RUN=true` for one week before switching to live mode. During the week, the dry-run logs showed: 23 re-queue actions would have been taken, all for valid stuck orders. Only 2 would have hit the circuit breaker (correctly). The team reviewed the logs, confirmed the automation was correct, then removed the dry-run flag. Zero incidents in the first month of live operation.

**The audit log that proved the automation worked:** During an incident, the IC suspected the auto-remediation was making things worse. The audit log showed exactly what had been re-queued, when, and in what order. The automation had re-queued 8 orders correctly in the previous hour and had triggered the circuit breaker twice (correctly avoiding action when queue depth was high). The IC cleared the automation as a cause and focused on the actual root cause.

## 7. Technical demonstration

```bash
# Deploy alert_webhook as a Kubernetes Deployment

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: alert-webhook
  namespace: monitoring
spec:
  replicas: 1
  selector:
    matchLabels: {app: alert-webhook}
  template:
    metadata:
      labels: {app: alert-webhook}
    spec:
      containers:
        - name: alert-webhook
          image: python:3.11-slim
          command: ["python", "/app/alert_webhook.py"]
          env:
            - name: BREWBASE_API_URL
              value: "http://orders-api.brewbase-production.svc:3000"
            - name: REQUEUE_DRY_RUN
              value: "true"   # start in dry-run mode
            - name: REQUEUE_RATE_LIMIT
              value: "10"
            - name: WEBHOOK_TOKEN
              valueFrom:
                secretKeyRef:
                  name: webhook-token
                  key: token
          volumeMounts:
            - name: app-code
              mountPath: /app
            - name: audit-log
              mountPath: /var/log/alert-webhook
      volumes:
        - name: app-code
          configMap:
            name: alert-webhook-code
        - name: audit-log
          emptyDir: {}
EOF

# Test the webhook manually
curl -X POST http://localhost:8080/alert \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer ${WEBHOOK_TOKEN}" \
  -d '{
    "alerts": [{
      "labels": {
        "alertname": "BrewbaseOrdersStuck",
        "severity": "warning"
      },
      "status": "firing"
    }]
  }'
# Expected response (dry-run mode):
# {"message": "processed"}
# Logs: "[DRY_RUN] Would re-queue order <id>"

# Check the audit log
kubectl logs -n monitoring deployment/alert-webhook
```

## 8. Hands-on lab

See [labs/LAB21_auto_remediation/README.md](../labs/LAB21_auto_remediation/README.md).

**Goal:** Deploy the alert-webhook service, configure Alertmanager to route BrewbaseOrdersStuck alerts to it, and test: (1) normal operation (re-queue in dry-run), (2) rate limit enforcement (send 15 alerts in 10 minutes), (3) circuit breaker triggering (set queue depth > 1000).

**Success criteria:**
- Alertmanager successfully routes to the webhook (confirmed in Alertmanager UI)
- Dry-run log shows orders that would be re-queued
- Rate limit enforced (after 10 re-queues, subsequent alerts log "rate limit reached")
- Circuit breaker active (when queue depth > 1000, automation does not re-queue)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No auth on the webhook endpoint | Any process that can reach the service can trigger remediations | Require a Bearer token; validate in the handler |
| In-memory rate limit counter | Counter resets on pod restart; automation runs unconstrained post-restart | Use Redis or a file-backed counter for the rate limit |
| Automation fires on `resolved` alerts | Re-queues orders that are already processing (resolved = problem over) | Filter: only process `status: "firing"` alerts |

## 10. Best practices

1. **Deploy in dry-run mode for ≥1 week before going live** — validate the automation's decisions against human judgment before it acts.
2. **Log every decision** — both "would have acted" (dry-run) and "acted" logs are equally valuable; the audit log is the forensic record.
3. **Alert on automation failure** — if the webhook service is down or erroring, the team must know; add a health check monitor.
4. **Review automation actions monthly** — the audit log should be reviewed regularly; unexpected actions indicate a gap in the circuit breaker or rate limit logic.
5. **Treat automation as a Level 4 on the automation ladder** — it must pass through Level 2 (manual script) and Level 3 (self-service) before becoming autonomous.

## 11. Knowledge check

1. A circuit breaker in auto-remediation prevents:
   a) The webhook service from crashing under high load
   b) The automation from taking action when the system is already in a failure state (high queue depth, database down) — which could amplify the incident instead of resolving it
   c) Multiple webhook instances from running simultaneously
   d) Alertmanager from routing duplicate alerts

2. Idempotency in an auto-remediation check means:
   a) The automation runs at a fixed interval, regardless of alert firing
   b) Before acting on an alert, the automation checks if the same action was taken recently — preventing double-remediation if the same alert fires multiple times
   c) The automation applies the fix exactly once and never again
   d) The automation uses a fixed rate limit window

3. The dry-run week before going live with auto-remediation is valuable because:
   a) Kubernetes requires a dry-run mode for all automation
   b) The dry-run logs show what the automation would have done, allowing the team to validate it matches the intended behaviour before it takes real actions
   c) Alertmanager does not support live webhooks in staging environments
   d) Rate limits are only enforced in dry-run mode

4. Auto-remediation is NOT appropriate when:
   a) The alert fires frequently and the fix is always the same
   b) The mitigation requires judgment (the right action depends on context), or the fix is irreversible — in these cases, human review is required
   c) The service is running in Kubernetes
   d) The fix takes more than 30 seconds

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the alert-webhook to handle a second alert: `BrewbaseHighDBPoolUtilisation` (fires when DB pool utilisation > 80%). The mitigation: restart the orders-api deployment (a rolling restart clears stale connections). Requirements: (a) the restart must be idempotent (don't restart if a restart happened in the last 10 minutes), (b) the circuit breaker must check that the deployment is not currently in a rolling update, (c) the rate limit must be separate from the re-queue rate limit (maximum 2 restarts per hour). Write the handler function.
2. The rate limit counter in `alert_webhook.py` is stored in memory and resets on pod restart. Redesign it to use a file-based counter: (a) store `{count, window_start}` as JSON in `/var/lib/alert-webhook/rate_limit.json`, (b) lock the file before read-modify-write (use `fcntl.flock`), (c) handle the case where the file does not exist (first run). Include a unit test that simulates a pod restart and verifies the counter persists.
3. Research how GitOps tools (ArgoCD, Flux) can be combined with auto-remediation to implement automated incident response that is audited through Git history. How would a "self-healing" ArgoCD Application work? What are the risks compared to the webhook approach in this lesson?

## 13. Lesson summary

Safe automated incident response requires the same safeguards as any Level 4 automation: auth, dry-run mode, rate limiting, idempotency, circuit breaker, and audit log. The webhook pattern — Alertmanager → Flask webhook service → orders-api mitigation — is the standard integration point for auto-remediation in Kubernetes. Deploy in dry-run mode first, review the logs, then enable live mode. The circuit breaker is the most critical safeguard: an automation that acts during a cascade amplifies the incident. The audit log is the forensic record that proves what the automation did and when — it is not optional.

## 14. Further learning

- [Alertmanager webhook integration](https://prometheus.io/docs/alerting/latest/configuration/#webhook_config) — official documentation
- [Auto-remediation patterns](https://sre.google/workbook/eliminating-toil/) — SRE workbook section
- [The automation that deleted production](https://cloudirregular.substack.com/) — case study of automation without safeguards
