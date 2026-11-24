---
id: C20-L12
title: "Troubleshooting: federation that denies everyone, or admits anyone"
course: C20
module: C20-M4
lesson_number: 12
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

Federation failures come in two flavours that are equally dangerous: the IdP that denies everyone (a misconfiguration that locks all users out), and the IdP that admits someone it should not (an over-broad trust condition). This lesson starts from a broken Keycloak environment with four injected faults and a misconfigured trust condition, and teaches the diagnostic method for each. The lesson ends with a federation review checklist and an incident note.

## 2. Prerequisites

- C20-L11: Workload identity federation across clouds
- C20-L10: Federation fundamentals with OIDC and SAML

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose federation failures caused by audience, issuer, clock and signing-key problems
2. Detect trust conditions that are too broad and tighten them without breaking legitimate access
3. Write a federation review checklist

## 4. Conceptual explanation

### Fault 1: Audience mismatch

Symptom: The SP rejects all tokens with `invalid_audience` or `token is not valid for this service`.

Cause: The `aud` claim in the token does not match the expected audience configured in the SP.

Diagnosis:
```bash
# Decode the ID token (base64 decode the payload section)
TOKEN=$(curl -s -X POST http://localhost:8080/realms/brewbase/protocol/openid-connect/token \
  -d "grant_type=password&username=ana&password=password123&client_id=brewbase-app&client_secret=secret" \
  | jq -r .id_token)
echo "$TOKEN" | cut -d. -f2 | base64 -d 2>/dev/null | jq .aud
# Expected: "brewbase-app"
# If wrong: the client_id used to request the token must match the aud the SP expects
```

Fix: Ensure the `client_id` in the OIDC client matches the `aud` the SP is configured to accept. If the SP was configured with `expected_audience: brewbase-grafana` but the token's `aud` is `brewbase-app`, either rename the OIDC client or update the SP's expected audience.

### Fault 2: Rotated signing key not yet trusted

Symptom: Tokens are valid JWTs but SPs return `signature verification failed` after a key rotation.

Cause: The IdP rotated its signing keys. The SP cached the old JWKS and has not yet downloaded the new keys.

Diagnosis:
```bash
# Check the IdP's current JWKS
curl http://localhost:8080/realms/brewbase/protocol/openid-connect/certs | jq .keys[].kid

# Decode the token header to see which key was used to sign it
echo "$TOKEN" | cut -d. -f1 | base64 -d 2>/dev/null | jq .kid
# If the kid in the token is not in the SP's cached JWKS: the SP needs to refresh
```

Fix: Force the SP to refresh its JWKS cache. Some SPs do this automatically within minutes; others require a configuration reload. If the SP allows configuring the JWKS cache duration, set it to 60 minutes or less.

### Fault 3: Expired SAML signing certificate

Symptom: All SAML logins fail suddenly. The error typically says `invalid signature` or `certificate validation failed`.

Diagnosis:
```bash
# Download and inspect the SAML metadata
curl http://localhost:8080/realms/brewbase/protocol/saml/descriptor \
  | xmllint --format - \
  | grep -A2 "ds:X509Certificate"

# Decode the certificate (base64 → PEM → openssl)
echo "-----BEGIN CERTIFICATE-----
<paste cert from metadata>
-----END CERTIFICATE-----" | openssl x509 -noout -dates
# Check notAfter
```

Fix: Rotate the SAML signing certificate in Keycloak. Export the new certificate, update the SP's metadata. Coordinate the certificate rotation to minimise downtime — update the SP's metadata before the old certificate expires, then switch signing to the new certificate.

### Fault 4: Wildcard subject condition admitting a foreign workload

Symptom: A workload from an unexpected source (a different repository, a different environment) succeeds in obtaining credentials it should not have.

Diagnosis:
```bash
# Review the trust conditions on the IAM role or workload identity pool
aws iam get-role --role-name brewbase-ci-role \
  | jq '.Role.AssumeRolePolicyDocument.Statement[].Condition'

# Look for wildcards or overly broad conditions:
# BAD: "repo:brewbase/*"  — admits all repos in the org
# BAD: "ref:refs/heads/*" — admits all branches
# GOOD: "repo:brewbase/platform:ref:refs/heads/main"
```

Fix: Tighten the condition to the specific repository and branch. Test before applying in production: add a negative test workflow that verifies the feature branch is denied.

### Clock skew and token lifetime

Tokens include `iat` (issued at), `exp` (expires at), and `nbf` (not before) claims. The SP validates these against its own clock. If the IdP and SP clocks differ by more than the token's skew tolerance (usually 30–60 seconds), tokens that are technically valid are rejected.

```bash
# Check clock synchronisation on IdP and SP
timedatectl show --property=NTPSynchronized

# Decode token and compare iat/exp with current time
echo "$TOKEN" | cut -d. -f2 | base64 -d 2>/dev/null | jq '{iat, exp, now: now | todate}'
```

Fix: Synchronise NTP on both servers. Most federation implementations allow a configurable clock skew tolerance (typically ±5 minutes).

## 5. Architecture and working principles

```mermaid
flowchart TD
    SYMPTOM["All logins fail\nor unexpected access"]

    C1{Token\naudience\nmatch?}
    C1_NO[Fault 1:\naud mismatch —\ncheck client_id vs SP config]
    C1_YES[Audience OK]

    C2{Token\nsignature\nvalid?}
    C2_NO[Fault 2 or 3:\nJWKS cache stale\nor SAML cert expired]
    C2_YES[Signature OK]

    C3{Token\nnot expired\nor premature?}
    C3_NO[Clock skew —\nsync NTP]
    C3_YES[Clock OK]

    C4{Trust\ncondition\ntoo broad?}
    C4_YES[Fault 4:\nTighten subject\ncondition]
    C4_NO[All checks OK:\ncheck attribute/group mapping]

    SYMPTOM -->|Login denied| C1
    SYMPTOM -->|Wrong access| C4
    C1 -- No --> C1_NO
    C1 -- Yes --> C1_YES
    C1_YES --> C2
    C2 -- No --> C2_NO
    C2 -- Yes --> C2_YES
    C2_YES --> C3
    C3 -- No --> C3_NO
    C3 -- Yes --> C3_YES
    C3_YES --> C4

    style SYMPTOM fill:#ea4335,color:#fff
    style C1_NO fill:#fbbc04,color:#000
    style C2_NO fill:#fbbc04,color:#000
    style C3_NO fill:#fbbc04,color:#000
    style C4_YES fill:#ea4335,color:#fff
    style C4_NO fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The audience that nobody checked:** An e-commerce company configured Grafana with an OIDC client. The Grafana config file said `client_id = grafana`. The Keycloak client was named `grafana-prod`. The `aud` in the token was `grafana-prod`. Grafana expected `grafana`. Every login attempt returned `token is not valid for this service`. The fix was a one-character-sequence change in the Grafana config. The incident lasted 45 minutes because the engineer's first instinct was to check the Grafana RBAC configuration, not the token claims.

**The key rotation that locked out 500 users:** A company's Okta account rotated its JWKS signing keys automatically (a security best practice). Their internal apps, which validated Okta tokens, all used hardcoded public keys instead of fetching from the JWKS endpoint. After rotation, all apps rejected every token. The fix required deploying config changes to 23 apps simultaneously. Post-incident requirement: all apps must fetch JWKS dynamically and implement JWKS caching with refresh, never hardcode keys.

**The trust condition that was open for a year:** A security audit of a startup's AWS account found that the CI role's trust policy had `"token.actions.githubusercontent.com:sub": "repo:*"`. Any GitHub Actions workflow from any public or private repository in the world could have assumed the role. The company had been in this state for 14 months. No misuse was detected in CloudTrail — but it was an open door. The fix was immediate: narrow the condition to the exact repository. The retrospective added a quarterly IAM trust condition review to the security checklist.

## 7. Technical demonstration

```bash
# This lab starts from a broken Keycloak environment
bash labs/LAB12_federation_broken/setup_broken_state.sh

# --- DIAGNOSE FAULT 1: Audience mismatch ---
# Get a token and decode the aud claim
KC_URL="http://localhost:8080"
TOKEN=$(curl -s -X POST "$KC_URL/realms/brewbase/protocol/openid-connect/token" \
  -d "grant_type=password&username=ana&password=password123&client_id=brewbase-app&client_secret=$(cat labs/LAB12_federation_broken/client_secret)" \
  | jq -r .id_token)

echo "Token aud:"
echo "$TOKEN" | cut -d. -f2 | base64 -d 2>/dev/null | jq .aud

# If aud != expected value for the SP: fix client_id or SP expected audience

# --- DIAGNOSE FAULT 2: Rotated signing key ---
echo "Token kid (signing key ID):"
echo "$TOKEN" | cut -d. -f1 | base64 -d 2>/dev/null | jq .kid

echo "IdP's current JWKS kids:"
curl -s "$KC_URL/realms/brewbase/protocol/openid-connect/certs" | jq '.keys[].kid'

# If the token's kid is not in the JWKS: the SP has a stale cached key

# --- DIAGNOSE FAULT 3: Expired SAML certificate ---
SAML_CERT=$(curl -s "$KC_URL/realms/brewbase/protocol/saml/descriptor" \
  | python3 -c "
import sys, re
xml = sys.stdin.read()
cert = re.search(r'<ds:X509Certificate>(.*?)</ds:X509Certificate>', xml, re.DOTALL)
if cert: print(cert.group(1).strip())
")

echo "-----BEGIN CERTIFICATE-----
$SAML_CERT
-----END CERTIFICATE-----" | openssl x509 -noout -enddate 2>/dev/null

# --- DIAGNOSE FAULT 4: Wildcard trust condition ---
# Check the simulated workload identity trust conditions
cat labs/LAB12_federation_broken/trust_conditions.json | jq .

# Look for: "sub": "repo:*" or "ref": "refs/heads/*"
# Fix: replace with specific values

# --- FIX ALL FAULTS ---
# 1. Fix audience: update Keycloak client ID to match SP's expected aud
# 2. Fix signing key: rotate keys in Keycloak and force JWKS refresh in Grafana
# 3. Fix SAML cert: generate new cert in Keycloak, update SP metadata
# 4. Fix trust condition: narrow to exact repo and branch

# --- VERIFY ---
# After fixes: all legitimate logins succeed
TOKEN_AFTER=$(curl -s -X POST "$KC_URL/realms/brewbase/protocol/openid-connect/token" \
  -d "grant_type=password&username=ana&password=password123&client_id=grafana-prod&client_secret=$(cat labs/LAB12_federation_broken/new_client_secret)" \
  | jq -r .id_token)

echo "Verification - token claims:"
echo "$TOKEN_AFTER" | cut -d. -f2 | base64 -d 2>/dev/null | jq '{aud, iss, sub, exp}'
```

## 8. Hands-on lab

See [labs/LAB12_federation_broken/README.md](../labs/LAB12_federation_broken/README.md).

**Setup:** A setup script configures Keycloak and a local token-exchange service with four faults: wrong audience, stale JWKS cache, expired SAML certificate, and a wildcard subject condition that admits a foreign workload.

**Goal:** Starting from "nobody can log in" and "one stranger can log in", diagnose all four faults, restore legitimate access, close the over-broad trust condition, and write an incident note.

**Success criteria:**
- User `ana` can log in and access Grafana with correct role
- User `stranger` (from an unauthorised source) is denied
- Incident note identifies each fault, its root cause, and the preventive control
- Federation review checklist written with 8+ items

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Assuming the problem is the application | Hours debugging Grafana config while `aud` is wrong in the token | Always decode the token first; the claims tell you where the fault is |
| Hardcoding JWKS public keys | Key rotation breaks all integrations | Always fetch JWKS dynamically from the IdP's well-known endpoint |
| Fixing the SP without coordinating the cert rotation | Brief login outage during the switchover | Rotate the cert, update SP metadata, then switch signing — coordinate the timing |
| Narrowing the trust condition without testing | Legitimate pipelines break | Always test the positive case after narrowing; add a negative test |

## 10. Best practices

1. **Alert on SAML signing certificate expiry at 60 days** — the most common cause of complete federation outages; a calendar reminder is not enough.
2. **Fetch JWKS dynamically, never hardcode keys** — key rotation is a standard security practice; hardcoded keys make it a production incident.
3. **Decode the token before debugging the application** — the token's `aud`, `iss`, `exp`, and `sub` claims immediately narrow the fault.
4. **Conduct a quarterly trust condition review** — over-broad conditions accumulated over time; a scheduled review catches them before an auditor does.
5. **Test both the positive and negative case in CI** — a trust condition that only the right pipeline can use must be verified with a test that the wrong pipeline is denied.

## 11. Knowledge check

1. A SP returns `invalid_audience` for every token. The first diagnostic step is:
   a) Check the SP's network firewall rules
   b) Decode the token and compare the `aud` claim with the SP's configured expected audience
   c) Rotate the IdP's signing certificates
   d) Restart the SP

2. After an IdP rotates its JWKS signing keys, SPs that cached the old keys will:
   a) Automatically update their cached keys within 1 second
   b) Reject tokens signed with the new key until their cache expires and they download the updated JWKS
   c) Continue accepting tokens signed with both old and new keys indefinitely
   d) Lock all users out permanently until their configuration is manually updated

3. The correct prevention for SAML signing certificate expiry lockouts is:
   a) Never rotate SAML signing certificates
   b) Alert on certificates expiring within 60 days; coordinate rotation with SP metadata updates
   c) Store a backup of the private key so it can be restored if the certificate expires
   d) Switch from SAML to OIDC, which does not use certificates

4. A trust condition of `"sub": "repo:brewbase/*"` for AWS workload identity is dangerous because:
   a) The `*` is not a valid wildcard in AWS IAM conditions
   b) It admits any GitHub Actions workflow from any repository under the `brewbase` org, including forks by external contributors
   c) It restricts access to only one repository instead of all required repositories
   d) It does not check the audience claim, allowing non-GitHub identity providers

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build a script (`audit_federation.sh`) that checks: (a) SAML certificate expiry from the IdP's metadata endpoint, (b) OIDC JWKS key IDs from the IdP's well-known endpoint, (c) AWS IAM role trust policies for wildcard subject conditions. The script should exit non-zero and print a warning for each finding.
2. Write a federation review checklist with at least 10 items covering: audience configuration, issuer URLs, certificate expiry, trust condition breadth, SCIM provisioning, break-glass accounts, clock synchronisation, session duration, group mapping, and monitoring.
3. Research the difference between `nbf` (not before) and `iat` (issued at) claims in JWT. When would a valid token be rejected because of `nbf`? How much clock skew can cause this?

## 13. Lesson summary

Federation failures split into two categories: lockouts (everyone denied) and over-access (wrong workload admitted). Lockouts are caused by audience mismatches (wrong `aud` claim), stale JWKS caches after key rotation, expired SAML signing certificates, or clock skew. The diagnostic method starts with decoding the token — the `aud`, `kid`, `exp`, and `iss` claims immediately identify the fault category. Over-access is caused by overly broad trust conditions (wildcards in `sub`); quarterly trust condition reviews catch these before they are exploited. Alert on SAML certificate expiry at 60 days. Fetch JWKS dynamically; never hardcode keys. Maintain break-glass accounts that bypass federation.

## 14. Further learning

- [jwt.io](https://jwt.io/) — decode JWTs interactively
- [SAML Tracer browser extension](https://addons.mozilla.org/en-US/firefox/addon/saml-tracer/) — inspect SAML flows in the browser
- [Keycloak troubleshooting guide](https://www.keycloak.org/docs/latest/server_admin/#troubleshooting) — event logs and diagnostics
- [AWS IAM: Troubleshooting OIDC federation](https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot_iam-s3.html)
- [OpenID Connect Discovery](https://openid.net/specs/openid-connect-discovery-1_0.html) — well-known endpoint specification
