# C11-L19 Remove the static key, fix the trust: reference solution

The reference workflow, OpenBao policy and JWT role configuration are in `labs/LAB19_Remove_The_Static_Key_Fix_The_Trust/`.

## Finding and removing the leak

The static registry token leaked via the debug log artifact (uploaded when `ACTIONS_RUNNER_DEBUG=true`).

Steps:
1. Download the debug log artifact from the failing run.
2. Identify the token value from the environment dump file.
3. In Nexus, revoke the token (Security > Users > ci-user > Reset API key).
4. Remove the `ACTIONS_RUNNER_DEBUG` repository variable (Settings > Secrets and variables > Actions > Variables).
5. Update the `REGISTRY_TOKEN` secret with the new Nexus token value.

## Fixing the OpenBao JWT role

The broken role had two problems:

**Wrong audience:** The job's `permissions: id-token: write` requested an audience of `https://openbao.internal` but the role had `bound_audiences: ["openbao"]`. Fix:
```json
"bound_audiences": ["https://openbao.internal"]
```

**Wrong subject:** The role had `"sub": "repo:org/orders-api:ref:refs/heads/*"` (matches any branch). The production deploy job runs with `environment: production`, so its `sub` is `repo:org/orders-api:environment:production`. Fix:
```json
"bound_claims": {
  "sub": "repo:org/orders-api:environment:production"
}
```

## Updated deploy job

```yaml
deploy:
  runs-on: [self-hosted, linux]
  permissions:
    id-token: write
    contents: read
  environment: production
  steps:
    - name: Get OIDC token and fetch registry secret
      run: |
        OIDC_TOKEN=$(curl -sS -H "Authorization: bearer $ACTIONS_ID_TOKEN_REQUEST_TOKEN" \
          "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=https://openbao.internal" | jq -r .value)
        VAULT_TOKEN=$(curl -sS -X POST https://openbao.internal/v1/auth/jwt/login \
          -d "{\"role\":\"deploy\",\"jwt\":\"$OIDC_TOKEN\"}" | jq -r .auth.client_token)
        REGISTRY_TOKEN=$(curl -sS -H "X-Vault-Token: $VAULT_TOKEN" \
          https://openbao.internal/v1/secret/data/registry/token | jq -r .data.data.value)
        echo "::add-mask::$REGISTRY_TOKEN"
        echo "REGISTRY_TOKEN=$REGISTRY_TOKEN" >> $GITHUB_ENV
    - name: Deploy
      run: docker login -u token -p $REGISTRY_TOKEN nexus.local:5000
```

## Marking the lab

- The deploy job reads a short-lived registry token through OIDC; no long-lived `REGISTRY_TOKEN` secret remains in the repository settings.
- The JWT claims (`iss`, `sub`, `aud`, `exp`) are documented in the lab notes.
- A job from another branch (run from a feature branch with no `environment:` key) is refused; the refusal appears in the OpenBao audit log at `/v1/sys/audit-log`.
