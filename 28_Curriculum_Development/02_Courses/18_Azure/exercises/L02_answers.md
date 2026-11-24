# C18-L02 Knowledge Check Answers

1. **b) App registration is global; SP is per-tenant** — The app registration is the global definition; the service principal is the tenant-local instance.
2. **c) Managed identity** — Managed identities have no stored credential; Azure manages the token exchange.
3. **b) Can be attached to multiple resources** — User-assigned MIs exist independently of any single resource and can be shared.
4. **c) Use a federated credential (OIDC)** — GitHub Actions can exchange an OIDC token for an Entra token with no stored secret.
