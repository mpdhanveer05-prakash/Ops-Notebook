---
lesson: C18-L12
type: answers
---

# L12 Answers — Azure storage for Brewbase

**Q1.** What is the difference between LRS, ZRS, and GRS replication?

LRS (Locally Redundant Storage) stores three copies within a single datacenter in one availability zone. ZRS (Zone-Redundant Storage) stores three copies across three availability zones in the same region. GRS (Geo-Redundant Storage) adds asynchronous replication to a secondary region. For Brewbase, ZRS is the minimum for zone resilience; GRS is used for critical backups.

**Q2.** A developer uploads a Brewbase container image layer to a storage account and receives a 403 error. What are the two most likely causes?

1. The managed identity or service principal used by the upload process does not have the `Storage Blob Data Contributor` role on the target container or storage account.
2. The storage account firewall is set to "Selected networks" and the source IP or VNet subnet is not in the allowed list.

**Q3.** What does the `--enable-hierarchical-namespace` flag do and when would Brewbase use it?

It enables Azure Data Lake Storage Gen2 semantics: a true hierarchical directory structure with POSIX-style ACLs on files and directories. Brewbase would use this for analytics workloads where data is organized in `year/month/day` partitions and query engines (such as Azure Synapse or Databricks) need efficient directory-level operations.

**Q4.** Why should Brewbase use a Shared Access Signature (SAS) instead of a storage account key for temporary upload access?

A storage account key grants full access to the entire storage account and cannot be scoped. A SAS can be scoped to a specific container or blob, restricted to specific operations (write only), and given an expiry time. If the SAS is leaked it can be revoked by rotating the signing key, whereas rotating a storage account key breaks all services that use it.
