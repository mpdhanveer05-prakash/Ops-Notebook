---
id: C21-L02
title: "OWASP Top 10:2025 and API risks on a live target"
course: C21
module: C21-M1
lesson_number: 2
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Understanding attacks is a prerequisite for designing defences. This lesson walks through the OWASP Top 10:2025 and the OWASP API Security Top 10, then moves to a live target: OWASP Juice Shop and a deliberately vulnerable Brewbase build, exploited with ZAP as an intercepting proxy. Finding a vulnerability in a controlled environment and writing a finding report is the fastest way to understand why a control is worth the friction it adds.

## 2. Prerequisites

- C21-L01: Secure delivery as an engineering system
- C04-L14: HTTP and application-layer protocols

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain each OWASP Top 10:2025 category with a Brewbase-shaped example
2. Exploit broken access control, injection and misconfiguration flaws in a local vulnerable application
3. Relate OWASP API Security Top 10 risks to the Brewbase orders and inventory APIs
4. Select the control most likely to catch each risk

## 4. Conceptual explanation

### OWASP Top 10:2025

| Rank | Category | Key change from 2021 | Brewbase example |
|---|---|---|---|
| A01 | Broken Access Control | Still #1; IDOR is the dominant pattern | Orders-api returns any order by ID with no ownership check |
| A02 | Cryptographic Failures | Sensitive data exposure | Database password stored in environment variable; cleartext HTTP |
| A03 | Injection | SQL, NoSQL, Command | String-concatenated SQL in the orders repository layer |
| A04 | Insecure Design | Design-level flaws | No rate limiting on login; no account lockout |
| A05 | Security Misconfiguration | Still common | Debug endpoint `/admin/debug` enabled in production |
| A06 | Vulnerable and Outdated Components | Previously A09 | Transitive dependency with critical CVE |
| A07 | Identification and Authentication Failures | Previously A07 | Weak JWT signing (HS256 with shared secret) |
| A08 | Software and Data Integrity Failures | Previously A08; includes supply chain | Unsigned container images; no Terraform state lock |
| A09 | Security Logging and Monitoring Failures | Previously A10 | No log for failed authentication attempts |
| A10 | Exceptional Conditions | **NEW in 2025** | Unhandled exceptions leak stack traces; server-side request forgery |

**New in 2025 vs 2021:**
- A03 now explicitly includes **supply chain failures** (dependency confusion, typosquatting) alongside traditional injection
- A10 "Exceptional Conditions" is new, combining server-side request forgery and unhandled exceptions that expose internals

### OWASP API Security Top 10

Brewbase's orders and inventory APIs are vulnerable to:

| Rank | Risk | Brewbase API example |
|---|---|---|
| API1 | Broken Object-Level Authorization (BOLA) | `GET /api/orders/{id}` returns any order; no caller ownership check |
| API2 | Broken Authentication | Long-lived API tokens; no rotation policy |
| API3 | Broken Object Property Level Authorization (BOPLA) | `PATCH /api/orders/{id}` accepts `status: "shipped"` from unauthenticated callers |
| API4 | Unrestricted Resource Consumption | `GET /api/orders/search?limit=100000` — no server-side pagination limit |
| API5 | Broken Function Level Authorization | `DELETE /api/orders/all` accessible with user tokens |
| API6 | Unrestricted Access to Sensitive Business Flows | Infinite loop on `POST /api/checkout` with the same discount code |
| API7 | Server-Side Request Forgery | Webhook URL accepts `http://169.254.169.254/latest/meta-data/` |
| API8 | Security Misconfiguration | CORS policy allows any origin (`*`) on authenticated endpoints |
| API9 | Improper Inventory Management | Undocumented `v0` API still in production alongside `v1` |
| API10 | Unsafe Consumption of APIs | Brewbase trusts a third-party stock API response without validation |

### ZAP (by Checkmarx) as a proxy

ZAP (formerly OWASP ZAP, renamed after Checkmarx donation) is an open-source intercepting proxy and scanner. As a proxy, every request from the browser passes through ZAP before reaching the server — allowing interception, modification and replay. The Docker image is `ghcr.io/zaproxy/zaproxy:stable`.

**Using ZAP as an intercepting proxy:**
1. Start ZAP in proxy mode (port 8080)
2. Configure the browser/curl to use `localhost:8080` as HTTP proxy
3. Browse the application to seed ZAP's site tree
4. Use the "Active Scan" for automated vulnerability probing
5. Use the "Break" panel to manually modify requests

### Which risks tools can and cannot find

| Risk category | SAST can find | DAST can find | Code review can find |
|---|---|---|---|
| Injection | Yes (taint analysis) | Yes (active probing) | Yes |
| Broken access control (BOLA) | Partial (missing checks) | Yes (unauthenticated requests) | Yes |
| Cryptographic failures | Partial (hardcoded keys) | No | Yes |
| Security misconfiguration | Yes (IaC scanning) | Yes (headers, error pages) | Partial |
| Supply chain | No | No | No — SCA required |

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant BROWSER as Browser (proxied)
    participant ZAP as ZAP proxy\n(localhost:8080)
    participant APP as Vulnerable Brewbase\n(localhost:3000)

    BROWSER->>ZAP: GET /api/orders/42
    ZAP->>ZAP: Log request
    ZAP->>APP: GET /api/orders/42
    APP->>ZAP: 200 {"order": {...}, "user": "other-user"}
    ZAP->>BROWSER: 200 (BOLA finding logged)

    Note over ZAP: Break panel intercept
    BROWSER->>ZAP: POST /api/login {"user":"a","pass":"a' OR '1'='1"}
    ZAP->>ZAP: Modify request / replay
    ZAP->>APP: POST /api/login (SQL injection attempt)
    APP->>ZAP: 200 {"token":"..."}  ← injection successful
    ZAP->>BROWSER: 200
```

## 6. Real-world engineering examples

**The BOLA that exposed 2.3 million orders:** An e-commerce API returned complete order details at `/api/v1/orders/{id}` with sequential integer IDs. A researcher discovered that incrementing the order ID returned any customer's order — name, address, items, payment last four. No authentication check on order ownership. The company had SAST in their pipeline but it did not check for missing authorization at the controller level. The fix: ownership check in the order service (`WHERE order_id = ? AND user_id = ?`). Post-incident: DAST with authenticated scanning was added to catch BOLA patterns.

**The debug endpoint that reached production:** A Brewbase-equivalent deployment had a `/admin/debug` endpoint that returned the application's environment variables, including the database connection string. The endpoint existed in the `development` profile but was included by default in production via a misconfigured feature flag. No scanner caught it because the endpoint was not in the OpenAPI spec. The fix: explicit endpoint allowlisting in the router (not denylist); `/admin/*` requires an IP restriction.

**The API rate limit that was never there:** An inventory API accepted `GET /api/items/search?query=*` with no server-side limit. An automated scraper issued 50,000 requests per hour and extracted the full product catalog. The fix: server-side `max_limit=100` with a 429 response, plus API key rate limiting at the gateway.

## 7. Technical demonstration

```bash
# Start the lab environment
docker compose -f labs/LAB02_owasp/docker-compose.yml up -d

# Services:
# - Juice Shop:    http://localhost:3001 (OWASP Juice Shop)
# - Vuln Brewbase: http://localhost:3000 (vulnerable Brewbase build)
# - ZAP:          http://localhost:8080 (proxy); http://localhost:8090 (ZAP UI)

# --- Exploit 1: BOLA (API1) ---
# Browse to http://localhost:3000 and log in as a normal user
# Use ZAP as proxy: set HTTP proxy to localhost:8080

# Place an order and note your order ID (e.g., 42)
# Then try to access another user's order:
curl -s -x http://localhost:8080 \
  -H "Authorization: Bearer $MY_TOKEN" \
  http://localhost:3000/api/orders/1  # order placed by a different user
# → Should return 403; actually returns order details → BOLA

# --- Exploit 2: SQL injection (A03) ---
# ZAP active scan or manual test:
curl -s -x http://localhost:8080 \
  -X POST http://localhost:3000/api/login \
  -H "Content-Type: application/json" \
  -d '{"email": "a'\''OR'\''1'\''='\''1'\''--@test.com", "password": "x"}'
# → Should return 401; injection bypasses auth → 200

# --- Exploit 3: Misconfiguration (A05) ---
# Check for debug endpoint and verbose errors
curl -s http://localhost:3000/admin/debug
# → Should return 403 or 404; actually returns env vars

curl -s http://localhost:3000/api/orders/INVALID
# → Should return generic 400; actually returns stack trace

# --- Write a finding report for each ---
cat > findings/finding_01_bola.md << 'EOF'
# Finding: BOLA in /api/orders/{id}

**Category:** OWASP API1 / OWASP A01 Broken Access Control
**Severity:** Critical
**Evidence:**
  - Request: GET /api/orders/1 with token for user alice
  - Response: HTTP 200 with order data belonging to user bob

**Root cause:** No ownership check in OrderController.getById()

**Proposed control:** Add WHERE clause user_id = current_user_id
  to all order queries; test with C21-LAB07 DAST authentication check
EOF
```

## 8. Hands-on lab

See [labs/LAB02_owasp/README.md](../labs/LAB02_owasp/README.md).

**Goal:** Run OWASP Juice Shop and the vulnerable Brewbase build with Compose. Use ZAP as an intercepting proxy to find and exploit one access-control flaw (BOLA), one injection (SQL), and one misconfiguration (debug endpoint or verbose error). Write a one-page finding report for each with the OWASP category and a proposed control.

**Success criteria:**
- Three reproducible findings with request and response evidence
- Each finding mapped to an OWASP Top 10:2025 category
- Each finding includes a proposed control with the control type (design, code review, SAST, DAST, or configuration)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| ZAP proxy not configured | Requests bypass ZAP; no site tree built | Set `HTTP_PROXY=http://localhost:8080` before curl; configure browser proxy |
| Active scan on wrong target | Juice Shop findings reported; Brewbase not tested | Select Brewbase URL in ZAP site tree before active scan |
| BOLA test with own order ID | Returns 200 — appears correct | Use an order ID from a different user (use a second account) |
| Finding report missing evidence | Vague description cannot be reproduced | Include complete HTTP request and response (headers + body) |

## 10. Best practices

1. **Never scan systems you do not own** — the lab runs locally; active scanning against production systems without written authorization is illegal in most jurisdictions.
2. **Write finding reports immediately** — details fade; write the request, response and reproduction steps while the exploit is in front of you.
3. **Link each finding to a control** — a vulnerability report without a recommended fix is a problem report, not an action item.
4. **Test fixes, not just findings** — after applying the fix, re-run the exploit and confirm it returns 403 or 400 as expected.
5. **Check for BOLA in every resource endpoint** — every endpoint that takes a resource ID (`/orders/{id}`, `/users/{id}`, `/invoices/{id}`) is a BOLA candidate; test all of them.

## 11. Knowledge check

1. OWASP A10 "Exceptional Conditions" is new in the 2025 list. It covers:
   a) Broken access control via integer overflow
   b) Server-side request forgery and unhandled exceptions that leak internals
   c) Exceptions in dependency libraries only
   d) Authentication failures under exceptional load conditions

2. BOLA (Broken Object-Level Authorization) in a REST API means:
   a) Objects returned by the API are incorrectly serialised
   b) An API endpoint returns a resource to any authenticated caller without checking ownership
   c) Object validation fails under concurrent access
   d) Authorization headers are not included in API responses

3. ZAP used as an intercepting proxy allows you to:
   a) Automatically fix vulnerabilities in the application code
   b) Intercept, inspect and modify HTTP requests between the browser and server
   c) Scan only the API endpoints listed in the OpenAPI specification
   d) Replace SAST by analysing application bytecode at runtime

4. The control most likely to catch BOLA (API1) in the Brewbase orders API is:
   a) SAST — finding missing authorization in the controller
   b) DAST — authenticated scanning that sends requests as one user for another user's resources
   c) SCA — scanning for libraries with known authorization vulnerabilities
   d) IaC scanning — checking Kubernetes RBAC policies

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the OWASP ASVS (Application Security Verification Standard), find the verification requirements for BOLA/IDOR in Section V4 (Access Control). List at least three testable requirements and map them to the Brewbase orders API.
2. Research the OWASP API Security Top 10 "API7 Server-Side Request Forgery." Write a Brewbase scenario where the webhook delivery feature could be exploited for SSRF, and describe the cloud metadata URL that would be targeted on AWS.
3. Write a ZAP Automation Framework YAML plan that (a) starts ZAP in daemon mode, (b) configures an authentication context for the Brewbase login endpoint, (c) runs a passive scan and (d) generates an HTML report. Refer to the ZAP Automation Framework documentation for the YAML structure.

## 13. Lesson summary

The OWASP Top 10:2025 adds supply chain failures to A03 injection and introduces A10 Exceptional Conditions (SSRF and unhandled exceptions). BOLA (Broken Object-Level Authorization) is the dominant API security risk — every resource endpoint with an ID is a candidate. ZAP as an intercepting proxy allows manual exploit reproduction and authenticated automated scanning. Different risk categories require different controls: injection needs SAST and DAST; supply chain needs SCA; misconfiguration needs IaC scanning and DAST. Write finding reports with complete evidence (request, response, reproduction steps) and a proposed control.

## 14. Further learning

- [OWASP Top 10:2025](https://owasp.org/www-project-top-ten/) — full category descriptions and prevention checklists
- [OWASP API Security Top 10](https://owasp.org/www-project-api-security/) — API-specific risks
- [ZAP by Checkmarx documentation](https://www.zaproxy.org/docs/) — proxy setup, automation framework
- [OWASP ASVS](https://owasp.org/www-project-application-security-verification-standard/) — verification requirements for each risk category
- [PortSwigger Web Security Academy](https://portswigger.net/web-security) — interactive labs for each OWASP category
