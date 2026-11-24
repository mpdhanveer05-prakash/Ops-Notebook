---
lesson: C18-L28
type: hints
---

# L28 Hints — Capstone game day: three faults in production

**Q1 hint:** A 403 from Key Vault means "authenticated but not authorized." What RBAC role does an identity need to read a secret? Use `az role assignment list --scope <kv-id>` to check.

**Q2 hint:** New connections time out but existing ones work. What network control differentiates between new and established TCP connections? Check the NSG on the data subnet for recently added deny rules.

**Q3 hint:** DNS inside the VNet resolves to a public IP instead of a private IP. What links a private DNS zone to a VNet? Run `az network private-dns link vnet list` to check.

**Q4 hint:** You have three simultaneous faults. What is the most foundational layer to fix first? Can you diagnose identity issues if you cannot connect to the resource at all?
