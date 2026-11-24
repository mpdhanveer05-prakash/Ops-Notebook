---
lesson: C18-L27
type: answers
---

# L27 Answers — Capstone: Brewbase from one VM to zone-redundant, monitored, and cost-controlled

**Q1.** In Stage 1 of the capstone, the script verifies the VNet and subnets. What command checks that the `data-subnet` has the correct address prefix (`10.10.3.0/24`)?

```bash
az network vnet subnet show \
  --resource-group brewbase-dev-network-rg \
  --vnet-name brewbase-dev-vnet \
  --name data-subnet \
  --query addressPrefix -o tsv
# Expected output: 10.10.3.0/24
```

**Q2.** Stage 3 of the capstone deploys the application platform. What is the check that confirms the Container App's managed identity has AcrPull?

```bash
CA_OID=$(az containerapp identity show \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-orders-ca --query principalId -o tsv)
az role assignment list \
  --assignee $CA_OID \
  --query "[?roleDefinitionName=='AcrPull'].{role:roleDefinitionName,scope:scope}" \
  -o table
# Must show at least one row
```

**Q3.** The zone resilience test in Stage 4 requires that fewer than 1% of requests fail when a zone is deallocated. How is the error rate calculated during the test?

The error rate is calculated as the number of HTTP 5xx responses divided by the total number of requests in the test window, expressed as a percentage. The metric `requests/failed` and `requests/count` from Application Insights (or the App Service metrics) are queried for the test period.

**Q4.** What is the purpose of the teardown script in Stage 5?

The teardown script deletes all Brewbase resource groups created during the capstone to prevent ongoing Azure charges after the lab is complete. It is a cost control measure: leaving VMs, databases, and load balancers running incurs hourly charges even when unused.
