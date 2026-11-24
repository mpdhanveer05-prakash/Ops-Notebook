---
lesson: C18-L14
type: answers
---

# L14 Answers — Azure SQL Database and Azure Database for PostgreSQL

**Q1.** Brewbase connects to PostgreSQL Flexible Server on port 6432 instead of 5432. What feature is this and why is it used?

Port 6432 is PgBouncer, the built-in connection pooler in Azure Database for PostgreSQL Flexible Server. Because each PostgreSQL backend process holds a connection slot, a large number of application instances can exhaust the server's `max_connections`. PgBouncer multiplexes many application connections onto a small pool of real server connections, reducing connection overhead and enabling higher concurrency.

**Q2.** What does zone-redundant HA in PostgreSQL Flexible Server provide that standard (same-zone) HA does not?

Zone-redundant HA places the standby replica in a different availability zone. If the entire zone hosting the primary fails, failover promotes the standby automatically. Same-zone HA places both primary and standby in the same zone, so a zone failure takes down both nodes simultaneously.

**Q3.** How does Entra-integrated authentication improve PostgreSQL security compared to username/password authentication?

With Entra authentication, there is no password stored in the database. Access is controlled through Entra ID group membership and role assignments. If a service account is offboarded in Entra ID, its database access is revoked immediately. Password-based authentication requires the password to be stored in a secret and rotated manually; a leaked password grants access until it is changed.

**Q4.** What is the recovery point objective (RPO) and recovery time objective (RTO) for point-in-time restore (PITR) on PostgreSQL Flexible Server?

The RPO is 5 minutes: transaction log backups run every 5 minutes, so at most 5 minutes of data can be lost. The RTO depends on the database size; small databases restore in minutes while large ones take hours. PITR is not suitable for high-RTO requirements — a geo-replica with read promotion is used for lower RTO.
