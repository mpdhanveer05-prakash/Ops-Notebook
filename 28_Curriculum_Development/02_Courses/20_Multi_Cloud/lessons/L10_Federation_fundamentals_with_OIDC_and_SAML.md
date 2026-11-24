---
id: C20-L10
title: "Federation fundamentals with OIDC and SAML"
course: C20
module: C20-M4
lesson_number: 10
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A workforce that spans multiple clouds needs one identity, not one per provider. Identity federation is the protocol layer that makes this possible: users log in once to an identity provider and are admitted to applications and cloud consoles without a second password. This lesson covers the two standards that dominate enterprise federation — OIDC and SAML — by running them in a local Keycloak instance, tracing the tokens and assertions they produce, and building the cloud-side trust that makes "single login for all clouds" work.

## 2. Prerequisites

- C17-L03: AWS IAM Identity Center and SSO concepts
- C18-L02: Azure Entra ID and Entra ID federation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain identity provider, service provider and relying party roles and the trust each holds
2. Trace an OIDC authorisation code flow with PKCE and a SAML SP-initiated login, and read the resulting tokens and assertions
3. Configure Keycloak as an identity provider for one OIDC application and one SAML application
4. Design workforce federation from one identity provider into several clouds with group-based access and SCIM provisioning

## 4. Conceptual explanation

### Identity provider and service provider trust

**Identity provider (IdP):** The authoritative source of identity — authenticates the user and issues tokens or assertions. Examples: Keycloak, Okta, Azure Entra ID, Google Workspace.

**Service provider (SP) / relying party (RP):** An application or cloud console that trusts the IdP and relies on its assertions. Examples: AWS IAM Identity Center, an app registered in GCP Workforce Identity Federation, Grafana.

**The trust relationship:**
- The SP trusts the IdP's signing key (JWKS endpoint for OIDC, X.509 certificate for SAML)
- The IdP trusts the SP's registered redirect URIs or Assertion Consumer Service URLs
- Neither party requires a user password exchange — the IdP authenticates, the SP accepts the proof

### OIDC authorisation code flow with PKCE

OIDC (OpenID Connect) is a thin identity layer on top of OAuth 2.0. The authorisation code flow with PKCE is the recommended flow for applications.

```
1. User hits /login on the app (relying party)
2. App generates PKCE: code_verifier (random) → code_challenge = SHA256(code_verifier)
3. App redirects browser to IdP with:
   ?response_type=code
   &client_id=brewbase-app
   &redirect_uri=https://app.brewbase.internal/callback
   &scope=openid email profile
   &code_challenge=<SHA256 hash>
   &code_challenge_method=S256
4. IdP authenticates the user (login form, MFA, etc.)
5. IdP redirects back to redirect_uri with ?code=<auth_code>
6. App sends code + code_verifier to IdP token endpoint (server-to-server)
7. IdP verifies PKCE, issues:
   - ID token (JWT): who the user is — sub, email, name, groups
   - Access token: authorises calls to APIs
   - Refresh token: exchange for new tokens without re-login
8. App validates the ID token signature against the IdP's JWKS, checks iss, aud, exp
```

**Key claims in an ID token:**
```json
{
  "iss": "https://keycloak.brewbase.internal/realms/brewbase",
  "sub": "a1b2c3d4-...",
  "aud": "brewbase-app",
  "exp": 1700000000,
  "email": "ana@brewbase.com",
  "groups": ["brewbase-engineers", "platform-team"]
}
```

### SAML SP-initiated login

SAML 2.0 is the older federation standard, still dominant in enterprise applications (Salesforce, Workday, legacy SaaS). It uses XML assertions instead of JWTs.

```
1. User accesses the SP (the application)
2. SP builds an AuthnRequest XML document, signs it, and redirects the user to the IdP's SSO URL
3. IdP authenticates the user
4. IdP sends a SAMLResponse (a signed XML document) to the SP's Assertion Consumer Service (ACS) URL via HTTP POST
5. SP validates the XML signature against the IdP's X.509 certificate
6. SP extracts attributes (NameID, email, groups) from the assertion
7. User is logged in
```

**When to use SAML vs OIDC:**
| Factor | OIDC | SAML |
|---|---|---|
| New integrations | Preferred | Use when SAML-only |
| Legacy enterprise apps | May not support | Standard |
| Token format | JSON JWT | XML |
| Mobile/SPA support | Native | Awkward |
| Cloud consoles (AWS, GCP, Azure) | Supported | Supported |

### Workforce federation into multiple clouds

**AWS IAM Identity Center:**
- Supports external IdP via SAML 2.0
- Configure IdP metadata in IAM Identity Center console
- Groups from SAML assertion map to IAM Identity Center groups → permission sets → account roles
- SCIM provisioning via AWS SCIM endpoint

**Google Cloud Workforce Identity Federation:**
- Supports external IdP via OIDC or SAML
- Workforce pools and providers map claims to IAM bindings
- Attribute conditions restrict access: `attribute.groups == "platform-team"`

**Azure Entra ID:**
- Supports external IdP via SAML or OIDC (Entra ID as SP)
- Or use Entra ID as the IdP itself and federate into AWS and GCP

### SCIM provisioning

SCIM (System for Cross-domain Identity Management) automatically pushes user and group changes from the IdP to the SP. Without SCIM, users are created on first login (JIT provisioning) but not deprovisioned when removed from the IdP — they retain access until the SP's session expires.

**SCIM flow:**
1. Admin removes a user from the IdP
2. IdP pushes DELETE /Users/{id} to the SP's SCIM endpoint
3. SP deactivates the user immediately
4. No waiting for session expiry

## 5. Architecture and working principles

```mermaid
sequenceDiagram
    participant U as User
    participant APP as Brewbase app\n(OIDC RP)
    participant KC as Keycloak\n(IdP)
    participant AWS as AWS IAM IC\n(SAML SP)

    Note over U,AWS: OIDC flow (Brewbase app)
    U->>APP: Access /dashboard
    APP->>U: Redirect to Keycloak + PKCE challenge
    U->>KC: Login (email + password)
    KC->>U: Redirect back with auth code
    U->>APP: Deliver auth code
    APP->>KC: Exchange code + verifier for tokens
    KC->>APP: ID token + access token
    APP->>U: Logged in (groups from ID token)

    Note over U,AWS: SAML flow (AWS Console)
    U->>AWS: Access AWS Console
    AWS->>U: Redirect to Keycloak SSO URL
    U->>KC: Authenticate (already logged in - SSO)
    KC->>U: POST SAMLResponse to AWS ACS
    U->>AWS: Deliver SAMLResponse
    AWS->>U: Console session (role from SAML groups)
```

## 6. Real-world engineering examples

**The group that wasn't in the token:** A fintech company federated their Okta to AWS IAM Identity Center. After a planned group restructure, engineers in the new `platform-v2` group could not access AWS. Investigation: the SAML assertion from Okta was not including the `platform-v2` group claim because the group-attribute mapping in the Okta SAML app had not been updated to include the new group. JWT debugger decoded the SAML assertion (base64 decode the SAMLResponse in browser developer tools) and showed the groups claim was missing. Fix: update the SAML attribute statement in Okta to include all relevant groups.

**The certificate that expired at 3 AM:** An e-commerce company's SAML signing certificate in their IdP expired. At 3 AM, all SPs that validated the certificate rejected the SAML assertions — meaning no one could log into any federated application. The company had no break-glass accounts in the SP; all logins required federation. The incident lasted 4 hours while the certificate was rotated and the SP metadata was updated. Lesson: (1) set an alert for certificates expiring within 60 days, (2) always maintain break-glass accounts in each cloud console that bypass federation.

**The SCIM that wasn't deprovisiong:** A healthcare company federated their Azure Entra ID to their internal Grafana. They configured JIT provisioning but not SCIM. When an employee left the company, their Entra ID account was deactivated — but Grafana retained their session for 7 days (the Grafana session timeout). During those 7 days, the former employee could still access Grafana if their session was active. The fix was to configure SCIM (Grafana supports it) so that account deactivation in Entra ID immediately deactivates the Grafana account.

## 7. Technical demonstration

```bash
# Run Keycloak with Docker Compose
cat > labs/LAB10_federation/docker-compose.yml << 'EOF'
services:
  keycloak:
    image: quay.io/keycloak/keycloak:26.0
    command: start-dev
    environment:
      KC_BOOTSTRAP_ADMIN_USERNAME: admin
      KC_BOOTSTRAP_ADMIN_PASSWORD: admin-secret
      KC_DB: dev-mem
    ports:
      - "8080:8080"

  # OIDC test app (a minimal Nginx + OAuth2 proxy)
  oauth2-proxy:
    image: quay.io/oauth2-proxy/oauth2-proxy:v7.7
    command:
      - --provider=oidc
      - --oidc-issuer-url=http://keycloak:8080/realms/brewbase
      - --client-id=brewbase-app
      - --client-secret=brewbase-secret
      - --redirect-url=http://localhost:4180/oauth2/callback
      - --email-domain=*
      - --cookie-secret=YWJjZGVmZ2hpamtsbW5vcA==
      - --upstream=http://backend:8080
    ports:
      - "4180:4180"
    depends_on:
      - keycloak
EOF

docker compose -f labs/LAB10_federation/docker-compose.yml up -d

# Wait for Keycloak to start
sleep 15

# Create the brewbase realm, groups and users via the Admin API
KC_URL="http://localhost:8080"

# Get admin token
TOKEN=$(curl -s -X POST "$KC_URL/realms/master/protocol/openid-connect/token" \
  -d "grant_type=password&username=admin&password=admin-secret&client_id=admin-cli" \
  | jq -r .access_token)

# Create realm
curl -s -X POST "$KC_URL/admin/realms" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"realm":"brewbase","enabled":true}'

# Create groups
for group in brewbase-engineers platform-team sre; do
  curl -s -X POST "$KC_URL/admin/realms/brewbase/groups" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"name\":\"$group\"}"
done

# Create a user and assign to platform-team
curl -s -X POST "$KC_URL/admin/realms/brewbase/users" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "username": "ana",
    "email": "ana@brewbase.com",
    "firstName": "Ana",
    "lastName": "Reyes",
    "enabled": true,
    "credentials": [{"type":"password","value":"password123","temporary":false}]
  }'

# Create OIDC client
curl -s -X POST "$KC_URL/admin/realms/brewbase/clients" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "clientId": "brewbase-app",
    "enabled": true,
    "protocol": "openid-connect",
    "redirectUris": ["http://localhost:4180/*"],
    "attributes": {"pkce.code.challenge.method": "S256"}
  }'

echo "Keycloak configured. Access at http://localhost:8080"
echo "Admin console: http://localhost:8080/admin"
echo "Test login at: http://localhost:4180"

# --- Inspect the ID token ---
# After logging in via the oauth2-proxy, inspect the token in browser DevTools
# Network tab → token endpoint → Response → id_token
# Decode at jwt.io to see claims including groups

# --- SAML test ---
# Download Keycloak's SAML IdP metadata for use with AWS or a local SP:
curl -s http://localhost:8080/realms/brewbase/protocol/saml/descriptor > \
  labs/LAB10_federation/keycloak-saml-metadata.xml

echo "SAML metadata written to labs/LAB10_federation/keycloak-saml-metadata.xml"
```

## 8. Hands-on lab

See [labs/LAB10_one_login/README.md](../labs/LAB10_one_login/README.md).

**Goal:** Run Keycloak; create the Brewbase realm, groups and users; federate Grafana over OIDC with group-based role mapping; configure a sample SAML service provider; inspect the ID token and SAML assertion; test group-based access from both applications.

**Success criteria:**
- User `ana` (member of `platform-team`) can access Grafana as an Admin via OIDC
- User `mike` (member of `brewbase-engineers`) can access Grafana as a Viewer
- SAML assertion decoded and shows groups claim
- ID token decoded and shows `iss`, `sub`, `aud`, `email`, `groups` claims
- A user removed from `platform-team` in Keycloak loses Admin access on next Grafana login

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Groups not in token | User authenticated but has no access; group-based roles not assigned | Ensure groups are added as a token claim in Keycloak client scope; check "Add to ID token" is enabled |
| Wrong `aud` claim | SP rejects the token with "invalid audience" | The SP's client ID must exactly match the `aud` in the token; check the OIDC client ID in Keycloak |
| Redirect URI mismatch | "redirect_uri mismatch" error | The redirect URI in the authorization request must exactly match a registered URI in Keycloak |
| SAML certificate expired | SP rejects all logins | Rotate the SAML signing certificate in Keycloak and update the SP's metadata |
| Clock skew | "Token is expired" or "Token not yet valid" | Synchronize NTP on the IdP and SP servers; a 30-second skew can break SAML assertions |

## 10. Best practices

1. **Maintain break-glass accounts in every cloud console** — federation failures (certificate expiry, IdP outage) lock everyone out; break-glass accounts with password-only access bypass federation.
2. **Enable SCIM provisioning wherever available** — JIT provisioning is a security risk; departed users retain access until session expiry without SCIM.
3. **Alert on certificates expiring within 60 days** — SAML signing certificate expiry is the most common cause of complete federation failures.
4. **Use PKCE for all OIDC flows** — PKCE prevents authorization code interception attacks; it is mandatory for public clients and best practice for all clients.
5. **Never trust the ID token's `groups` claim from an untrusted source** — if the IdP is controlled by a third party or is a downstream claim from another IdP, verify the group membership against an authoritative source.

## 11. Knowledge check

1. In an OIDC authorisation code flow, the purpose of PKCE is to:
   a) Encrypt the ID token so only the client can read it
   b) Prevent an attacker who intercepts the authorization code from exchanging it for tokens without the original client's code_verifier
   c) Increase the length of the access token to improve security
   d) Allow the client to skip the token endpoint and use the authorization code directly

2. The difference between an ID token and an access token in OIDC is:
   a) ID tokens are longer than access tokens
   b) ID tokens identify the user (who you are); access tokens authorise API calls (what you can do)
   c) Access tokens are only used for SAML flows; ID tokens are for OIDC
   d) They are interchangeable; either can be used for any purpose

3. SCIM provisioning solves the problem of:
   a) Users not being able to log in with SAML
   b) Former employees retaining access to SPs after being removed from the IdP, because deprovisioning is not propagated without SCIM
   c) Clock skew between IdP and SP servers
   d) Groups not appearing in the SAML assertion

4. A workforce federation design that uses one Keycloak as IdP for AWS IAM Identity Center and GCP Workforce Identity Federation means:
   a) Users log in to Keycloak once and have sessions in both clouds; removing the user from Keycloak (with SCIM) deactivates access in both
   b) Users need separate passwords for AWS and GCP, but managed in one place
   c) AWS and GCP share the same IAM policies
   d) Keycloak must be deployed in both AWS and GCP for it to work

**Answers:** 1-b, 2-b, 3-b, 4-a

## 12. Practical assignment

1. Extend the lab to add a second group `brewbase-sre` and configure Grafana to give that group the `Editor` role. Write the Keycloak group-to-role mapping configuration as Terraform using the Keycloak provider.
2. Research SCIM endpoint support in AWS IAM Identity Center and Google Cloud (Workforce Identity Federation or Google Workspace). What is the SCIM base URL for each? What SCIM operations do they support (GET, POST, PATCH, DELETE for Users and Groups)?
3. Write a federation design document for Brewbase that spans one on-premises Keycloak IdP, AWS IAM Identity Center, and GCP Workforce Identity Federation. Include: IdP metadata configuration, group-to-role mappings in each cloud, SCIM provisioning configuration, break-glass account strategy, certificate rotation procedure.

## 13. Lesson summary

OIDC and SAML are the two standards for identity federation. OIDC uses JWTs and is preferred for new integrations; SAML uses XML and is required for most enterprise and legacy applications. In both protocols, the identity provider authenticates the user and issues proof (token or assertion); the service provider trusts the IdP's signing material and extracts group and role claims. PKCE is required for OIDC to prevent code interception. SCIM deprovisioning is essential — JIT provisioning leaves departed users with access after removal from the IdP. Break-glass accounts in every cloud console protect against IdP outages. Certificate expiry is the most common cause of complete federation failures; alert at 60 days.

## 14. Further learning

- [Keycloak documentation](https://www.keycloak.org/documentation) — realm, client and federation configuration
- [OpenID Connect Core 1.0](https://openid.net/specs/openid-connect-core-1_0.html) — the OIDC specification
- [SAML 2.0 Web Browser SSO Profile](https://docs.oasis-open.org/security/saml/v2.0/saml-profiles-2.0-os.pdf) — SAML specification
- [jwt.io](https://jwt.io/) — interactive JWT decoder
- [SAML decoder (samltool.com)](https://www.samltool.com/decode.php) — base64 decode and format SAML assertions
- [AWS IAM Identity Center SCIM guide](https://docs.aws.amazon.com/singlesignon/latest/userguide/provision-automatically.html) — SCIM configuration
