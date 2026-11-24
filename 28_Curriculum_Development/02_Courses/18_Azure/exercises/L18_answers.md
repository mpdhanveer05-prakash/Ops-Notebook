---
lesson: C18-L18
type: answers
---

# L18 Answers — Container Registry and Container Apps

**Q1.** What is the difference between ACR Basic, Standard, and Premium tiers?

Basic provides 10 GB storage and low throughput, suitable for development. Standard increases storage to 100 GB and adds webhooks. Premium adds geo-replication, private endpoints, dedicated throughput, and content trust. Brewbase uses Standard for the dev registry because private endpoints are only available on Premium.

**Q2.** A Container App revision shows status `Failed`. What two commands are used to diagnose the failure?

1. `az containerapp revision show` to view the revision's provisioning state and replica count.
2. `az containerapp logs show --revision <name>` to retrieve the container's stdout/stderr output from the failed replica.

**Q3.** How does traffic splitting between revisions work in Container Apps, and when would Brewbase use it?

Traffic weights are assigned per revision and must sum to 100%. For example, 90% to the current revision and 10% to a new revision. Brewbase uses traffic splitting during canary releases: a new version of the orders API is deployed as a new revision receiving 10% of traffic, monitored for error rates, then gradually increased to 100% before the old revision is set to 0%.

**Q4.** What RBAC role must the Container App's managed identity have on the ACR, and why is it required?

The `AcrPull` role on the Azure Container Registry. Container Apps uses the managed identity to authenticate to ACR when pulling the container image. Without this role assignment, the image pull fails with an authorization error and the revision cannot start.
