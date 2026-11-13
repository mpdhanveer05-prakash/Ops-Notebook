# C16-L25 Troubleshooting: the surprising bill: knowledge check answers

1. **b).** Several new resources on the same date, billed only by the hour, with near-zero traffic, is the signature of a cloned or forgotten environment. (a) points to a usage change on one resource, (c) would be a price change (rare mid-month) and (d) is a traffic pattern.

2. **c) A private endpoint to object storage.** The cost is the per-GB processing charge of the NAT gateway; routing the traffic to the storage service over a private endpoint avoids that meter (check the endpoint's own pricing on the provider page, since it can have hourly or per-GB charges). A larger instance or spot instances do not change the network path, and deleting the bucket removes the backups.

3. **4.11 and 12.74.** 609.38 / 148,287 x 1,000 = 4.11; 1,937.73 / 152,057 x 1,000 = 12.74. The unit cost roughly tripled (x3.1) while orders were flat, so the system became less efficient; the cost is not explained by business growth.

4. **Untagged spend breaks ownership.** Alerts and reports route by owner, so untagged resources alert nobody; finance cannot charge the spend to a team; and engineers cannot tell whether a suspicious resource is safe to delete. Attribution then needs detective work (names, creation dates, audit logs). Track the untagged share of spend as a metric with an owner.

5. **One cause.** The 229 increase in VM-Hours (and the database instance-hours increase) is the fixed hourly cost of the six new `stg-*` resources, whose October cost is 510.65 in total. Reporting both would count the same dollars twice. The cause is "idle staging environment, 510.65"; VM-Hours and DB-Instance-Hours are where it shows up.

6. **Query.**

   ```sql
   SELECT ResourceName, round(sum(BilledCost), 2) AS cost
   FROM b GROUP BY 1
   HAVING min(ChargePeriodStart) >= '2026-10-01'
   ORDER BY cost DESC;
   ```

   Python equivalent: record the first month in which each `ResourceName` appears (`first_seen.setdefault(name, month)`), then keep names whose first month equals the latest month and sum their cost.

7. **Any three, each with an owner.** Log level set by configuration with an automatic return from debug after a fixed time (service owner); filter or sample noisy events before ingestion (service owner with SRE); retention limit on log storage (platform team); anomaly alert on ingestion GB per day (platform or FinOps engineer); a budget alert on the logging service (engineering manager).

8. **Three independent changes.** One cause would produce one step; three persisting steps on three dates mean three separate changes, each with its own start date. For each date check deployments and configuration changes in version control, new resources created that day (resource creation time, audit log), and which usage type moved on that date (group by usage type for the day before and after).

9. **They catch different things.** A budget compares total spend with a threshold and fires late (when the monthly total is already high). An anomaly alert notices an unusual daily pattern, for instance a 3-fold step on one day, even though the month is still under budget. Use both: the anomaly alert for early warning, the budget as the backstop.

10. **Blameless version.** "Production logs ingested about 37 GB a day more than normal from 9 October because the debug log level set during incident work had no expiry and no alert existed on ingestion volume." Describe the missing guardrail, not the person.
