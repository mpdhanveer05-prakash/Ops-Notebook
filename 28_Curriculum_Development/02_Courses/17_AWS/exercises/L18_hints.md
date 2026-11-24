# C17-L18 — RDS: Multi-AZ, read replicas and parameter groups: Knowledge Check Hints

**Q1 hint:** "Multi-AZ" = "multiple Availability Zones" = HA. "Read replica" = a copy you can query. Can you read from the HA standby, or is it just for failover?

**Q2 hint:** RTO = how quickly you recover; RPO = how much data you lose. Multi-AZ is synchronous — the transaction must commit on BOTH primary and standby before the app sees success. What data loss does synchronous mean?

**Q3 hint:** PostgreSQL loads its configuration at startup. If you change `max_connections`, does Postgres need to restart to reallocate the shared memory segment? What about query timeout settings — can those change while the engine is running?

**Q4 hint:** PITR can recover to any *second*. A snapshot can recover to only a specific *point in time* (the snapshot time). Which is more useful when a developer deleted rows at 14:32:15 and you want the state at 14:31:00?

**Q5 hint:** IAM DB auth replaces the database *password* with a temporary *token*. What command generates the token? How long is the token valid?

**Q6 hint:** Manual snapshots never expire. Automated backups expire and are deleted with the instance by default. What option on `DeleteDBInstance` lets you create one final permanent snapshot before the instance is deleted?

**Q7 hint:** Storage autoscaling monitors free storage as a percentage of total storage. What is the threshold that triggers an automatic scale-up? Can RDS ever automatically scale storage *down*?

**Q8 hint:** `ReplicaLag` in CloudWatch measures how many seconds the replica is behind the primary. What three different bottlenecks could cause replica lag to increase?
