---
lesson: C18-L27
type: hints
---

# L27 Hints — Capstone: Brewbase from one VM to zone-redundant, monitored, and cost-controlled

**Q1 hint:** `az network vnet subnet show` returns a JSON object. Which field contains the address prefix? Use `--query` to extract just that field.

**Q2 hint:** `az role assignment list --assignee <objectId>` lists all role assignments for an identity. Filter for `roleDefinitionName=='AcrPull'`. An empty result means the role is missing.

**Q3 hint:** The error rate is a fraction: errors / total. Where are HTTP request counts and failure counts available for a Container App? Application Insights? App Service metrics? Both?

**Q4 hint:** What does `az group delete` do? Why is deleting resource groups more reliable than deleting individual resources one by one?
