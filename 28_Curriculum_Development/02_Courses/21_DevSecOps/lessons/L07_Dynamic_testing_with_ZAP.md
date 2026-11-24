---
id: C21-L07
title: "Dynamic testing with ZAP"
course: C21
module: C21-M2
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

SAST finds vulnerabilities in code at rest. DAST (Dynamic Application Security Testing) finds vulnerabilities in a running application by sending real HTTP requests and observing responses — finding issues that only appear at runtime: authentication bypasses, CORS misconfigurations, response-disclosure headers, and injection flaws that require precise input sequences. ZAP (by Checkmarx) is the standard open-source DAST tool. This lesson configures authenticated scanning of the Brewbase orders API using the ZAP Automation Framework and runs it in CI against an ephemeral environment.

## 2. Prerequisites

- C21-L02: OWASP Top 10:2025 and API risks on a live target
- C21-L05: Static analysis with Semgrep CE and Opengrep

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Run ZAP baseline, full and API scans against a running Brewbase environment from a container
2. Configure authenticated scanning and an OpenAPI-driven scan of the orders API
3. Define a ZAP Automation Framework plan with rule thresholds and run it in CI
4. Explain what DAST finds that SAST misses and the risks of active scanning

## 4. Conceptual explanation

### ZAP by Checkmarx

OWASP ZAP was renamed to **ZAP by Checkmarx** when Checkmarx took over maintenance in 2023. The Docker image is `ghcr.io/zaproxy/zaproxy:stable`. The project remains open-source and free; the rename is cosmetic.

### ZAP scan modes

| Mode | What it does | Use case |
|---|---|---|
| **Baseline scan** | Passive rules only; no active probing | Low-risk check on production; no side effects |
| **Full scan** | Passive + active rules (spidering + all attacks) | Thorough testing on staging; may cause side effects |
| **API scan** | OpenAPI/Swagger driven; active scan of API endpoints | REST API testing without browser spidering |

**Active scanning** sends crafted attack payloads (SQL injection strings, XSS probes, path traversal) to the target application. Never run an active scan against a system you do not own or a production environment without explicit authorization.

### ZAP Automation Framework

The Automation Framework (AF) replaces the older `zap-baseline.py` / `zap-full-scan.py` scripts with a YAML-based plan that is version-controlled and composable:

```yaml
---
env:
  contexts:
    - name: brewbase
      urls:
        - http://localhost:3000
      authentication:
        method: json
        parameters:
          loginPageUrl: http://localhost:3000/api/auth/login
          loginRequestData: '{"email":"{{EMAIL}}","password":"{{PASSWORD}}"}'
          loginPageRequest: POST http://localhost:3000/api/auth/login
        verification:
          method: response
          loggedInRegex: '"token":'
          loggedOutRegex: '"error":'

jobs:
  - type: openapi
    parameters:
      apiFile: http://localhost:3000/api/openapi.json
      context: brewbase
  - type: activeScan
    parameters:
      context: brewbase
      scanPolicyName: Default Policy
  - type: report
    parameters:
      reportFile: zap-report.html
      reportTitle: Brewbase API Scan
      template: traditional-html
```

### Authentication in DAST

Authenticated scanning finds vulnerabilities that require a valid session:
- BOLA (accessing another user's resources)
- Broken function-level authorization (calling admin endpoints with a user token)
- Business logic flaws (discount code abuse, quantity manipulation)

**Authentication methods in ZAP:**
- **Form-based**: submit a login form; ZAP maintains the session cookie
- **JSON body**: POST a JSON login payload; use the returned token in `Authorization` header
- **HTTP Basic**: add header to all requests

### OpenAPI import

ZAP can import an OpenAPI (Swagger) or GraphQL schema to build its attack surface automatically — no need to spider the application. This is the preferred method for API scanning.

```bash
# From container: import OpenAPI and scan
docker run --rm \
  -v $(pwd)/reports:/zap/reports \
  ghcr.io/zaproxy/zaproxy:stable \
  zap.sh -daemon -port 8090 -config api.disablekey=true \
  -openapi http://localhost:3000/api/openapi.json \
  -t http://localhost:3000
```

### What DAST finds that SAST misses

| Vulnerability type | SAST | DAST |
|---|---|---|
| SQL injection (simple) | Yes | Yes |
| BOLA / IDOR | Partial | Yes (authenticated) |
| CORS misconfiguration | No | Yes |
| Security headers missing | No | Yes |
| Session management flaws | No | Yes |
| Rate limiting absence | No | Yes |
| Supply chain (SCA) | No | No — SCA required |

## 5. Architecture and working principles

```mermaid
graph TD
    subgraph "CI pipeline"
        COMPOSE[Start Brewbase\nwith docker compose]
        ZAP[ZAP container\nghcr.io/zaproxy/zaproxy]
        PLAN[Automation Framework\nplan.yml]
        REPORT[HTML + SARIF report]
    end

    COMPOSE -->|service ready| ZAP
    PLAN -->|configure scan| ZAP
    ZAP -->|GET /api/openapi.json| COMPOSE
    ZAP -->|POST /api/auth/login| COMPOSE
    ZAP -->|authenticated attack requests| COMPOSE
    ZAP --> REPORT
    REPORT -->|SARIF upload| DASHBOARD[Code scanning\ndashboard]

    style ZAP fill:#e53935,color:#fff
    style PLAN fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The CORS misconfiguration that ZAP found in 2 minutes:** A team ran SAST and SCA on their API for 6 months before adding DAST. The first ZAP baseline scan found that `Access-Control-Allow-Origin: *` was set on authenticated endpoints — meaning any website could make cross-origin requests with the user's credentials. SAST had not detected this because it is a header configuration, not a code pattern. Fix: `Access-Control-Allow-Origin` restricted to `https://app.brewbase.example.com`.

**The active scan that took down staging:** A team ran `zap-full-scan.py` against their staging environment. The active scan's SQL injection probes caused 3,000 database error log entries and crashed the staging Postgres instance due to a WAL overflow bug triggered by error-path queries. Post-incident: active scans now run against a dedicated DAST environment that is rebuilt from scratch after each scan; staging is never targeted by active scans.

**The authenticated scan that found 6 BOLA instances:** A team's unauthenticated ZAP scan reported "no findings" on the orders API (all endpoints returned 401). After configuring authentication, the full scan found 6 BOLA instances — endpoints that returned data for any user when authenticated as a different user. The unauthenticated scan had been running in CI for 3 months giving a false sense of security. Post-incident: "authenticated context required" added as a mandatory check in the security pipeline review.

## 7. Technical demonstration

```yaml
# zap/plan.yml — ZAP Automation Framework plan
---
env:
  contexts:
    - name: brewbase-orders
      urls:
        - http://localhost:3000
      authentication:
        method: json
        parameters:
          loginPageUrl: http://localhost:3000/api/auth/login
          loginRequestData: '{"email":"testuser@brewbase.local","password":"testpass123"}'
        verification:
          method: response
          loggedInRegex: '"token":"[A-Za-z0-9._-]+'
          loggedOutRegex: '"error":"Unauthorized"'
      sessionManagement:
        method: httpAuthSessionManagement
  vars:
    EMAIL: testuser@brewbase.local
    PASSWORD: testpass123

jobs:
  - type: openapi
    name: Import OpenAPI spec
    parameters:
      apiFile: http://localhost:3000/api/docs/openapi.json
      context: brewbase-orders

  - type: passiveScan-wait
    name: Wait for passive scan
    parameters:
      maxDuration: 60

  - type: activeScan
    name: Active scan
    parameters:
      context: brewbase-orders
      policy: API-Minimal-Scan-Policy

  - type: report
    name: HTML report
    parameters:
      reportFile: /zap/reports/zap-report.html
      template: traditional-html
      reportTitle: Brewbase Orders API DAST

  - type: outputSummary
    name: Summary with rule thresholds
    parameters:
      outputFileName: /zap/reports/zap-summary.json
      format: json
      ruleThresholds:
        - ruleId: 40018  # SQL injection
          threshold: ERROR
        - ruleId: 10038  # Content-Security-Policy header missing
          threshold: WARN
        - ruleId: 10021  # CORS wildcard origin
          threshold: ERROR
```

```bash
# CI pipeline step (GitHub Actions / Forgejo)
# .github/workflows/dast.yml
# steps:
#   - name: Start Brewbase
#     run: docker compose up -d
#   - name: Wait for readiness
#     run: until curl -s http://localhost:3000/health; do sleep 2; done
#   - name: Run ZAP DAST
#     run: |
#       docker run --rm \
#         --network host \
#         -v ${{ github.workspace }}/zap:/zap/wrk \
#         -v ${{ github.workspace }}/reports:/zap/reports \
#         ghcr.io/zaproxy/zaproxy:stable \
#         zap.sh -cmd -autorun /zap/wrk/plan.yml
#   - name: Upload SARIF
#     uses: github/codeql-action/upload-sarif@v3
#     with:
#       sarif_file: reports/zap-report.sarif

# Check exit code — ZAP exits non-zero if ERROR threshold breached
docker run --rm \
  --network host \
  -v $(pwd)/zap:/zap/wrk \
  -v $(pwd)/reports:/zap/reports \
  ghcr.io/zaproxy/zaproxy:stable \
  zap.sh -cmd -autorun /zap/wrk/plan.yml
echo "ZAP exit code: $?"
# 0 = no findings at ERROR threshold
# 2 = WARN findings found
# 3 = ERROR findings found (pipeline should fail)
```

## 8. Hands-on lab

See [labs/LAB07_dast/README.md](../labs/LAB07_dast/README.md).

**Goal:** Start Brewbase with Compose inside the pipeline, run a ZAP Automation Framework plan that authenticates, imports the orders-api OpenAPI document and actively scans it, fail the job on high-risk alerts, generate HTML and SARIF reports.

**Success criteria:**
- ZAP automation plan in YAML, committed to the repository
- Plan successfully authenticates and scans the orders API
- SARIF report uploaded to code scanning
- Seeded IDOR flaw detected and reported; pipeline fails
- Pipeline passes after the IDOR fix is applied

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Unauthenticated scan | ZAP reports "0 findings" on all authenticated endpoints | Configure authentication context; verify with `loggedInRegex` |
| Wrong target URL | ZAP scans the wrong host or port | Use `--network host` in Docker; verify URL with `curl` before ZAP starts |
| Active scan on production | Side effects, data corruption, outage | DAST must only target environments you own and have authorization to test |
| ZAP exit code ignored | Pipeline always passes | Check ZAP exit code (3 = error findings); `exit $?` or equivalent |

## 10. Best practices

1. **Never run active scans against production** — active scanning sends attack payloads; use a dedicated DAST environment rebuilt per scan.
2. **Configure authentication before scanning** — an unauthenticated DAST scan misses all authenticated vulnerabilities; authenticated scanning is mandatory for meaningful results.
3. **Import the OpenAPI spec for API scanning** — schema-driven scanning covers all endpoints; spidering misses endpoints that are not linked in the UI.
4. **Set rule thresholds explicitly** — distinguish which findings fail the pipeline (SQL injection: ERROR) from which are warnings (missing CSP header: WARN).
5. **Run DAST on ephemeral environments** — a dedicated per-PR environment prevents active scan side effects from affecting shared staging.

## 11. Knowledge check

1. ZAP's "baseline scan" differs from a "full scan" in that:
   a) Baseline scan uses passive rules only (no attack payloads); full scan includes active probing with attack payloads
   b) Baseline scan runs only on the first deploy; full scan runs on every PR
   c) Baseline scan tests only SQL injection; full scan tests all OWASP categories
   d) Baseline scan is faster but requires a ZAP API key; full scan is free

2. For ZAP to find BOLA (Broken Object-Level Authorization) vulnerabilities, the scan must:
   a) Use TLS; BOLA only occurs on HTTPS connections
   b) Be configured with an authenticated session so it can test cross-user access
   c) Import the OpenAPI spec; BOLA is not found by spidering
   d) Run in baseline mode; active scans cannot detect BOLA

3. The ZAP Automation Framework YAML plan is preferred over `zap-full-scan.py` because:
   a) It is faster than the Python script
   b) It is version-controlled YAML that is composable, configurable per project, and supports all ZAP features
   c) The Python script was removed in ZAP 2.14
   d) YAML plans support multi-threaded scanning; Python scripts are single-threaded

4. When a ZAP active scan exits with code 3, it means:
   a) ZAP encountered a network timeout and could not complete the scan
   b) At least one finding matched a rule configured with the ERROR threshold
   c) The OpenAPI import failed
   d) Authentication failed and ZAP scanned as unauthenticated

**Answers:** 1-a, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a ZAP Automation Framework YAML plan that (a) starts ZAP in daemon mode, (b) imports the Brewbase orders-api OpenAPI schema, (c) authenticates with username/password, (d) runs a full active scan, (e) generates an HTML and SARIF report, (f) fails on any "HIGH" or "CRITICAL" risk findings.
2. Research the OWASP ZAP add-on "Ajax Spider." When would you use the Ajax Spider instead of the standard spider for a Brewbase application? What technologies trigger the need for Ajax Spider?
3. Compare ZAP DAST findings with Semgrep SAST findings for SQL injection in Brewbase. For the same SQL injection vulnerability: does SAST or DAST find it first? What evidence does each produce? What would a developer need to fix it?

## 13. Lesson summary

ZAP (by Checkmarx) provides baseline, full, and API scan modes for dynamic application security testing. The Automation Framework replaces ad-hoc scripts with version-controlled YAML plans. Authenticated scanning is required to find BOLA, function-level authorization failures, and business logic flaws. Import the OpenAPI spec for comprehensive API scanning. Never run active scans against production. DAST finds CORS misconfigurations, security header problems, and authenticated flaws that SAST cannot see. Set rule thresholds explicitly to control which findings fail the pipeline. Run DAST on ephemeral, isolated environments.

## 14. Further learning

- [ZAP documentation](https://www.zaproxy.org/docs/) — Automation Framework, authentication, rule configuration
- [ZAP Automation Framework](https://www.zaproxy.org/docs/automate/automation-framework/) — YAML plan reference
- [ZAP Docker images](https://www.zaproxy.org/docs/docker/) — image tags and usage
- [DAST in CI/CD pipeline guide](https://owasp.org/www-project-devsecops-guideline/latest/02c-Dynamic-Application-Security-Testing) — OWASP guidance
- [Nuclei](https://github.com/projectdiscovery/nuclei) — YAML-based template scanning as a ZAP complement
