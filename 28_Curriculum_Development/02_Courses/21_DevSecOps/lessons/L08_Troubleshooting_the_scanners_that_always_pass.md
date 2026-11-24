---
id: C21-L08
title: "Troubleshooting: the scanners that always pass"
course: C21
module: C21-M2
lesson_number: 8
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

A pipeline that always passes is not a secure pipeline — it may be a broken one. This lesson starts from a Brewbase pipeline where every security stage shows green, but the code contains a leaked token, an injection flaw, and an exposed admin endpoint. Four faults are injected: a shallow clone that hides history from secret scanners, a swallowed exit code that prevents pipeline failures, a wrong scan path that excludes the real source, and a DAST target pointing at a static page. Finding and fixing these is more important than adding more scanners — a broken scanner is worse than no scanner, because it creates false confidence.

## 2. Prerequisites

- C21-L04: Secret scanning and leaked-credential response
- C21-L05: Static analysis with Semgrep CE and Opengrep
- C21-L06: Quality and security gates with SonarQube
- C21-L07: Dynamic testing with ZAP

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose why a security stage reports success while real findings exist
2. Verify each scanner's exit-code behaviour, scan scope and configuration loading
3. Correct the pipeline and add a canary finding that proves each stage can fail
4. Explain the four common security pipeline failure modes

## 4. Conceptual explanation

### The four pipeline failure modes

| Fault | Symptom | Root cause |
|---|---|---|
| **Shallow clone** | Gitleaks finds no secrets in history | `git fetch-depth: 1` only downloads the latest commit; history is not present |
| **Swallowed exit code** | Scanner finds critical findings; pipeline passes | `continue-on-error: true` or `|| true` after the scanner command |
| **Wrong scan path** | Scanner runs but misses the vulnerable code | Scanner configured to scan `./` but code is in `services/orders-api/src/`; or `.semgrepignore` excludes the right directory |
| **DAST wrong URL** | ZAP runs but reports 0 findings | ZAP target is a static HTML page or health check endpoint, not the real application |

### Canary findings: proving a stage can fail

A canary finding is a deliberately introduced known vulnerability that the scanner MUST detect. It proves the scanner is actually working — not just running and silently passing.

**Canary strategies:**

| Scanner | Canary approach |
|---|---|
| Gitleaks | A commit in the test branch with a known test pattern (non-real secret format) |
| Semgrep | A file `security-test/canary.py` with a known-bad pattern; excluded from production but included in scan |
| SonarQube | A known vulnerable code block in the test area |
| ZAP | A synthetic endpoint that returns a vulnerability response (e.g., SQL error) |

```python
# security-test/canary.py
# Canary file for Semgrep — this file MUST trigger sql-injection rule
# It is intentionally vulnerable and excluded from the production deployment
import sqlite3

def canary_sql_injection(user_input):
    # semgrep-expected-finding: sql-injection
    conn = sqlite3.connect("test.db")
    conn.execute("SELECT * FROM items WHERE id = " + user_input)
```

**CI verification:**
```bash
# Canary check: pipeline should FAIL on this scan
semgrep --config=rules/ security-test/canary.py
if [ $? -eq 0 ]; then
  echo "ERROR: Canary finding not detected — scanner is broken"
  exit 1
fi
echo "Canary check passed: scanner correctly detected the test finding"
```

### Diagnosing shallow clone

```bash
# Symptom: git log shows only 1 commit
git log --oneline | wc -l  # → 1

# In GitHub Actions
- uses: actions/checkout@v4
  with:
    fetch-depth: 0  # 0 = full history; 1 = shallow (default for performance)
```

### Diagnosing swallowed exit codes

```bash
# WRONG: exit code is ignored
semgrep --config=auto . || true  # always exits 0
semgrep --config=auto . ; echo "done"  # always continues

# WRONG: continue-on-error
- run: semgrep --config=auto .
  continue-on-error: true  # pipeline never fails

# CORRECT: fail on non-zero exit
semgrep --config=auto . --error
# or
set -e  # exit on any error
semgrep --config=auto .
```

### Diagnosing wrong scan path

```bash
# Check what files are actually being scanned
semgrep --config=auto . --verbose 2>&1 | grep "Scanning" | head -20

# Check .semgrepignore
cat .semgrepignore

# Common mistake: scanning . but source is in a subdirectory
# with .semgrepignore containing:
# services/orders-api/src/  ← accidentally ignoring the main source

# Fix: specify the correct path
semgrep --config=auto services/orders-api/src/ services/worker/src/
```

### Diagnosing ZAP DAST target

```bash
# ZAP target verification
# Check what URL ZAP is actually hitting
docker logs zap-container 2>&1 | grep "Target"

# Verify the target returns the right content type
curl -I http://localhost:3000/
# → Content-Type: text/html ← might be a static page
# → Content-Type: application/json ← this is the API

# Common mistake: ZAP target is the static documentation site
# Fix: target should be the API base URL, not the docs URL
```

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant DEV as Developer
    participant CI as CI pipeline
    participant SECRETS as Gitleaks
    participant SAST as Semgrep
    participant SONAR as SonarQube
    participant DAST as ZAP

    DEV->>CI: Push commit with leaked token + SQL injection
    CI->>SECRETS: Run Gitleaks (shallow clone!)
    SECRETS->>CI: Exit 0 (no history to scan — only 1 commit)
    CI->>SAST: Run Semgrep (wrong path: scanning ./docs/)
    SAST->>CI: Exit 0 (no source files in ./docs/)
    CI->>SONAR: Run analysis (continue-on-error: true)
    SONAR->>CI: Exit 1 (quality gate failed)
    CI->>CI: continue-on-error swallows exit 1
    CI->>DAST: Run ZAP (target: http://localhost:3000/docs/)
    DAST->>CI: Exit 0 (static page, no API endpoints found)
    CI->>DEV: ✅ All stages passed

    Note over DEV: Code has: leaked token + SQL injection + admin endpoint
```

## 6. Real-world engineering examples

**The 3-year old secret in a shallow clone:** A security team audited a repository and found a 3-year old AWS access key in a commit from 2023. The CI secret scanner had been running for 2 years on a `fetch-depth: 1` configuration — it only scanned the latest commit. The key had never been invalidated (the original developer had rotated it manually but had no record of which repositories it appeared in). Post-incident: `fetch-depth: 0` mandatory in all security pipeline checkout steps.

**The `|| true` that enabled 6 months of drift:** A platform team ran into a Semgrep false positive that was causing legitimate PRs to fail. Rather than tuning the rule, they added `|| true` to the Semgrep step as a "temporary fix." The fix stayed in production for 6 months. During that time, 14 real injection vulnerabilities were committed. Post-incident: `|| true` and `continue-on-error: true` are now rejected by a pre-commit hook on the CI pipeline repository.

**The ZAP target that was always healthy:** A team configured ZAP to scan `http://localhost:3000/health` — a simple endpoint that returned `{"status": "ok"}`. ZAP's active scan found no vulnerabilities (there were none — the health endpoint had no parameters). The team reported "DAST: clean" for 4 months. The actual API at `http://localhost:3000/api/` was never scanned. Fix: ZAP target changed to the API base URL with OpenAPI import.

## 7. Technical demonstration

```bash
# Setup the broken lab environment
bash labs/LAB08_broken_pipeline/setup_broken_state.sh

# This introduces 4 faults:
# 1. actions/checkout@v4 with fetch-depth: 1
# 2. semgrep step has || true
# 3. semgrep scans ./docs/ instead of ./services/
# 4. ZAP target is http://localhost:3000/health instead of http://localhost:3000/api/

# --- Diagnose Fault 1: Shallow clone ---
git log --oneline | wc -l  # → 1 (should be many more)
git rev-list --all | wc -l  # → 1

# Fix: Change checkout step
# - uses: actions/checkout@v4   (before)
# - uses: actions/checkout@v4   (after)
#   with:
#     fetch-depth: 0

# Verify fix: re-run gitleaks
gitleaks detect --source=. --log-opts="--all"
# → Should find the historic leaked token

# --- Diagnose Fault 2: Swallowed exit code ---
grep -n "|| true\|continue-on-error" .github/workflows/security.yml
# → Line 23: semgrep ... || true
# → Line 31: continue-on-error: true

# Fix: Remove both
sed -i 's/ || true//' .github/workflows/security.yml
# Remove continue-on-error: true from the SAST step

# Verify fix: semgrep should now exit non-zero on findings
semgrep --config=auto services/ --error
echo "Exit: $?"  # → 1 (findings detected)

# --- Diagnose Fault 3: Wrong scan path ---
grep -n "semgrep" .github/workflows/security.yml
# → semgrep --config=auto ./docs/ --error

# Check what's in ./docs/
ls docs/  # → README.md, architecture.md (not source code)

# Fix: Change scan path
# Before: semgrep --config=auto ./docs/ --error
# After:  semgrep --config=auto services/ --error

# --- Diagnose Fault 4: ZAP wrong target ---
grep -n "target\|url" zap/plan.yml
# → urls: [http://localhost:3000/health]

# Fix: Change to API base URL with OpenAPI import
# Before:
#   urls: [http://localhost:3000/health]
# After:
#   urls: [http://localhost:3000]
# and add:
#   - type: openapi
#     parameters:
#       apiFile: http://localhost:3000/api/docs/openapi.json

# --- Add canary findings ---
mkdir -p security-test

cat > security-test/canary_sast.py << 'EOF'
# CANARY: This file must trigger sql-injection Semgrep rule
# It is intentionally vulnerable and NOT deployed
import sqlite3

def vulnerable_function(user_input):
    # nosemgrep-expected-finding
    conn = sqlite3.connect(":memory:")
    conn.execute("SELECT * FROM items WHERE id = " + user_input)
EOF

# CI canary check
semgrep --config=rules/brewbase-sql-injection.yml security-test/canary_sast.py
if [ $? -eq 0 ]; then
  echo "CANARY FAILED: SQL injection rule did not detect canary → scanner broken"
  exit 1
fi
echo "CANARY PASSED: SQL injection detection working"
```

## 8. Hands-on lab

See [labs/LAB08_broken_pipeline/README.md](../labs/LAB08_broken_pipeline/README.md).

**Goal:** A provided pipeline for Brewbase passes every security stage although the code contains a leaked token, an injection flaw and an exposed admin endpoint. Find and fix all four faults (shallow clone, swallowed exit code, wrong scan path, DAST target pointing at a static page), add canary findings for each scanner, and write a short incident note.

**Success criteria:**
- All four faults identified, documented with root cause, and fixed
- After fix: Gitleaks, Semgrep, and ZAP all fail on the seeded vulnerabilities
- Canary finding added for each scanner; canary check passes
- Incident note documents: when each fault was introduced, why it went unnoticed, and how to prevent recurrence

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Fixing only the exit code | Scanner still misses findings due to wrong path | Fix all four faults; verify each with a canary |
| Canary finding too close to production code | Canary finding gets deployed | Store canary files in `security-test/`; add `security-test/` to `.dockerignore` and deployment excludes |
| Verifying only the fix, not the original fault | Cannot prove the fault existed | Document the fault evidence (git log count, grep output showing `|| true`) before fixing |

## 10. Best practices

1. **Add a canary finding for every scanner** — a scanner that cannot detect a known vulnerability is not adding security value; prove it works at deploy time.
2. **Fail on exit code, not on output** — a scanner that finds critical issues and exits 0 is worse than no scanner; check exit codes explicitly.
3. **Prohibit `|| true` and `continue-on-error: true` on security stages** — add a lint check to the CI pipeline repository.
4. **Verify scan scope** — periodically check what files a scanner is actually scanning; verbose output shows the file list.
5. **Full-history checkout for secret scanners** — always use `fetch-depth: 0` for any step that scans git history.

## 11. Knowledge check

1. A Gitleaks CI scan on a repository with `fetch-depth: 1` will:
   a) Fail because it needs at least 10 commits to work
   b) Scan only the most recent commit, missing secrets in older commits
   c) Download the full history automatically when secrets are found
   d) Run faster because there is less data to scan

2. A pipeline step configured with `continue-on-error: true` will:
   a) Retry the step on failure up to 3 times
   b) Mark the step as "passed" even if the step exits with an error code, hiding security failures
   c) Send an email when the step fails
   d) Only affect the reporting; the pipeline will still fail at the end

3. A canary finding in a security pipeline is:
   a) A finding that is ignored because it is considered acceptable risk
   b) A known, intentionally vulnerable code pattern that the scanner must detect, proving the scanner is working
   c) A finding from an external penetration test
   d) A false positive that has been reviewed and accepted

4. ZAP reports 0 findings when scanning `http://localhost:3000/health`. This most likely means:
   a) The application has no security vulnerabilities
   b) ZAP is scanning only the health endpoint (a static response with no parameters), not the full API
   c) ZAP requires a paid license to scan REST APIs
   d) The health endpoint is correctly secured

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a CI pipeline lint rule (a Semgrep rule or a shell script) that detects `continue-on-error: true` or `|| true` in GitHub Actions workflow files and fails the commit hook when found on a step that runs a security scanner.
2. Design a canary test suite for the Brewbase security pipeline with one canary for each scanner (Gitleaks, Semgrep, SonarQube, ZAP). For each canary, describe: the canary artifact (file, endpoint, or config), how it triggers the finding, and how the CI step verifies the canary was detected.
3. Research the concept of "security pipeline drift" — when a pipeline's security controls silently stop working over time. What are the three most common causes of drift in a production DevSecOps pipeline? Propose a weekly automated health check that detects each cause.

## 13. Lesson summary

A green security pipeline can be a broken one. The four common failure modes are shallow clone (history not scanned), swallowed exit codes (`|| true`, `continue-on-error: true`), wrong scan path (scanner excluded from real source), and DAST wrong target (scanning a static endpoint). Fix each in order: diagnose, verify the fault exists, fix, re-verify with a canary. Add a canary finding for every scanner that proves it can detect a known vulnerability. Prohibit `|| true` on security stages. Use `fetch-depth: 0` for all history scans. Verify scan scope with verbose output.

## 14. Further learning

- [GitHub Actions `continue-on-error`](https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions#jobsjob_idstepscontinue-on-error)
- [Gitleaks `--log-opts`](https://github.com/gitleaks/gitleaks#commands) — controlling history depth
- [Semgrep verbose output](https://semgrep.dev/docs/cli-reference/) — `--verbose` for scan scope
- [CI/CD Goat](https://github.com/cider-security-research/cicd-goat) — vulnerable CI/CD lab for practice
- [OWASP Top 10 CI/CD Security Risks](https://owasp.org/www-project-top-10-ci-cd-security-risks/)
