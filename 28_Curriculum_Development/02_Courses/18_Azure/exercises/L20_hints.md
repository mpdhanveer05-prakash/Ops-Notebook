---
lesson: C18-L20
type: hints
---

# L20 Hints — Troubleshooting: Brewbase will not start on the platform

**Q1 hint:** What does App Service use to know which port to forward HTTP traffic to? What is the default port for a Linux App Service? What app setting overrides it?

**Q2 hint:** What RBAC role allows an identity to read a Key Vault secret? Can App Service reach Key Vault if the Key Vault firewall blocks the outbound IP range used by App Service?

**Q3 hint:** The Functions host exposes an `/admin/` API. Which endpoint specifically returns host state? What does `state: Unhealthy` indicate about the host's initialization?

**Q4 hint:** A `401 Unauthorized` from ACR during image pull is an authentication failure, not a network failure. Which role on ACR grants pull-only access? Where is the role assigned?
