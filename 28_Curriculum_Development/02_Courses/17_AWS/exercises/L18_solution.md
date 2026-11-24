# C17-L18 — RDS: Multi-AZ, read replicas and parameter groups: Practical Assignment Solution

## Step 1: Create the DB subnet group

```bash
# Assumes data subnets from LAB06: $DATA_A (ap-south-1a) and $DATA_B (ap-south-1b)
aws rds create-db-subnet-group \
  --db-subnet-group-name brewbase-db-subnets \
  --db-subnet-group-description "Brewbase database subnets in two AZs" \
  --subnet-ids $DATA_A $DATA_B \
  --profile brewbase-lab

echo "DB Subnet Group created"
aws rds describe-db-subnet-groups --db-subnet-group-name brewbase-db-subnets \
  --query 'DBSubnetGroups[0].Subnets[*].{AZ:SubnetAvailabilityZone.Name,Id:SubnetIdentifier}' \
  --profile brewbase-lab
# Expected: two subnets in ap-south-1a and ap-south-1b
```

## Step 2: Create the custom parameter group

```bash
aws rds create-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --db-parameter-group-family postgres15 \
  --description "Brewbase PostgreSQL 15 tuned parameters" \
  --profile brewbase-lab

aws rds modify-db-parameter-group \
  --db-parameter-group-name brewbase-pg15 \
  --parameters \
    "ParameterName=log_min_duration_statement,ParameterValue=1000,ApplyMethod=immediate" \
    "ParameterName=rds.force_ssl,ParameterValue=1,ApplyMethod=pending-reboot" \
  --profile brewbase-lab

echo "Parameter group configured"

# Verify the parameters
aws rds describe-db-parameters --db-parameter-group-name brewbase-pg15 \
  --query 'Parameters[?ParameterName==`log_min_duration_statement` || ParameterName==`rds.force_ssl`].{Name:ParameterName,Value:ParameterValue,Apply:ApplyType}' \
  --profile brewbase-lab
```

## Step 3: Create the Multi-AZ RDS instance

```bash
# Generate and store a secure master password
MASTER_PASS=$(openssl rand -base64 20)
echo "Master password: $MASTER_PASS"
# Store in Secrets Manager in production — here we echo for lab use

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

echo "RDS creation initiated (5-10 minutes)..."
aws rds wait db-instance-available --db-instance-identifier brewbase-pg --profile brewbase-lab
echo "RDS instance ready"

# Get the endpoint
RDS_ENDPOINT=$(aws rds describe-db-instances --db-instance-identifier brewbase-pg \
  --query 'DBInstances[0].Endpoint.Address' --output text --profile brewbase-lab)
echo "Endpoint: $RDS_ENDPOINT"
```

## Step 4: Connect via SSM + psql

```bash
# From the lab EC2 instance (via SSM Session Manager):
# Install psql
# sudo dnf install -y postgresql15

# Connect to RDS (replace $RDS_ENDPOINT and $MASTER_PASS with actual values)
# PGPASSWORD="$MASTER_PASS" psql -h $RDS_ENDPOINT -U brewbaseadmin -d brewbase

# Inside psql, verify SSL and connection:
# \conninfo
# SELECT version();
# SHOW rds.force_ssl;
# SHOW log_min_duration_statement;
# \q
echo "Connect via: PGPASSWORD=\$MASTER_PASS psql -h $RDS_ENDPOINT -U brewbaseadmin -d brewbase"
```

## Step 5: Take a manual snapshot

```bash
aws rds create-db-snapshot \
  --db-instance-identifier brewbase-pg \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --profile brewbase-lab

echo "Snapshot creation initiated..."
aws rds wait db-snapshot-completed \
  --db-instance-identifier brewbase-pg \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --profile brewbase-lab
echo "Snapshot complete"

# Verify
aws rds describe-db-snapshots --db-snapshot-identifier brewbase-pre-upgrade \
  --query 'DBSnapshots[0].{Status:Status,Size:AllocatedStorage,Encrypted:Encrypted}' \
  --profile brewbase-lab
```

## Cleanup

```bash
# Remove deletion protection first
aws rds modify-db-instance \
  --db-instance-identifier brewbase-pg \
  --no-deletion-protection \
  --apply-immediately \
  --profile brewbase-lab

# Delete the instance (keep automated backups = false for lab cleanup)
aws rds delete-db-instance \
  --db-instance-identifier brewbase-pg \
  --skip-final-snapshot \
  --delete-automated-backups \
  --profile brewbase-lab

echo "Waiting for instance deletion (~5 minutes)..."
aws rds wait db-instance-deleted --db-instance-identifier brewbase-pg --profile brewbase-lab

# Delete the manual snapshot
aws rds delete-db-snapshot \
  --db-snapshot-identifier brewbase-pre-upgrade \
  --profile brewbase-lab

# Delete subnet group and parameter group
aws rds delete-db-subnet-group --db-subnet-group-name brewbase-db-subnets --profile brewbase-lab
aws rds delete-db-parameter-group --db-parameter-group-name brewbase-pg15 --profile brewbase-lab

echo "RDS lab cleanup complete"
```
