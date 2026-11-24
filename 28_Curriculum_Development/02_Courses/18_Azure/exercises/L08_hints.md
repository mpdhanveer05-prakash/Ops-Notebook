---
lesson: C18-L08
type: hints
---

# L08 Hints — Private Link, private endpoints and private DNS

**Q1 hint:** Think about where the traffic travels after it leaves the subnet. With which option does the traffic travel on Microsoft's private backbone?

**Q2 hint:** Run `nslookup brewbasedevstorage.blob.core.windows.net` from inside the VNet and compare the result to outside the VNet. What DNS zone should be linked to the VNet?

**Q3 hint:** What happens to the DNS record if you delete the private endpoint but the zone group was not used? Who is responsible for cleanup?

**Q4 hint:** Try accessing the storage account from Azure Cloud Shell (which is outside the VNet) after disabling public access. What error do you see?
