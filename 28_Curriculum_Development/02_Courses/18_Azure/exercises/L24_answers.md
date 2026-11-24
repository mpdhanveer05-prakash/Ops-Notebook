---
lesson: C18-L24
type: answers
---

# L24 Answers — Troubleshooting: what changed and why did nobody get alerted?

**Q1.** Where does the Azure Activity Log record changes to resources and how long are entries retained?

The Azure Activity Log records all control-plane operations (create, update, delete) on Azure resources within a subscription. Entries are retained for 90 days by default. For longer retention, Activity Log entries must be exported to a Log Analytics workspace via diagnostic settings or archived to a storage account.

**Q2.** A Brewbase VM was deleted by a pipeline at 14:23 UTC. No one was paged. What two alert configurations should be checked?

1. The activity log alert for `Microsoft.Compute/virtualMachines/delete` operations — verify it exists, is enabled, and targets the correct resource group.
2. The action group attached to the alert — verify it has at least one working notification channel (email, SMS, or webhook to PagerDuty/Teams) and that the recipients have not silenced the channel.

**Q3.** How does Azure Resource Graph change history differ from the Activity Log?

Resource Graph change history shows the actual property-level diff of a resource configuration change (which fields changed, old value, new value). The Activity Log records that an operation occurred (who triggered it and what the ARM operation was) but does not show the resulting property changes. For debugging "what exactly changed on the NSG rule," Resource Graph change history is more useful; for "who deleted the VM and when," the Activity Log is the right source.

**Q4.** A KQL query correlating Activity Log changes with error rate spikes shows a firewall rule was removed at the same time errors started. The engineer fixes the rule but errors continue. What should be investigated next?

The firewall rule removal may have been a symptom of a broader misconfiguration, or other related rules may have also been removed or changed. The engineer should: (1) review the full set of changes made around the same time using Resource Graph change history; (2) check the Activity Log for all operations in the 10 minutes before and after the incident; and (3) verify that application health checks pass end-to-end after the fix.
