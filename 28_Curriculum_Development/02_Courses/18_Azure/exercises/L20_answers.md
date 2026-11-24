---
lesson: C18-L20
type: answers
---

# L20 Answers — Troubleshooting: Brewbase will not start on the platform

**Q1.** A Brewbase App Service returns HTTP 503 immediately after deployment. The app logs show no output. What is the most likely cause and how is it checked?

The most likely cause is that the container or process is listening on the wrong port. App Service routes traffic to the port specified by `WEBSITES_PORT` (or `PORT` on Linux). If the app binds to a port other than 80 (the default) and `WEBSITES_PORT` is not set, App Service cannot connect to the app. Check `WEBSITES_PORT` in the app settings and confirm the application's bind address matches.

**Q2.** A Key Vault reference in an App Service application setting shows status `Initializing` for more than 5 minutes. What are two causes?

1. The app's managed identity does not have the `Key Vault Secrets User` role on the Key Vault or the specific secret.
2. The Key Vault firewall is configured with "Selected networks" and the App Service's outbound IPs or VNet subnet are not in the allowed list.

**Q3.** An Azure Function app has the correct bindings but its host shows `Unhealthy` in the portal. What endpoint can be called to get the host status and what does the response contain?

The Functions host exposes `GET /admin/host/status` (requires the host key). The response contains the `state` field (`Running`, `Initialized`, `Unhealthy`), the host version, and a list of active function names. An unhealthy host usually indicates a binding configuration error or a missing dependency that prevents the host from initializing.

**Q4.** A Container Apps revision shows 0 running replicas and status `Failed`. The logs show `401 Unauthorized` during image pull. What is the fix?

The Container App's managed identity is missing the `AcrPull` role on the Azure Container Registry. Assign `AcrPull` to the Container App's system-assigned or user-assigned managed identity on the ACR resource scope.
