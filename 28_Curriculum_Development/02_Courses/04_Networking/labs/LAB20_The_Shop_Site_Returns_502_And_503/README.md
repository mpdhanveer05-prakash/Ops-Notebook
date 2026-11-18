# LAB20: The Shop Site Returns 502 and 503

**Lab ID:** C04-LAB20  
**Lesson:** C04-L20 — HAProxy for layer 4 and layer 7 balancing  
**Duration:** ~90 minutes  
**Environment:** Ubuntu Server 24.04 VM (ubu1) with Docker Engine and Compose v2  
**Cost:** Free

---

## Overview

The Brewbase shop site is returning 502 and 503 errors. Your job is to deploy HAProxy in front of the orders-api replicas, diagnose the fault injections, and restore service.

This is a troubleshooting lab. The setup script starts HAProxy with a misconfigured backend, and Brewbase's fault switches (environment variables) simulate different failure modes. You will correlate HAProxy log entries and stats-page output with the status codes to identify the root cause of each fault.

---

## Prerequisites

- Completed C04-L20 (HAProxy for layer 4 and layer 7 balancing)
- `ubu1` VM with Docker Engine and Compose v2 installed
- Completed C04-LAB19 (or familiar with running the Brewbase Compose stack)
- HAProxy 2.8 installed: `sudo apt-get install -y haproxy`

---

## Lab Topology

```
Client (curl on ubu1)
        |
        | :80 HTTP
        v
  HAProxy frontend (http_frontend, mode http)
        |
        | ACL path_beg /api → api_servers
        | default_backend → static_servers
        |
  +-----+----------+
  |                |
  api_servers      static_servers
  3 × orders-api   nginx:stable-alpine
  port 3000        port 80
```

---

## Setup

1. Clone/navigate to the lab files directory:
   ```bash
   cd ~/c04-lab20
   ```

2. Run the setup script to start the Brewbase containers and HAProxy:
   ```bash
   bash setup.sh
   ```
   The setup script starts three orders-api replicas and a static NGINX container, then installs and configures HAProxy. The initial HAProxy config has a deliberate fault.

3. Verify the initial (broken) state:
   ```bash
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost/api/health
   ```
   You should see `502` or `503`.

---

## Lab Steps

### Part 1: Diagnose the Initial Fault

1. Open the HAProxy stats page:
   ```bash
   curl -s http://localhost:8404/stats | grep -E 'orders|status'
   ```
   Or browse to `http://localhost:8404` in your host browser if port forwarding is set up.

2. Read the HAProxy logs to identify which backend is failing:
   ```bash
   sudo journalctl -u haproxy --since '5 minutes ago' | tail -20
   ```
   Look for `backend orders-api/server1` lines showing the termination state code.

3. Check whether the backend containers are actually healthy:
   ```bash
   docker compose ps
   curl -s http://localhost:3001/health  # direct to replica 1
   ```

4. Compare the port in `haproxy.cfg` with the port the containers expose:
   ```bash
   grep 'server ' /etc/haproxy/haproxy.cfg
   docker compose port orders-api 3000
   ```

5. Fix the port mismatch and reload HAProxy:
   ```bash
   sudo haproxy -f /etc/haproxy/haproxy.cfg -c   # test config
   sudo systemctl reload haproxy
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost/api/health
   ```

### Part 2: Fault Injection — 503 (No Healthy Server)

6. Run the fault script to trigger the 503 scenario:
   ```bash
   bash fault.sh 503
   ```
   This sets `DROP_READINESS=true` on all orders-api replicas so their `/health` endpoint returns 404.

7. Confirm the 503 from the client, then find the evidence in the stats page:
   - Which status does the stats page show for each server?
   - Which HAProxy log termination code corresponds to "no healthy server"?

8. Fix the fault:
   ```bash
   bash fault.sh clear
   curl -s -o /dev/null -w '%{http_code}\n' http://localhost/api/health
   ```

### Part 3: Fault Injection — 504 (Gateway Timeout)

9. Run the fault script to trigger the 504 scenario:
   ```bash
   bash fault.sh 504
   ```
   This sets `INVENTORY_LATENCY_MS=12000` on the inventory-api, causing order placement to time out at HAProxy's default read timeout.

10. Send a slow order request and observe the 504:
    ```bash
    time curl -s -o /dev/null -w '%{http_code}\n' \
      -X POST http://localhost/api/orders \
      -H 'Content-Type: application/json' \
      -d '{"item":"latte","qty":1}'
    ```
    What termination code appears in the HAProxy log?

11. Fix by raising the read timeout for the `/api/orders` path only (add `timeout server 30s` to the backend), then clear the fault:
    ```bash
    bash fault.sh clear
    ```

### Part 4: Drain a Backend for Maintenance

12. Put server1 into the drain state without dropping in-flight connections:
    ```bash
    echo "set server api_servers/server1 state drain" | \
      sudo socat stdio /run/haproxy/admin.sock
    ```

13. Run the load script and observe that no new connections go to server1:
    ```bash
    for i in $(seq 1 20); do
      curl -s http://localhost/api/health | grep -o '"host":"[^"]*"'
    done
    ```

14. Restore server1:
    ```bash
    echo "set server api_servers/server1 state ready" | \
      sudo socat stdio /run/haproxy/admin.sock
    ```

---

## Validation

Run the check script to verify your work:

```bash
bash check.sh
```

The script checks:
- `PASS HAProxy stats page responds`
- `PASS /api/health returns 200`
- `PASS /api route forwards to orders-api`
- `PASS default route forwards to static files`
- `PASS health checks active on api_servers`
- `PASS TCP mode configured for PostgreSQL frontend`

---

## Write an Incident Note

For each fault you diagnosed, complete one incident note using the template in C04-L23 section 4.9:

```
Title:
Impact:
Timeline:
Evidence:
Root cause:
Fix:
Verification:
Prevention:
```

---

## Cleanup

```bash
bash cleanup.sh
```

This stops all containers, removes the Compose network, and removes the HAProxy config changes.

---

## Key Files

| File | Purpose |
|------|---------|
| `setup.sh` | Start containers and configure HAProxy with the initial fault |
| `fault.sh` | Inject a named fault (502, 503, 504, clear) |
| `check.sh` | Validate the lab state |
| `cleanup.sh` | Remove all resources |
| `/etc/haproxy/haproxy.cfg` | HAProxy configuration (you will edit this) |

---

## Hints and Solution

- Hints: [`../../../exercises/L20_hints.md`](../../../exercises/L20_hints.md)
- Reference solution: [`../../../exercises/L20_solution.md`](../../../exercises/L20_solution.md)
