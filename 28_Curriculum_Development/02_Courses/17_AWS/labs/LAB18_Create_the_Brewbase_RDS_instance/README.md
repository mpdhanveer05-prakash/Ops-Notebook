# LAB18 — Create the Brewbase RDS PostgreSQL instance with Multi-AZ

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** `db.t3.micro` Multi-AZ PostgreSQL: $0.034/hr × 2 hours = $0.07; 20 GB gp3 storage: $0.115/month × 2hrs ≈ $0.00. Total ≈ $0.07–$0.10 for 2 hours.  
**Estimated time:** ~90 minutes (includes ~10 minutes waiting for instance creation)  

## Objective

Create a production-grade Multi-AZ RDS PostgreSQL 15 instance with encrypted storage, custom parameter group, 7-day backup retention, and deletion protection. Connect from the lab EC2 instance via psql, take a manual snapshot, and clean up.

## Prerequisites

- Brewbase VPC from LAB06 (`$DATA_A`, `$DATA_B`, `$SG_DB`)
- A running EC2 instance with SSM access (for the psql connection)
- `brewbase-lab` CLI profile

## Steps

### Part A: DB subnet group and parameter group

1. Create the DB subnet group:
```bash
aws rds create-db-subnet-group \
  --db-subnet-group-name brewbase-db-subnets \
  --db-subnet-group-description "Brewbase DB subnets" \
  --subnet-ids $DATA_A $DATA_B \
  --profile brewbase-lab
echo "DB Subnet Group created"
```

2. Create and configure the parameter group:
```bash
aws rds create-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --db-parameter-group-family postgres15 \
  --description "Brewbase PG15 parameters" \
  --profile brewbase-lab

aws rds modify-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --parameters \
    "ParameterName=log_min_duration_statement,ParameterValue=1000,ApplyMethod=immediate" \
    "ParameterName=rds.force_ssl,ParameterValue=1,ApplyMethod=pending-reboot" \
  --profile brewbase-lab
echo "Parameter group configured"
```

### Part B: Create the RDS instance

3. Generate a master password:
```bash
MASTER_PASS=$(openssl rand -base64 20)
echo "Save this password: $MASTER_PASS"
```

4. Create the Multi-AZ instance:
```bash
aws rds create-db-instance \
  --db-instance-identifier brewbase-pg \
  --db-instance-class db.t3.micro \
  --engine postgres \
  --engine-version 15.4 \
  --master-username brewbaseadmin \
  --master-user-password "$MASTER_PASS" \
  --db-name brewbase \
  --db-subnet-group-name brewbase-db-subnets \
  --vpc-security-group-ids $SG_DB \
  --db-parameter-group-name brewbase-pg15 \
  --multi-az \
  --storage-type gp3 \
  --allocated-storage 20 \
  --max-allocated-storage 100 \
  --storage-encrypted \
  --backup-retention-period 7 \
  --no-publicly-accessible \
  --deletion-protection \
  --profile brewbase-lab

echo "Creating RDS instance (wait ~10 min)..."
aws rds wait db-instance-available --db-instance-identifier brewbase-pg --profile brewbase-lab
```

5. Get the endpoint:
```bash
RDS_ENDPOINT=$(aws rds describe-db-instances --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].Endpoint.Address' --output text --profile brewbase-lab)
echo "Endpoint: $RDS_ENDPOINT"

# Verify Multi-AZ is active
aws rds describe-db-instances --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].{MultiAZ:MultiAZ,AZ:AvailabilityZone,SecondaryAZ:SecondaryAvailabilityZone}' \
  --profile brewbase-lab
# Expected: MultiAZ: true, AZ: ap-south-1a, SecondaryAZ: ap-south-1b
```

### Part C: Connect via psql

6. Start an SSM session on the lab EC2 instance and install psql:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the SSM session:
```bash
# Install PostgreSQL client
sudo dnf install -y postgresql15

# Connect to RDS
PGPASSWORD="YOUR_MASTER_PASS" psql \
  -h "YOUR_RDS_ENDPOINT" \
  -U brewbaseadmin \
  -d brewbase

# Inside psql:
\conninfo
# Expected: SSL connection (protocol: TLSv1.3, ...)

SELECT version();
-- Expected: PostgreSQL 15.x on ...

SHOW rds.force_ssl;
-- Expected: on (from parameter group)

CREATE TABLE orders_test (id SERIAL PRIMARY KEY, order_date TIMESTAMP DEFAULT NOW());
INSERT INTO orders_test DEFAULT VALUES;
SELECT * FROM orders_test;
\q
exit
```

### Part D: Manual snapshot

7. Take a manual snapshot:
```bash
aws rds create-db-snapshot \
  --db-instance-identifier brewbase-pg \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --profile brewbase-lab

aws rds wait db-snapshot-completed \
  --db-instance-identifier brewbase-pg \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --profile brewbase-lab
echo "Snapshot complete"

aws rds describe-db-snapshots \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --query 'DBSnapshots[0].{Status:Status,Encrypted:Encrypted,Size:AllocatedStorage}' \
  --profile brewbase-lab
```

## Validation

Success criteria:
- RDS instance `Status: available`, `MultiAZ: true`, `StorageEncrypted: true`
- psql connection succeeds with TLS (verify with `\conninfo`)
- `SHOW rds.force_ssl` returns `on`
- Table `orders_test` created and queried successfully
- Snapshot `brewbase-pre-upgrade` reaches `Status: available`

## Cleanup

```bash
# Remove deletion protection
aws rds modify-db-instance \
  --db-instance-identifier brewbase-pg \
  --no-deletion-protection --apply-immediately \
  --profile brewbase-lab

sleep 10

# Delete instance (skip final snapshot for lab cleanup)
aws rds delete-db-instance \
  --db-instance-identifier brewbase-pg \
  --skip-final-snapshot --delete-automated-backups \
  --profile brewbase-lab

aws rds wait db-instance-deleted --db-instance-identifier brewbase-pg --profile brewbase-lab

# Delete snapshot, subnet group, and parameter group
aws rds delete-db-snapshot --db-snapshot-identifier brewbase-pre-upgrade --profile brewbase-lab
aws rds delete-db-subnet-group --db-subnet-group-name brewbase-db-subnets --profile brewbase-lab
aws rds delete-db-parameter-group --db-parameter-group-name brewbase-pg15 --profile brewbase-lab
echo "Cleanup complete"
```

## Stretch goals (optional)

1. Create a read replica: `aws rds create-db-instance-read-replica --db-instance-identifier brewbase-pg-replica --source-db-instance-identifier brewbase-pg --db-instance-class db.t3.micro`. Connect to both the primary endpoint (write) and the replica endpoint (read-only) and verify that writes on the primary appear on the replica within seconds.
2. Simulate a Multi-AZ failover: `aws rds reboot-db-instance --db-instance-identifier brewbase-pg --force-failover`. Time how long the endpoint is unreachable. Observe that after the failover, the AZ changes from ap-south-1a to ap-south-1b.
3. Enable Performance Insights on the instance (`--enable-performance-insights`) and use psql to run a slow query (e.g., `SELECT pg_sleep(2)`). Inspect the Performance Insights dashboard to identify the top wait event.
