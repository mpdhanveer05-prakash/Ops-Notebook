# C16-L24 How cloud pricing works: knowledge check answers

1. **b) Capacity (GB-months).** Block storage is billed for the provisioned size for as long as the disk exists, attached or not, running VM or not. Requests and data transfer depend on use; spot is a way of buying compute.

2. **c) Ingress from the internet.** Providers typically do not charge for inbound data. Egress, cross-region replication and NAT gateway processing are all charged per GB. Confirm on each provider's current price page, because exceptions exist.

3. **Hourly fee and per-GB processing fee.** A NAT gateway bills an hourly charge for existing and a charge per GB of data that passes through it. The **hourly fee** still bills when no traffic flows. Traffic that then leaves to the internet is also billed as normal egress, so the gateway has effectively two meters per GB.

4. **52.65.** VM: 730 x 0.05 = 36.50. Disk: 100 x 0.08 = 8.00. Public IPv4: 730 x 0.005 = 3.65. Egress: 50 x 0.09 = 4.50. Sum: 36.50 + 8.00 + 3.65 + 4.50 = 52.65 (Examplecloud prices; invented).

5. **Likely leftovers, most to least likely:** (1) block disks that were not set to delete with the VM (unattached volumes); (2) snapshots and machine images taken of it; (3) the public IPv4 address if it was reserved separately; (4) a load balancer or NAT gateway created for the test. Also worth checking: logs and object storage written by the VM. Method: filter the billing view by the test environment's tag or by resource type, and look at yesterday's usage, not the month total.

6. **Budgets notify; they do not stop.** A budget compares spend (actual or forecast) with a threshold and sends an alert, so a person must act (some providers can also trigger an automated action, but that is something you configure). Additional controls: an anomaly alert for daily spikes, a required-tag policy so spend is attributable, an `expires` tag with a cleanup job, or account-level quotas and policies that restrict expensive services.

7. **More efficient.** Before: 388.20 / 150 = 2.59 per 1,000 orders. After: orders are 300,000, so 450 / 300 = 1.50 per 1,000 orders. The bill rose by about 16 percent while orders rose 100 percent, because most meters are fixed and do not scale with orders.

8. **Check the provider's current free-tier page for the account's sign-up date.** For new AWS accounts created after mid-July 2025 the model is a credit-based Free plan (about six months, with a starting credit and further credits earned), after which the account must be upgraded to the Paid plan; the older twelve-month model applies to older accounts. Tell the learner to read the exact terms on sign-up day, create a budget with an email alert immediately, note the expiry date, tear down lab resources and upgrade only if the account must persist. Terms can change again.

9. **Wrong:** committing to a VM size for three years while Brewbase is still a pilot with unknown traffic, or committing before right-sizing; if the workload moves to containers or shrinks, the commitment is still paid. **Right:** the production database instance and the minimum number of app VMs that have run steadily for six months and will certainly run for the term. The test is "will this resource exist for the whole term at this size?".

10. **Any three of:** different regions; different instance sizes or families (vCPU and memory not matched); operating system licence included or not; storage type or size (SSD vs standard); whether egress, NAT data, logs and snapshots were entered; on-demand vs a commitment; free-tier credit applied or not; hours per month assumed (730 vs 744); support plan or tax included or not.
