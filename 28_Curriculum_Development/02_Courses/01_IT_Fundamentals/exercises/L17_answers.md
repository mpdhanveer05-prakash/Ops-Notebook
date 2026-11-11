# C01-L17 Knowledge check: answers

1. **b) SAN.** A storage area network presents raw blocks (a block device) over a dedicated network using protocols such as iSCSI or Fibre Channel; the server formats it with its own filesystem, as if a disk were plugged in. A NAS (a) shares **files** and owns the filesystem itself. Object storage (c) stores whole objects in buckets, reached over HTTP. A USB flash drive (d) is a block device, but it is attached directly to one computer, not shared over a network.

2. **b) Colocation.** Owning the hardware while renting the building's space, power, cooling and physical security is the definition of colocation. On-premises (a) would mean Brewbase's own building. In the public cloud (c) the provider owns the hardware too. Software as a service (d) means renting a finished application, not housing servers.

3. **An incident is an unplanned interruption or reduction in quality of a service; the goal is to restore service quickly. A problem is the underlying cause of one or more incidents; the goal is to find and remove it so the incidents stop.**
   - *Incident example:* "Shop 3's tills cannot place orders this morning." It is resolved when the tills work again, for example after the router is restarted.
   - *Problem example:* "Shop 3's tills lose connection every Monday morning; why?" It is resolved only when the cause (in the lesson's example, a router's scheduled firmware check hanging) is found and removed.

   Any pair of Brewbase examples that shows "restore now" versus "find the cause" earns full marks.

4. **(a) Change** (a planned modification of infrastructure that could affect services). **(b) Incident** (service broken right now). **(c) Service request** (a standard, pre-approved ask from a user). **(d) Problem** (investigating the underlying cause of repeated slowdowns).

5. **21.6 minutes.**
   ```text
   Minutes in 30 days:    30 × 24 × 60 = 43,200 minutes
   Allowed unavailability: 100% − 99.95% = 0.05% = 0.0005
   Allowed downtime:      43,200 × 0.0005 = 21.6 minutes
   ```
   As a check, it sits between the lesson's figures for 99.9% (43.2 minutes) and 99.99% (4.32 minutes), and is exactly half of the 99.9% figure because 0.05% is half of 0.1%.

6. **Azure Active Directory was renamed Microsoft Entra ID (announced 11 July 2023), and the MSOnline and AzureAD PowerShell modules, which provide `Connect-MsolService` and `Connect-AzureAD`, were retired in 2025.** The service itself is the same, so the concepts in the post may still be useful, but its commands are out of date. Use **Microsoft Graph PowerShell** instead, and expect current documentation and portals to say "Entra ID". (You may still see the old name in some tool output, such as the `AzureAdJoined` field of `dsregcmd /status`.)

7. - **(a) Network engineer:** VPN tunnels, firewalls and routers between sites.
   - **(b) Database administrator (DBA):** database performance, indexes and configuration.
   - **(c) Site reliability engineer (SRE):** reliability targets, alerting and leading incidents for production services.
   - **(d) DevOps engineer:** the path from code to production, including CI/CD pipelines.

   Overlaps are normal (an SRE might help with b, a platform engineer might own shared pipeline tooling for d), but these are the expected primary owners.

8. **Yes, just: 1,580 W is 79% of the allocation, under the 80% rule. Heat to remove: about 5,391 BTU/h.**
   ```text
   Load:      3 × 500 W + 80 W = 1,580 W
   80% rule:  0.8 × 2,000 W = 1,600 W  →  1,580 W ≤ 1,600 W, within the rule (79%)
   Heat:      1,580 W × 3.412 BTU/h per W = 5,390.96 ≈ 5,391 BTU/h
   ```
   Only 20 W of headroom is left under the rule, so almost any addition (even a second switch) would break it. A good answer notices that.

9. **Mirroring and replication are redundancy, not backups.** Two reasons (any two earn full marks):
   - They copy mistakes instantly. If someone deletes a folder, or a bug corrupts a table, the deletion or corruption is written to the mirror disk and the replica database at once, so there is nothing to restore from.
   - Ransomware that encrypts the files is mirrored and replicated in the same way.
   - Both copies are usually in the same place, often the same building or rack, so a fire, flood or theft takes both. A backup should follow 3-2-1, with one copy off-site.
   - There is no history: you cannot go back to how the data looked last Tuesday, which a backup with several retained versions allows.

## Answer key for the section 8 desk exercise

Several tickets have more than one defensible answer for priority and owning team; the reasoning matters more than an exact match. Your exercise passes when at least 7 of 8 types match, priorities are within one level, and your problem sentence names a cause rather than a symptom.

| # | Ticket | Type | Priority | Owning team | Reason |
|---|---|---|---|---|---|
| 1 | All six shops: tills show "cannot reach server" since 08:05 (Monday) | Incident | P1 | Help desk logs it; SRE / cloud engineer for the ordering app, with the network engineer if the path is at fault | Every shop is down during opening hours. Because **all** shops are affected, look first at what they all share: the cloud load balancer and ordering application, not one shop's router |
| 2 | Accounts and a laptop for Priya, new buyer starting on the 1st | Service request | P3 | Help desk / end-user computing, with identity (system administrator) for accounts | Standard joiner request with a known future date; nothing is broken |
| 3 | Install the security update on both virtualisation hosts on Thursday night | Change | P3 (planned) | System administrator | Modifies infrastructure that runs every back-office VM; needs a plan, approval and a way back. A tested monthly patch procedure may be a standard change; otherwise normal |
| 4 | Shop 4 guest Wi-Fi slow every afternoon for two weeks; restarting the access point helps for an hour | Problem | P3 | Network engineer | A recurring fault with a workaround (restart) in place; the goal is to find the cause. Each day's slowness could also be logged as a low-priority incident |
| 5 | Can't print to the head-office printer on floor 2 | Incident | P4 | Help desk (level 1), end-user computing if it needs a visit | One user, one device, other printers available: low impact and low urgency |
| 6 | Last night's backup copy to cloud object storage failed | Incident | P3 (P2 acceptable) | System administrator (backup), cloud engineer if the storage service is at fault | The backup service failed to do its job. No user is affected yet, but the off-site copy is missing, so fix it before the next night; repeated failures would raise the priority |
| 7 | Add the marketing contractor to the "Marketing shared drive" group (pre-approved request type) | Service request | P4 (P3 acceptable) | Help desk or system administrator (identity) | The ticket itself says it is a pre-approved standard request |
| 8 | Ordering app error-rate alert at 02:14; customers in the app see "try again later" | Incident | P2 (P1 acceptable) | SRE / on-call engineer | Customer-facing service broken now. Fewer customers order at 02:14 than at 08:00, which is why P2 is defensible; it becomes P1 if it is not fixed before shops open |

**Example problem sentence (for ticket 1 if it recurs):** "Find out why the ordering application stops accepting connections from all shops after the Sunday-night maintenance window, and remove the cause." A sentence such as "tills keep breaking" only restates the symptom and does not pass.
