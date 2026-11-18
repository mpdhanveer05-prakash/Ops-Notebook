# LAB12 — A deploy-event webhook service with metrics

**Course:** C08 — Go for Infrastructure Engineering  
**Lesson:** C08-L12 HTTP services, webhooks and metrics  
**Tier:** local | **Automation:** manual | **Duration:** ~90 min

## Goal

Build a Go HTTP service that:
1. Receives signed `POST /webhooks/deploy` payloads from the Brewbase CI system
2. Stores events in memory and serves them at `GET /events`
3. Exposes `GET /healthz` (liveness) and `GET /readyz` (readiness)
4. Exposes Prometheus metrics at `GET /metrics`
5. Shuts down gracefully on SIGTERM, completing in-flight requests

## Provided files

- `cmd/loadtest/main.go` — sends 10 req/s continuously
- `cmd/webhook-sender/main.go` — sends a signed POST every 2 seconds
- `testdata/secret.txt` — the HMAC secret (32 bytes, hex-encoded)

## Steps

```bash
# 1. Build and start the service
go build -o ./bin/webhook-service ./cmd/webhook-service
./bin/webhook-service --addr :8080 --secret $(cat testdata/secret.txt)

# 2. In another terminal, start the load test
go run ./cmd/loadtest --target http://localhost:8080 --rps 10 &

# 3. In another terminal, start sending webhooks
go run ./cmd/webhook-sender --target http://localhost:8080 --secret $(cat testdata/secret.txt) &

# 4. Send SIGTERM and observe
kill -TERM $(pgrep webhook-service)
# loadtest should report 0 errors
```

## Verification

```bash
# Health endpoints
curl -s http://localhost:8080/healthz   # 200 {"status":"ok"}
curl -s http://localhost:8080/readyz    # 200 {"status":"ready"}

# Trigger readiness failure (set env var the service checks)
MOCK_DEPENDENCY_DOWN=1 ./bin/webhook-service &
curl -s http://localhost:8080/readyz    # 503 {"status":"not ready","reason":"dependency down"}

# Metrics
curl -s http://localhost:8080/metrics | grep http_requests_total

# Invalid signature
curl -s -o /dev/null -w "%{http_code}" -X POST http://localhost:8080/webhooks/deploy \
  -H "X-Hub-Signature-256: sha256=bad" -d '{}'
# Should return 403
```

## Success criteria

- [ ] Zero failed requests in loadtest during SIGTERM (check loadtest output)
- [ ] `/readyz` returns 503 when `MOCK_DEPENDENCY_DOWN=1`
- [ ] `/metrics` includes `http_requests_total` and `http_request_duration_seconds`
- [ ] Invalid HMAC signature returns 403
- [ ] `go test -race ./...` passes

## Hints

See `exercises/L12_hints.md` in the lessons directory.
