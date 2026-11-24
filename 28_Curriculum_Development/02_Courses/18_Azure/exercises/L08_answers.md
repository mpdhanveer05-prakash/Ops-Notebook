---
lesson: C18-L08
type: answers
---

# L08 Answers — Private Link, private endpoints and private DNS

**Q1.** What is the key difference between a service endpoint and a private endpoint?

A service endpoint extends the VNet's identity to a PaaS service's public endpoint (the traffic still leaves to a public IP, but only from the VNet's subnet). A private endpoint creates a private IP address within the VNet that maps to the specific PaaS resource; the traffic never leaves the VNet.

**Q2.** A storage account is behind a private endpoint. The app resolves `brewbasedevstorage.blob.core.windows.net` to `20.42.1.100` (a public IP). What is wrong?

The private DNS zone `privatelink.blob.core.windows.net` is not linked to the VNet the app is in. The resolver falls back to the public Azure DNS, which returns the public IP. Fix: `az network private-dns link vnet create` to link the zone to the VNet.

**Q3.** What is the purpose of a DNS zone group on a private endpoint?

A DNS zone group automatically creates the DNS A record in the private DNS zone when the private endpoint is provisioned, and removes it when the endpoint is deleted. Without a zone group, the A record must be managed manually.

**Q4.** What does "disabling public network access" on a PaaS resource mean operationally?

No traffic can reach the resource's public endpoint, including from Azure-managed services that do not use the private endpoint, Cloud Shell, and any tool not running inside the VNet. Only traffic through the private endpoint's NIC in the VNet can reach the resource.
