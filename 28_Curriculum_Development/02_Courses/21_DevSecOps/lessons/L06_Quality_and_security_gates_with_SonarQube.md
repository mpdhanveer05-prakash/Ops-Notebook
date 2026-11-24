---
id: C21-L06
title: "Quality and security gates with SonarQube"
course: C21
module: C21-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Semgrep and Gitleaks are precise tools for specific patterns. SonarQube is a broader quality and security platform that tracks vulnerabilities, code smells, coverage, and duplications over time — giving a team a continuous picture of their code's health rather than a point-in-time scan. This lesson deploys SonarQube Community Build locally, analyses Brewbase, and configures a quality gate that blocks the pipeline when new code introduces security regressions.

## 2. Prerequisites

- C21-L05: Static analysis with Semgrep CE and Opengrep

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Deploy SonarQube Community Build locally and analyse Brewbase Node.js and .NET services
2. Configure a quality gate on new code with security, reliability and coverage conditions
3. Distinguish vulnerabilities from security hotspots and review a hotspot to a recorded decision
4. Compare SonarQube Community Build, SonarQube Server and SonarQube Cloud

## 4. Conceptual explanation

### Current SonarQube product names (2025)

The naming has changed several times:

| Old name | New name |
|---|---|
| SonarQube (self-hosted, free) | **SonarQube Community Build** |
| SonarQube (self-hosted, paid tiers) | **SonarQube Server** |
| SonarCloud (SaaS) | **SonarQube Cloud** |
| SonarLint (IDE plugin) | **SonarQube for IDE** |

**SonarQube Community Build** is the fully open-source, free, self-hosted edition. It supports analysis of a single branch (`main`) only — no pull-request decoration or multi-branch analysis. For multi-branch support, SonarQube Server (paid) or SonarQube Cloud (free for public projects) is required.

### Vulnerabilities vs security hotspots

| Type | Meaning | Action required |
|---|---|---|
| **Vulnerability** | A confirmed security issue that SonarQube's analysis determined is exploitable | Fix it; counts in quality gate |
| **Security hotspot** | A code pattern that might be a security issue depending on context — requires human review | Review and decide: Safe/To Review/Acknowledge |

**Example:** A hotspot for `MessageDigest.getInstance("MD5")` says "MD5 may be used for a security-sensitive purpose." It is a hotspot, not a vulnerability, because MD5 is acceptable for non-security uses (checksum, non-sensitive hash). The developer must review whether this specific use is security-sensitive and record the decision.

### Quality gate: new code vs all code

SonarQube's "clean as you code" principle: the quality gate applies primarily to **new code** (code introduced since the new-code baseline), not the entire codebase. This prevents teams from being blocked by historical technical debt while still improving quality incrementally.

**New code period options:**
- Previous version
- Number of days (e.g., 30 days)
- Specific date
- Since commit (reference branch)

**Recommended quality gate for Brewbase:**
```
New code conditions:
  Security Rating: A (no new vulnerabilities)
  Security Review Rating: A (all new hotspots reviewed)
  Reliability Rating: A (no new bugs)
  Code Coverage: ≥ 80% on new code
  Duplicated Lines: < 3% on new code
```

### Community Build limits

| Feature | Community Build | SonarQube Server | SonarQube Cloud |
|---|---|---|---|
| Branch analysis | Main branch only | All branches (paid) | All branches (free for public) |
| PR decoration | No | Yes (paid) | Yes (free for public) |
| Security rules | Yes | Yes + more (paid) | Yes + more |
| External auth (LDAP, SAML) | No | Yes (paid) | Yes |
| Multi-language | Yes | Yes | Yes |

For open-source Brewbase: use SonarQube Cloud with the free public-project plan to get PR decoration. For private projects without budget: Community Build with manual gate checks.

## 5. Architecture and working principles

```mermaid
graph TD
    SOURCE[Source code]
    SCANNER[sonar-scanner\nor dotnet-sonarscanner]
    SONAR[SonarQube Community Build\nlocalhost:9000]
    DB[(PostgreSQL\nSonar data)]
    GATE[Quality Gate\nevaluation]
    CI[CI pipeline]
    RESULT{Gate result}

    SOURCE --> SCANNER
    SCANNER -->|analysis data| SONAR
    SONAR --> DB
    SONAR --> GATE
    CI -->|sonar-scanner invoke| SCANNER
    GATE --> RESULT
    RESULT -->|PASSED| CI
    RESULT -->|FAILED| CI

    style GATE fill:#fbbc04,color:#000
    style RESULT fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The hotspot that became a critical vulnerability:** A team reviewed a SonarQube hotspot for `java.util.Random` being used in a security context ("should not use weak random values"). The developer marked it "Safe" without reading the code — it was generating session tokens. Six months later, an attacker exploited the predictable session token (java.util.Random is seeded by time and is guessable). Post-incident: hotspot reviews now require a one-sentence justification and a second reviewer for security-sensitive contexts.

**The quality gate that blocked the production hotfix:** A team had a quality gate with `Coverage ≥ 80%` applying to all code (not new code). During an urgent hotfix, the developer had no time to write tests. The gate blocked the deployment for 4 hours while the team debated whether to bypass the gate or write minimal tests. Resolution: quality gate changed to apply to new code only, with an emergency bypass procedure requiring CISO approval.

**The SonarQube that nobody checked:** A team deployed SonarQube and ran it in CI for 6 months. They never configured a quality gate that failed the pipeline — it was always "passing" because there was no gate. The UI showed 47 vulnerabilities growing over time. No one was notified. Post-incident: quality gate with `security rating = A on new code` configured; first run failed 12 PRs with new vulnerabilities.

## 7. Technical demonstration

```bash
# docker-compose.yml for SonarQube Community Build
cat > docker-compose.sonar.yml << 'EOF'
services:
  sonarqube:
    image: sonarqube:community
    environment:
      SONAR_JDBC_URL: jdbc:postgresql://db:5432/sonar
      SONAR_JDBC_USERNAME: sonar
      SONAR_JDBC_PASSWORD: sonar
    ports:
      - "9000:9000"
    depends_on:
      - db
    volumes:
      - sonarqube_data:/opt/sonarqube/data
      - sonarqube_logs:/opt/sonarqube/logs

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: sonar
      POSTGRES_PASSWORD: sonar
      POSTGRES_DB: sonar
    volumes:
      - postgresql_data:/var/lib/postgresql/data

volumes:
  sonarqube_data:
  sonarqube_logs:
  postgresql_data:
EOF

docker compose -f docker-compose.sonar.yml up -d
# Access at http://localhost:9000 (admin/admin — change on first login)

# Wait for SonarQube to start
until curl -s http://localhost:9000/api/system/status | grep -q '"status":"UP"'; do
  sleep 5
done

# Analyse Brewbase orders-api (Node.js/TypeScript)
# Create sonar-project.properties
cat > services/orders-api/sonar-project.properties << 'EOF'
sonar.projectKey=brewbase-orders-api
sonar.projectName=Brewbase orders-api
sonar.sources=src
sonar.tests=test
sonar.javascript.lcov.reportPaths=coverage/lcov.info
sonar.host.url=http://localhost:9000
EOF

sonar-scanner \
  -Dsonar.login=admin \
  -Dsonar.password=admin \
  -Dproject.settings=services/orders-api/sonar-project.properties

# Configure quality gate via API
# Create gate
GATE_ID=$(curl -s -u admin:admin -X POST \
  "http://localhost:9000/api/qualitygates/create" \
  -d "name=Brewbase Gate" | jq -r '.id')

# Add condition: security rating = A on new code
curl -s -u admin:admin -X POST \
  "http://localhost:9000/api/qualitygates/create_condition" \
  -d "gateId=$GATE_ID&metric=new_security_rating&op=GT&error=1"

# Add condition: coverage ≥ 80% on new code
curl -s -u admin:admin -X POST \
  "http://localhost:9000/api/qualitygates/create_condition" \
  -d "gateId=$GATE_ID&metric=new_coverage&op=LT&error=80"

# Associate the gate with the project
curl -s -u admin:admin -X POST \
  "http://localhost:9000/api/qualitygates/select" \
  -d "gateId=$GATE_ID&projectKey=brewbase-orders-api"

# Check quality gate result from pipeline
ANALYSIS_STATUS=$(curl -s -u admin:admin \
  "http://localhost:9000/api/qualitygates/project_status?projectKey=brewbase-orders-api" | \
  jq -r '.projectStatus.status')

echo "Quality gate status: $ANALYSIS_STATUS"
if [ "$ANALYSIS_STATUS" != "OK" ]; then
  echo "Quality gate failed — aborting build"
  exit 1
fi
```

## 8. Hands-on lab

See [labs/LAB06_sonarqube/README.md](../labs/LAB06_sonarqube/README.md).

**Goal:** Run SonarQube Community Build with Compose, analyse orders-api and inventory-api from the pipeline, define a quality gate that fails on new vulnerabilities and unreviewed hotspots, show the gate failing then passing after fixes. Optional: repeat on SonarQube Cloud with a public fork.

**Success criteria:**
- Both services analysed; findings visible in SonarQube UI
- Quality gate configured with security rating A and hotspot reviewed condition
- Pipeline fails on a seeded vulnerability; passes after fix
- At least one hotspot reviewed with a written justification (Safe or Acknowledged)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Quality gate on all code, not new code | Existing tech debt blocks all PRs | Configure new-code period; apply gate to new code only |
| Hotspots reviewed as "Safe" without reading | Genuine security issue suppressed | Require a one-sentence justification; second reviewer for security-sensitive hotspots |
| Analysis without coverage report | Coverage always 0%; gate fails | Ensure test runner outputs `lcov.info` and configure `sonar.javascript.lcov.reportPaths` |
| SonarQube not waiting for quality gate | Pipeline always passes | Use `sonar.qualitygate.wait=true` in scanner properties; this blocks until the gate is computed |

## 10. Best practices

1. **Use `sonar.qualitygate.wait=true`** — without it, the pipeline reports success before the gate is evaluated; the gate result arrives asynchronously.
2. **Apply the gate to new code, not all code** — new code conditions let the team improve incrementally without being blocked by historical debt.
3. **Review every hotspot with a justification** — a hotspot marked "Safe" without explanation cannot be audited; justification is evidence.
4. **Set a coverage condition on new code, not overall coverage** — an 80% coverage condition on new code incentivises testing new features; overall coverage would reward deleting tests.
5. **Run SonarQube Cloud for open-source projects** — multi-branch and PR decoration are free for public projects; this is the right tier for Brewbase's open learning repository.

## 11. Knowledge check

1. A "Security Hotspot" in SonarQube differs from a "Vulnerability" in that:
   a) Hotspots are always more severe than vulnerabilities
   b) Hotspots require human review to determine if they are exploitable; vulnerabilities are confirmed exploitable by SonarQube's analysis
   c) Hotspots are found only in test code; vulnerabilities are in production code
   d) Hotspots are from external dependencies; vulnerabilities are from first-party code

2. SonarQube Community Build does NOT support:
   a) Python analysis
   b) Multiple branch analysis and pull request decoration
   c) Quality gates on new code
   d) Security vulnerability detection

3. The "clean as you code" principle means the quality gate:
   a) Requires 100% test coverage on all code in the repository
   b) Applies primarily to new code introduced since a baseline, not the entire codebase
   c) Cleans up unused code automatically
   d) Requires all hotspots to be resolved before merging

4. `sonar.qualitygate.wait=true` in the scanner configuration:
   a) Pauses the analysis for 60 seconds to allow the gate to stabilise
   b) Blocks the pipeline until SonarQube has computed and returned the quality gate result
   c) Causes the analysis to fail if the gate has not been configured
   d) Disables the quality gate for the current analysis

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Configure a SonarQube quality gate for Brewbase with the following conditions: (a) new vulnerabilities = 0, (b) all new hotspots reviewed, (c) new code coverage ≥ 75%, (d) new code duplications < 5%. Document each condition's metric name as used in the SonarQube API.
2. Research the difference between SonarQube's internal "security engine" and the OWASP categories it maps to. Which CWE IDs does SonarQube's Python "SQL injection" rule correspond to? How does this compare to Semgrep's `p/python` SQL injection rules?
3. Write a one-page comparison of SonarQube Community Build vs Semgrep CE for a 10-person team building a Python microservice. Consider: false-positive rate, custom rule authoring, CI integration, PR decoration, and cost. Which would you recommend as the primary tool, and which as the secondary?

## 13. Lesson summary

SonarQube tracks code quality and security over time with vulnerabilities, hotspots, coverage and duplications. Community Build is free and self-hostable but supports only the main branch. SonarQube Cloud is free for public projects with full PR decoration and multi-branch support. Configure quality gates on new code (not all code) to avoid blocking PRs with historical debt. Vulnerabilities are confirmed exploitable; hotspots require human review with recorded justification. Use `sonar.qualitygate.wait=true` to block the pipeline on gate failure. SonarQube and Semgrep are complementary: Semgrep is faster and more customisable; SonarQube provides longitudinal tracking and coverage integration.

## 14. Further learning

- [SonarQube documentation](https://docs.sonarsource.com/sonarqube-community-build/) — Community Build setup and configuration
- [SonarQube Cloud free public projects](https://sonarcloud.io/) — PR decoration for open-source projects
- [SonarQube quality gates](https://docs.sonarsource.com/sonarqube-community-build/instance-administration/quality-profiles-and-gates/quality-gates/) — gate configuration
- [Clean as you code](https://docs.sonarsource.com/sonarqube-community-build/core-concepts/clean-as-you-code/) — new-code principle
- [CWE Top 25](https://cwe.mitre.org/top25/) — most dangerous software weaknesses
