---
lesson: C18-L28
type: answers
---

# L28 Answers — Capstone game day: three faults in production

**Q1.** Fault 1: The orders API returns `403 Forbidden` for all requests that try to read a Key Vault secret. The managed identity and Key Vault reference both existed yesterday. What is the most likely cause?

The `Key Vault Secrets User` role assignment for the orders API's managed identity was removed from the Key Vault. This is an identity-layer fault. Verify with `az role assignment list --scope <kv-id> --assignee <oid>`. If no assignment exists for `Key Vault Secrets User`, re-create it.

**Q2.** Fault 2: All new connections to the PostgreSQL database time out. Existing connections are unaffected. SSH to the app VM succeeds. What layer should be investigated first?

Network layer. New connections time out but existing ones work, which is the signature of a firewall or NSG rule that blocks new TCP connections while stateful rules allow existing flows. Check the NSG on `data-subnet` for a recently added `DenyAll` inbound rule that overrides the allow rules.

**Q3.** Fault 3: The orders API cannot resolve `brewbase-dev-pg.postgres.database.azure.com`. `nslookup` from outside the VNet resolves it correctly to a public IP. What is the fault?

The private DNS zone `privatelink.postgres.database.azure.com` has lost its VNet link to `brewbase-dev-vnet`. Without the link, the VNet's resolver cannot find the private zone and falls back to public DNS, which returns the public IP. The public IP is unreachable because the server has public access disabled. Fix: re-create the VNet link with `az network private-dns link vnet create`.

**Q4.** After all three faults are injected simultaneously, what is the recommended diagnosis order and why?

1. **Network (DNS first)**: DNS failures block all connections; diagnosing auth or identity issues is impossible if the host cannot be resolved. Verify DNS resolution first.
2. **Network (NSG/firewall)**: After DNS resolves correctly, verify that TCP connections can reach the destination port using `test-ip-flow` or `nc`.
3. **Identity (Key Vault)**: Once the app can reach its dependencies, verify that managed identity role assignments are intact.

This order follows the bottom-up OSI model: resolve connectivity before diagnosing application-layer authentication.
