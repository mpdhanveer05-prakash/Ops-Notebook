---
lesson: C18-L12
type: hints
---

# L12 Hints — Azure storage for Brewbase

**Q1 hint:** Think about where the three copies are physically located in each replication type. How many failures can each tolerate?

**Q2 hint:** A 403 from Azure Storage means "authenticated but not authorized" or "request blocked by firewall." What RBAC role controls blob write access? What storage account network setting would block access from outside the VNet?

**Q3 hint:** The flag name mentions "hierarchical namespace." What is the difference between a flat blob namespace and a true directory hierarchy?

**Q4 hint:** What is the scope of a storage account key? What is the minimum scope a SAS can be issued for? What happens if each type is leaked?
