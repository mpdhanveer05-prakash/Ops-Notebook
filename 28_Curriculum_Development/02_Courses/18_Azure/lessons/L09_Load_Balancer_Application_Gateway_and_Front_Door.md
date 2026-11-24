---
id: C18-L09
title: "Load Balancer, Application Gateway and Front Door"
course: C18
module: C18-M2
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

Azure has four load-balancing services: Azure Load Balancer (L4), Application Gateway (L7), Front Door (global L7), and Traffic Manager (DNS-based). Each solves a different tier of the Brewbase architecture. This lesson maps each service to its use case, explains when to combine them, and deploys a Standard Load Balancer in front of the Brewbase web tier.

## 2. Prerequisites

- Completed L06-L08 (VNet with subnets and NSGs)
- Contributor on `app-rg` and `network-rg`

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Choose the right Azure load-balancing service for a given scenario
2. Create a Standard Load Balancer with a backend pool, health probe, and load balancing rule
3. Explain Application Gateway's WAF and SSL termination features
4. Describe how Front Door enables global HTTP acceleration
5. Deploy a zone-redundant load balancer for the Brewbase web tier

## 4. Conceptual explanation

### Choosing the right service

```
L4 (TCP/UDP)                   → Azure Load Balancer
L7 (HTTP/HTTPS) within region  → Application Gateway
L7 (HTTP/HTTPS) global         → Azure Front Door
DNS-based failover              → Traffic Manager
```

For Brewbase:
- **Standard Load Balancer** in front of web-tier VMs (L4, internal or public)
- **Application Gateway** with WAF for HTTPS termination and path-based routing to orders-api vs inventory-api
- **Front Door** in production for global acceleration and CDN; not needed for dev

### Standard Load Balancer components

| Component | Purpose |
|---|---|
| **Frontend IP** | Public or private IP clients connect to |
| **Backend pool** | VMs or scale set instances receiving traffic |
| **Health probe** | HTTP or TCP check; unhealthy backends removed |
| **Load balancing rule** | Maps frontend port → backend port with protocol |
| **Outbound rule** | Configures SNAT for backend pool egress (use NAT Gateway instead) |

### Application Gateway components

- **Listener** — HTTPS on port 443 with SSL certificate (or HTTP redirect)
- **Backend pool** — App Service, Container Apps, VMs, or FQDNs
- **HTTP settings** — Protocol, port, cookie affinity, connection draining
- **Routing rule** — Listener + backend pool + HTTP settings
- **WAF policy** — OWASP rule sets; custom rules

## 5. Architecture and working principles

```mermaid
%% C18-D07 — Choosing among Azure load-balancing services
graph TD
    Internet --> FD[Azure Front Door\nGlobal CDN + WAF]
    FD --> AG[Application Gateway\nSSL termination + path routing\neastus]
    AG -->|/api/orders| OrdersApp[orders-api\nContainer Apps]
    AG -->|/api/inventory| InventoryApp[inventory-api\nApp Service]
    AG -->|/| WebApp[Frontend\nStatic web app]
    LB[Standard Load Balancer\nInternal] --> WebVMs[Web tier VMs]
    WebVMs --> OrdersApp
```

## 6. Real-world engineering examples

**Health probe precision:** A retailer used a TCP health probe on port 80 instead of an HTTP probe. After a code deploy, the web server still accepted TCP connections but returned 500 errors. The LB never marked the backend unhealthy. Switching to an HTTP probe checking `/health` returned 200 only when the app was truly ready, causing the LB to drain and redirect traffic during deploys.

**WAF false positive:** An e-commerce company deployed Application Gateway with WAF in Prevention mode and immediately blocked a valid admin POST request (the payload contained SQL-like strings in a product description). The fix: switch WAF to Detection mode, review logs, add a custom rule to exclude the specific URL pattern, then re-enable Prevention.

**Brewbase context:** Application Gateway with WAF handles HTTPS termination for all Brewbase APIs. Path-based routing sends `/api/orders` to the orders-api Container App and `/api/inventory` to the inventory-api App Service.

## 7. Technical demonstration

```bash
RG_APP="brewbase-dev-app-rg"
RG_NET="brewbase-dev-network-rg"
LOC="eastus"

# 1. Create a public IP for the load balancer
az network public-ip create \
  --resource-group $RG_NET \
  --name brewbase-dev-lb-pip \
  --sku Standard --allocation-method Static \
  --zone 1 2 3 --location $LOC \
  --tags env=dev team=platform project=brewbase

# 2. Create Standard Load Balancer
az network lb create \
  --resource-group $RG_APP \
  --name brewbase-dev-lb \
  --sku Standard \
  --frontend-ip-name brewbase-dev-lb-fe \
  --public-ip-address brewbase-dev-lb-pip \
  --backend-pool-name brewbase-web-pool \
  --location $LOC \
  --tags env=dev team=platform project=brewbase

# 3. Add HTTP health probe
az network lb probe create \
  --resource-group $RG_APP \
  --lb-name brewbase-dev-lb \
  --name http-health-probe \
  --protocol Http --port 80 --path "/health" \
  --interval 15 --threshold 2

# 4. Add load balancing rule
az network lb rule create \
  --resource-group $RG_APP \
  --lb-name brewbase-dev-lb \
  --name http-rule \
  --frontend-ip-name brewbase-dev-lb-fe \
  --backend-pool-name brewbase-web-pool \
  --probe-name http-health-probe \
  --protocol Tcp \
  --frontend-port 80 --backend-port 80

# 5. Verify
az network lb show --resource-group $RG_APP --name brewbase-dev-lb \
  --query "{name:name,sku:sku.name,frontendIps:frontendIPConfigurations[].name}" -o table
```

## 8. Hands-on lab

See [labs/LAB09_Brewbase_web_behind_a_zone-redundant_Standard_Load_Balancer/README.md](../labs/LAB09_Brewbase_web_behind_a_zone-redundant_Standard_Load_Balancer/README.md).

**Goal:** Create a zone-redundant Standard Load Balancer, configure a backend pool and health probe, and add two test VMs to verify traffic distribution.

**Success criteria:**
- LB frontend IP responds on port 80
- Removing one backend VM from the pool stops traffic to it within one probe interval
- Both VMs receive traffic in a 50/50 distribution (confirmed via access logs)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Basic SKU instead of Standard | Cannot use zones or Standard IPs | Delete and recreate; SKU cannot be changed after creation |
| Health probe path returns non-200 | All backends marked unhealthy; no traffic | Fix the application's health endpoint to return 200 |
| NSG blocking LB health probes | All backends unhealthy | Add NSG rule allowing source `AzureLoadBalancer` on probe port |
| Backend VMs in wrong subnet | Traffic routed incorrectly | Backend pool members must be in the VNet |
| WAF in Prevention mode too early | Legitimate traffic blocked | Start in Detection mode; review logs before switching |

## 10. Best practices

1. **Always use Standard SKU** — Basic SKU lacks zone support, is being retired, and cannot use Standard public IPs.
2. **HTTP health probe over TCP** — an HTTP probe validates the application is responding correctly, not just that the port is open.
3. **Allow `AzureLoadBalancer` service tag in NSGs** — health probes come from `168.63.129.16`; the service tag covers it.
4. **Zone-redundant frontend** — a frontend IP spread across zones 1-2-3 survives a zone failure.
5. **Front Door for global Brewbase** — once the app is production-ready, add Front Door for CDN caching, WAF, and automatic failover to the DR region.

## 11. Knowledge check

1. Which Azure load-balancing service operates at Layer 7 (HTTP/HTTPS) within a single region?
   a) Azure Load Balancer  b) Traffic Manager  c) Application Gateway  d) NAT Gateway

2. An NSG must allow which source address for LB health probes to work?
   a) `Internet`  b) `VirtualNetwork`  c) `AzureLoadBalancer`  d) `10.10.0.0/16`

3. Application Gateway WAF should initially be deployed in which mode?
   a) Prevention  b) Detection  c) Audit  d) Transparent

4. Standard Load Balancer and Basic Load Balancer: which supports availability zones?
   a) Basic  b) Standard  c) Both  d) Neither

**Answers:** 1-c, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Add a custom HTTP health probe checking `/api/health` on port 3000 for the orders-api backend pool.
2. Configure an Application Gateway (WAF_v2) with one HTTPS listener (self-signed cert), two backend pools (orders-api, inventory-api), and path-based routing.
3. Test WAF detection mode by sending a request with a SQL injection string in the query parameter and check the WAF logs.

## 13. Lesson summary

Azure has four load-balancing services: Load Balancer (L4), Application Gateway (L7 regional), Front Door (L7 global), and Traffic Manager (DNS). Standard Load Balancer handles zone-redundant L4 distribution. Application Gateway adds SSL termination, path routing, and WAF. Health probes determine backend availability; NSGs must allow the `AzureLoadBalancer` service tag. The Brewbase dev environment now has a Standard Load Balancer ready for the web tier.

## 14. Further learning

- [Load-balancing decision guide](https://learn.microsoft.com/en-us/azure/architecture/guide/technology-choices/load-balancing-overview)
- [Azure Load Balancer documentation](https://learn.microsoft.com/en-us/azure/load-balancer/)
- [Application Gateway documentation](https://learn.microsoft.com/en-us/azure/application-gateway/)
- [Azure Front Door documentation](https://learn.microsoft.com/en-us/azure/frontdoor/)
