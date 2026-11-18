# C11-L19 Remove the static key, fix the trust: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: finding the leaked static token in the debug log artifact</summary>

The debug log artifact is uploaded when `ACTIONS_RUNNER_DEBUG=true` is set as a repository variable. Download the artifact from the failing run, open the `runner-diagnostic` or `environment-dump` file, and search for the registry token. It appears as plain text because environment variables are logged in debug mode. The fix: remove the repository variable `ACTIONS_RUNNER_DEBUG`, then revoke the exposed token in Nexus and update the GitHub secret with a new token value.
</details>

<details>
<summary>Hint 2: the OIDC job fails with "permission denied" from OpenBao</summary>

There are two separate issues to check. First, the JWT `aud` (audience) claim: the job must set `permissions: id-token: write` and the GitHub OIDC token request must specify `audience: https://openbao.internal` (matching OpenBao's `bound_audiences`). Second, the JWT `sub` (subject) claim: it must match the OpenBao JWT role's `bound_claims.sub`. The `sub` for a job with `environment: production` is `repo:org/repo:environment:production`. Print the JWT claims by decoding the base64 middle section: `echo <jwt_middle_part> | base64 -d | python3 -m json.tool`.
</details>

<details>
<summary>Hint 3: a job from another branch can exchange the JWT for the deploy role</summary>

The OpenBao JWT role's `bound_claims` is too permissive. Change it from a wildcard to the exact subject. For example, change `"sub": "repo:org/orders-api:*"` to `"sub": "repo:org/orders-api:environment:production"`. With the exact claim, only a job that runs with `environment: production` in that repository can exchange the JWT. Test by triggering a workflow from a different branch and verifying that OpenBao's audit log shows "permission denied".
</details>

<details>
<summary>Hint 4: documenting the token claims</summary>

Decode the JWT: `echo <token> | cut -d. -f2 | base64 -d 2>/dev/null | python3 -m json.tool`. The important claims to document: `iss` (issuer URL), `sub` (subject — the trust condition), `aud` (audience — the service you specified), `exp` (expiry — should be 5 minutes from issue), and any custom claims like `repository`, `ref`, `environment`, `job_workflow_ref`. Record these in the lab's trust-policy documentation.
</details>
