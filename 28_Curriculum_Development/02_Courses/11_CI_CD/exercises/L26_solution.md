# C11-L26 Practical assignment: reference solution and marking notes

## Policy (shape of a good one)

| Check | Blocks? | Rule |
|---|---|---|
| Secrets (Gitleaks, full history) | Yes, always | A finding fails the pull request; real secrets are rotated first; false positives by reviewed fingerprint |
| Dependencies and image (Trivy) | CRITICAL and HIGH with a fixed version | Unfixed findings are informational and ticketed |
| SAST (Semgrep CE) | High-severity, high-confidence rules | Others advisory in code scanning |
| Exceptions | Owner, reason, expiry at most 90 days, in git | Expired exceptions block |
| Schedule | Nightly rescan of main and released images | New advisories open tickets, not red pull requests |

## policy_gate.py extension

```python
# in load_exceptions(), after the missing-fields check:
limit = datetime.date.today() + datetime.timedelta(days=90)
if datetime.date.fromisoformat(e["expires"]) > limit:
    problems.append(f"exception {e['id']} expires more than 90 days from today")
    continue
```

Self-test case: an exception 200 days away must appear in `problems` and the gate must exit 1.

## Workflow

See `labs/LAB26_*/files/workflows/security.yml`: parallel jobs for secrets, SAST, dependencies and image; SARIF upload with `if: always()` and distinct categories; SBOM uploaded as an artifact; `contents: read` by default and `security-events: write` only on upload jobs; SHAs and scanner versions pinned (replace the placeholders).

## Evidence to expect

- Fake token on a branch: the secrets job fails, a Gitleaks alert appears on the pull request.
- `lodash@4.17.15` (planted): the dependency job fails with a fixed-version finding.
- `exec("ls " + dir)`: the SAST job fails with a command-injection finding.
- An approved exception for one medium finding: the gate prints it under WAIVED and exits 0; `main` stays green.

## Marking

| Criterion | Points |
|---|---|
| Policy document consistent with the workflow | 3 |
| Workflow: parallel jobs, pinning, least privilege, SARIF, SBOM | 4 |
| Gate extension with self-test | 3 |
| Three planted problems fail at the right stage with alerts | 3 |
| Exception flow demonstrated; main green | 2 |

Pass: 12 of 15, with all three planted problems caught.
