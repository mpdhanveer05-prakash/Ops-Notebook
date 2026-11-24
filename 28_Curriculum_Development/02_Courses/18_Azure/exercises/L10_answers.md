---
lesson: C18-L10
type: answers
---

# L10 Answers — Troubleshooting: Brewbase cannot reach its database

**Q1.** DNS inside the VNet resolves a PostgreSQL FQDN to its public IP. What is the most likely cause?

The private DNS zone `privatelink.postgres.database.azure.com` is not linked to the VNet. The VNet's resolver cannot find the private zone, so it falls back to Azure public DNS, which returns the public IP.

**Q2.** `test-ip-flow` shows "Deny" for outbound TCP from `10.10.2.4` to `10.10.3.5` on port 5432. What rule is likely responsible?

An NSG rule on either the source NIC/subnet (app-subnet's NSG outbound rules) or the destination subnet (data-nsg's inbound rules) is denying the traffic. Check both NSGs: a DenyAll at high priority (low number) can block before the specific allow rule is evaluated.

**Q3.** `az network private-endpoint show` returns a connection state of "Pending". What must happen to fix this?

The resource owner (the PostgreSQL Flexible Server in this case) must approve the private endpoint connection. Use `az network private-endpoint-connection approve` from the resource owner's context, or approve it in the Azure portal.

**Q4.** What does the five-step diagnosis sequence prevent?

It prevents wasted time diagnosing symptoms at the wrong layer. Without the sequence, an engineer might spend 30 minutes debugging NSG rules when the actual problem is a DNS zone not linked to the VNet (step 1). Following the sequence in order eliminates each possible layer before moving on.
