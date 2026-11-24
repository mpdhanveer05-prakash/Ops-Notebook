---
id: C21-L05
title: "Static analysis with Semgrep Community Edition and Opengrep"
course: C21
module: C21-M2
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

Static analysis finds insecure code before it runs. Semgrep Community Edition (CE) and its open fork Opengrep use pattern matching and taint analysis to detect vulnerabilities in source code at the syntax-tree level — not by running the application. This lesson covers how they work, how to triage findings, how to write a custom rule that catches a Brewbase-specific pattern, and how to publish SARIF output to code-scanning dashboards.

## 2. Prerequisites

- C21-L04: Secret scanning and leaked-credential response
- C05-L05: Python functions and control flow

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how pattern-based and taint-based SAST find flaws and why they produce false positives
2. Run Semgrep CE or Opengrep against Brewbase services and triage results
3. Write and test a custom rule for a Brewbase-specific pattern
4. Publish SARIF output and fail a pipeline only on agreed severities

## 4. Conceptual explanation

### How SAST engines work

**Pattern-based SAST** matches code structures using abstract syntax tree (AST) patterns. No data flow is tracked; only the structure at the match site matters. Fast, low false negatives on simple patterns, but cannot trace data from an untrusted source to a dangerous sink.

**Taint-based SAST** tracks data flow from "sources" (user input, HTTP parameters, environment variables) to "sinks" (database queries, shell commands, HTML output). A taint finding means untrusted data flows to a dangerous function without sanitisation. More accurate but more complex; higher false-positive rate on indirect flows.

### Semgrep CE and Opengrep

**Semgrep OSS** was renamed to **Semgrep Community Edition (CE)** in 2024. The rule registry (semgrep.dev) is now under the Semgrep Rules License (not fully open source). **Opengrep** is a community fork that preserves the original LGPL-2.1 engine and rule set, maintained by a coalition of security companies.

For this course, either engine works for local and CI scanning. Opengrep is preferred for air-gapped or policy-restricted environments.

```bash
# Install Semgrep CE
pip install semgrep

# Install Opengrep (Linux/macOS)
brew install opengrep/tap/opengrep
# or: download from https://github.com/opengrep/opengrep/releases
```

### Rule anatomy

```yaml
rules:
  - id: brewbase-string-concat-sql
    message: >
      String-concatenated SQL query. Use parameterised queries to prevent injection.
      Found in $FUNC.
    languages: [python]
    severity: ERROR
    metadata:
      cwe: "CWE-89"
      owasp: "A03:2025 - Injection"
    pattern-either:
      - pattern: |
          $Q = "SELECT" + $USER_INPUT
      - pattern: |
          cursor.execute("..." + $USER_INPUT)
    pattern-not:
      - pattern: |
          cursor.execute($Q, $PARAMS)
```

**Key fields:**
- `pattern`: matches code structure at the AST level
- `pattern-not`: excludes safe variants
- `pattern-either`: OR across multiple patterns
- `metavariable-regex`: constrains what a variable matches
- `fix`: auto-fix suggestion (CE feature)

### SARIF output

SARIF (Static Analysis Results Interchange Format) is the standard format for security scanner output. GitHub Code Scanning, GitLab, and other platforms can import SARIF to display findings inline on PRs.

```bash
# Generate SARIF output
semgrep --sarif --output=semgrep.sarif .

# GitHub Actions: upload SARIF
- uses: github/codeql-action/upload-sarif@v3
  with:
    sarif_file: semgrep.sarif
```

### Triage states

| State | Meaning | When to use |
|---|---|---|
| **True positive** | Real vulnerability | Fix it; set SLA (Critical: 48h, High: 7d) |
| **False positive** | Pattern matches but no real risk | Suppress with `# nosemgrep: rule-id` + comment explaining why |
| **Accepted risk** | Real vulnerability; not fixing now | Document with owner, reason, and expiry date |

**Suppression comment format:**
```python
# nosemgrep: brewbase-string-concat-sql  # Safe: value comes from internal enum, not user input
query = "SELECT * FROM " + TABLE_NAME
```

### Pipeline failure policy

| Severity | Pipeline action |
|---|---|
| `ERROR` | Fail the pipeline (`--error` flag) |
| `WARNING` | Annotate; pipeline passes |
| `INFO` | Report only; no pipeline impact |

Start with `WARNING` for all findings; promote individual rules to `ERROR` after the false-positive rate is below 20%.

## 5. Architecture and working principles

```mermaid
graph TD
    SOURCE[Source code]
    PARSER[Semgrep parser\nAST generation]
    MATCHER[Pattern matcher\n+ taint engine]
    RULES[Rule set\nCE rules + custom rules]
    RESULTS[Findings\n+ SARIF output]
    PIPELINE[CI pipeline\nfail on ERROR]
    DASHBOARD[Code scanning\ndashboard]

    SOURCE --> PARSER --> MATCHER
    RULES --> MATCHER
    MATCHER --> RESULTS
    RESULTS --> PIPELINE
    RESULTS --> DASHBOARD

    style RULES fill:#34a853,color:#fff
    style PIPELINE fill:#ea4335,color:#fff
    style DASHBOARD fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The custom rule that found 4 SQLi in 10 minutes:** A platform team at a fintech wrote a Semgrep rule for their internal ORM's unsafe query method: `db.raw_query(f"SELECT {user_input}")`. The rule found 4 vulnerabilities across 8 services in 10 minutes — none had been caught by the generic `sqlinjection` rule set because the ORM method name was proprietary. The lesson: generic rules cover common libraries; custom rules cover your internal patterns.

**The rule that fired on every migration file:** A team added a SQL injection detection rule and found it firing on every database migration file (legitimate raw SQL in a controlled context). The false-positive rate was 60%. Developers started adding `# nosemgrep` without reading the finding. Fix: add a `paths.exclude` for the `migrations/` directory to the rule, reducing false positives to 2%.

**The diff-aware scan that cut CI time by 70%:** A large codebase took 8 minutes for a full Semgrep scan. Switching to `semgrep --diff-depth` to scan only changed files and their imported modules cut scan time to 2.5 minutes on average PRs. Full scan retained as a weekly job on the main branch.

## 7. Technical demonstration

```bash
# Scan Brewbase orders-api with Semgrep CE
semgrep scan \
  --config=p/python \
  --config=p/secrets \
  --sarif \
  --output=semgrep.sarif \
  --severity=ERROR \
  services/orders-api/

# View findings
cat semgrep.sarif | jq '.runs[0].results[] | {ruleId, message: .message.text, file: .locations[0].physicalLocation.artifactLocation.uri}'

# --- Write a custom rule ---
cat > rules/brewbase-sql-injection.yml << 'EOF'
rules:
  - id: brewbase-string-concat-sql
    message: >
      String-concatenated SQL in orders repository layer.
      Use parameterised queries: cursor.execute(query, (param,))
    languages: [python]
    severity: ERROR
    metadata:
      cwe: "CWE-89"
      owasp: "A03:2025 - Injection"
      confidence: HIGH
    patterns:
      - pattern: |
          $Q = $PREFIX + $USER_INPUT
          ...
          $CURSOR.execute($Q)
      - pattern-not: |
          $CURSOR.execute($Q, [$...PARAMS])
EOF

# Test the rule with an annotated test file
cat > rules/tests/brewbase-sql-injection_test.py << 'EOF'
import psycopg2

# ruleid: brewbase-string-concat-sql
def bad_get_order(conn, order_id):
    query = "SELECT * FROM orders WHERE id = " + order_id
    cursor = conn.cursor()
    cursor.execute(query)

# ok: brewbase-string-concat-sql
def good_get_order(conn, order_id):
    cursor = conn.cursor()
    cursor.execute("SELECT * FROM orders WHERE id = %s", (order_id,))
EOF

semgrep --test rules/tests/ --config=rules/brewbase-sql-injection.yml
# → 1 passed, 0 failed

# Run rule against the codebase
semgrep --config=rules/brewbase-sql-injection.yml --error services/orders-api/
```

## 8. Hands-on lab

See [labs/LAB05_sast/README.md](../labs/LAB05_sast/README.md).

**Goal:** Scan orders-api and the worker with Semgrep CE or Opengrep; classify the top findings as true or false positives; write a custom rule that flags string-concatenated SQL in the orders repository layer with passing rule tests; add a CI job that fails on the seeded flaw and passes after the fix.

**Success criteria:**
- At least 3 findings triaged (true positive / false positive / accepted) with written justification
- Custom rule with rule tests achieving 100% pass rate
- CI job: fails on seeded SQL injection; passes after fix
- SARIF output uploaded to code scanning dashboard (or saved as artifact)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using generic rules on custom ORM | High false-positive rate; real patterns missed | Write custom rules for internal patterns; test with annotated test files |
| Failing pipeline on all findings immediately | Developer pushback; `# nosemgrep` sprawl | Start all findings as `WARNING`; promote to `ERROR` after false-positive rate is established |
| Not testing custom rules | Rule fires on wrong code or misses the target | Use annotated test files (`# ruleid:` / `# ok:`) with `semgrep --test` |
| Full scan on every PR | 8+ minute CI runs | Use `--diff-depth` for PR scans; full scan on main branch weekly |

## 10. Best practices

1. **Test custom rules with annotated test files** — `semgrep --test` validates that the rule catches what it should and does not catch what it should not.
2. **Start with `WARNING` severity for new rules** — establish the false-positive rate for 2 weeks, then promote to `ERROR`; this preserves developer trust.
3. **Suppress with justification, not silently** — `# nosemgrep: rule-id  # reason` creates an audit trail; a bare `# nosemgrep` is a signal the rule needs tuning.
4. **Use diff-aware scanning for PR checks** — scanning only changed files and their imports keeps CI feedback under 3 minutes.
5. **Write rules for internal patterns** — generic rule sets cover public libraries; your proprietary ORM, internal auth library, and custom logging framework need custom rules.

## 11. Knowledge check

1. Taint-based SAST differs from pattern-based SAST in that:
   a) Taint analysis scans only database-related code
   b) Taint analysis tracks data flow from untrusted sources to dangerous sinks, finding vulnerabilities across function boundaries
   c) Pattern-based analysis requires running the application
   d) Taint analysis only works for compiled languages like Java and C++

2. A Semgrep finding suppressed with `# nosemgrep` without a reason comment:
   a) Is automatically reviewed by the security team
   b) Provides no audit trail for why the finding was suppressed
   c) Marks the finding as a false positive in the SARIF report
   d) Requires approval before the pipeline passes

3. SARIF output from Semgrep is used to:
   a) Generate a PDF security report for auditors
   b) Import findings into code scanning dashboards (GitHub, GitLab) for display inline on PRs
   c) Run the Semgrep rules against compiled bytecode
   d) Automatically fix the identified vulnerabilities

4. The best way to validate that a custom Semgrep rule catches the correct code and not incorrect code is:
   a) Run it against the full codebase and check the results manually
   b) Use annotated test files with `# ruleid:` and `# ok:` comments and run `semgrep --test`
   c) Deploy it to production and monitor the false-positive rate
   d) Compare with an equivalent Gitleaks rule

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a Semgrep rule for a Python pattern where `subprocess.run()` or `subprocess.Popen()` is called with `shell=True` and a variable argument. Include a `pattern-not` for the safe case (string literal only). Write tests for both the matching and non-matching cases.
2. Run Semgrep CE against the Brewbase orders-api with the `p/python` rule set. For each ERROR finding, classify as true positive, false positive, or accepted risk. Write a one-line justification for each classification.
3. Research the difference between Semgrep CE's licensing (Semgrep Rules License) and Opengrep's licensing (LGPL-2.1). For a company with a policy of "no SSPL or non-permissive licensed tools in CI," which tool is acceptable? What rule sets are available for each?

## 13. Lesson summary

Semgrep CE and Opengrep use AST pattern matching and taint analysis to find vulnerabilities in source code without running it. Generic rule sets cover public libraries; custom rules cover internal patterns — write them, test them with annotated test files. Start new rules as `WARNING`; promote to `ERROR` after the false-positive rate is below 20%. Suppress findings with justification comments. Publish SARIF output to code-scanning dashboards. Use diff-aware scanning for PR checks to keep CI under 3 minutes. The gap between pattern-based and taint-based SAST means some vulnerabilities (cross-function taint flows) need taint analysis; others (structural patterns) only need simple matching.

## 14. Further learning

- [Semgrep CE documentation](https://semgrep.dev/docs/) — rules, patterns, CLI
- [Opengrep](https://github.com/opengrep/opengrep) — LGPL-2.1 fork of Semgrep
- [Semgrep rule writing tutorial](https://semgrep.dev/learn) — interactive rule writing
- [OWASP Code Review Guide](https://owasp.org/www-project-code-review-guide/) — code review for security
- [SARIF specification](https://sarifweb.azurewebsites.net/) — SARIF format reference
