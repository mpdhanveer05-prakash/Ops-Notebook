# C11-L26 Practical assignment: hints

<details><summary>Hint 1: the policy document</summary>

Four short sections: Blocking rules (secrets: any; dependencies and images: fixed CRITICAL and HIGH; SAST: high confidence and high severity); Not blocking (unfixed findings, medium and low, advisory SAST); Exceptions (owner, reason, expiry within 90 days, in version control); Schedule (nightly rescan, ticket on new findings).
</details>

<details><summary>Hint 2: the workflow</summary>

Start from `workflows/security.yml` in the lab. Replace placeholder SHAs with real ones, pin scanner versions, and give `security-events: write` only to jobs that upload SARIF. Use `fetch-depth: 0` for Gitleaks.
</details>

<details><summary>Hint 3: the expiry rule</summary>

In `load_exceptions()` parse `expires` with `datetime.date.fromisoformat`, compare with today plus 90 days, and add a message to `problems` for entries that are too far away. Add a self-test case with an entry 200 days away.
</details>

<details><summary>Hint 4: planting problems</summary>

A fake token: `echo "token = ghp_$(head -c 200 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 36)"`. A vulnerable dependency: the lab's `planted/package.json`. An injection flaw: the lab's `planted/server.js`. Plant each on its own branch so each failure is clear.
</details>

<details><summary>Hint 5: SBOM</summary>

`trivy image --format cyclonedx --output sbom.cdx.json IMAGE`, then upload it with `actions/upload-artifact` (pinned). Name the artifact after the image digest.
</details>
