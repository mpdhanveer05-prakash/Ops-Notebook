---
lesson: C18-L16
type: answers
---

# L16 Answers — App Service for the Brewbase inventory API

**Q1.** What App Service plan tier is required to use VNet integration?

Standard (S1 and above) and Premium tiers support regional VNet integration. The Free and Shared tiers do not. For Brewbase, the inventory API uses Premium P1v3 to enable VNet integration so that outbound connections to the data-subnet reach the PostgreSQL private endpoint.

**Q2.** A developer sets `CONNECTIONSTRINGS__DEFAULT` as an application setting in App Service. The .NET application reads from `IConfiguration`. Where does this value appear in the configuration hierarchy?

App Service injects connection strings under the `ConnectionStrings` prefix in the .NET configuration system. `CONNECTIONSTRINGS__DEFAULT` is exposed as `ConnectionStrings:Default`. It overrides values from `appsettings.json` because environment variables have higher precedence in the .NET configuration hierarchy.

**Q3.** What is a Key Vault reference in App Service, and why does it prevent secrets from being stored in app settings?

A Key Vault reference is an application setting whose value is `@Microsoft.KeyVault(SecretUri=...)`. App Service resolves the reference at runtime using its managed identity, fetches the secret from Key Vault, and injects the plaintext value into the process environment. The actual secret value never appears in the App Service configuration UI or API, so it cannot be leaked via a portal screenshot or configuration export.

**Q4.** How do deployment slots enable zero-downtime deployments for the Brewbase inventory API?

A staging slot runs the new version. After warm-up (health checks pass), a slot swap atomically swaps the routing configuration between staging and production. Traffic instantly shifts to the new version with no restart of the production slot. If the new version has a defect, a second swap reverts to the previous version in seconds.
