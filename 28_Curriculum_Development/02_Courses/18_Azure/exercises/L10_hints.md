---
lesson: C18-L10
type: hints
---

# L10 Hints — Troubleshooting: Brewbase cannot reach its database

**Q1 hint:** Run `nslookup brewbase-dev-pg.postgres.database.azure.com` from inside the VNet. What should the result be for a correctly configured private endpoint?

**Q2 hint:** NSG rules are evaluated in priority order (lowest number first). What priority would a DenyAll rule need to be to block before a specific allow rule at priority 200?

**Q3 hint:** Who is the "resource owner" for a PostgreSQL Flexible Server? Run `az network private-endpoint show --query privateLinkServiceConnections[].privateLinkServiceConnectionState` to see the current state.

**Q4 hint:** What tools does each step use? Can you skip step 1 and go straight to step 3 if you are "pretty sure" it is an NSG issue?
