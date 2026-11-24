# C17-L18 — RDS: Multi-AZ, read replicas and parameter groups: Knowledge Check Answers

1. **Multi-AZ vs read replica**: Multi-AZ = synchronous HA standby, NOT readable, auto-failover in ~60s, RPO=0. Read replica = async readable copy, used for read scaling, lag possible, must be manually promoted. They serve different purposes and can be used together.

2. **RTO and RPO with Multi-AZ + 7-day backup**: RTO ≈ 60 seconds (Multi-AZ failover). RPO ≈ 0 (synchronous replication, no data loss on instance/AZ failure). PITR adds logical recovery (restore to any second in past 7 days) for accidental data deletion scenarios.

3. **Static parameter example**: `max_connections` — requires reboot because PostgreSQL allocates shared memory at startup based on this value. Dynamic parameters like `log_min_duration_statement` apply immediately with `ApplyMethod=immediate`.

4. **PITR vs snapshot**: Use PITR when you need a specific second (e.g., one minute before an accidental DELETE at 14:32:15). A snapshot only gives daily granularity — restoring from it loses hours of transactions. PITR uses daily snapshots + transaction logs to reconstruct any point.

5. **IAM DB auth**: The app calls `rds:GenerateDbAuthToken` → gets a 15-minute token → connects using the token as the password (over TLS). Advantages: no stored passwords, tokens auto-expire, IAM controls access, CloudTrail logs token generation.

6. **Automated backups on delete**: Deleted with the instance by default. Use `--no-skip-final-snapshot` + `--final-db-snapshot-identifier` to create a final snapshot. Manual snapshots are never auto-deleted. Deletion protection prevents accidental deletion.

7. **Storage autoscaling trigger**: Free storage falls below 10% for ≥5 minutes → RDS scales up by max(10 GB, 10% of current storage) up to `--max-allocated-storage`. Online for gp3/io1. Never scales down automatically.

8. **Read replica lag (ReplicaLag metric)**: Likely causes: (1) write-heavy primary (scale up replica); (2) long analytics queries blocking WAL replay (add timeouts); (3) network latency (cross-region replicas); (4) I/O bottleneck on replica (increase IOPS). Check `ReplicaLag` in CloudWatch `AWS/RDS` namespace.
