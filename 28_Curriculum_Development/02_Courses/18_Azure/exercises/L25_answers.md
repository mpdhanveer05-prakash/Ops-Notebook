---
lesson: C18-L25
type: answers
---

# L25 Answers — Azure cost management

**Q1.** What does an Azure budget do when the threshold is crossed?

A budget sends an alert notification (email, webhook, or action group) when spending reaches the configured percentage threshold. A budget does **not** stop or throttle resource usage — it is an advisory control only. To enforce spending limits, resources must be stopped or scaled down through automation triggered by the alert, such as an Azure Automation runbook or Logic App.

**Q2.** A Brewbase cost export is configured daily to a storage account. The team wants to query it in SQL. What Azure service processes the exported CSV or Parquet files?

Azure Synapse Analytics or Microsoft Fabric can query the exported files using serverless SQL pools directly from the storage account without loading them into a database. For smaller exports, the team can also load the files into Azure Data Explorer or use Power BI Desktop's direct query mode.

**Q3.** Write a Resource Graph query that lists all public IP addresses in the subscription that are not associated with any resource.

```kql
Resources
| where type == "microsoft.network/publicipaddresses"
| where isnull(properties.ipConfiguration)
| project name, resourceGroup, location, sku=sku.name, createdTime=properties.provisioningState
```

**Q4.** What is Azure Hybrid Benefit and which Brewbase resources can use it?

Azure Hybrid Benefit allows existing on-premises Windows Server and SQL Server licences covered by Software Assurance to be applied to Azure VMs, reducing the licence component of the hourly cost. For Brewbase: Windows Server VMs (if any are used) can apply their existing Windows Server licences. Azure SQL Database and Azure SQL Managed Instance can apply SQL Server licences. Azure Hybrid Benefit does not apply to PostgreSQL Flexible Server.
