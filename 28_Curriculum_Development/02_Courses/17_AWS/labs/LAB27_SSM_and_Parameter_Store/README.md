# LAB27 — Manage Brewbase Instances with SSM and Parameter Store

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** EC2 t3.micro: $0.0104/hr × 1hr = ~$0.01. VPC endpoints: $0.01/hr × 2hr × 3 endpoints = ~$0.06. Total ≈ $0.07.  
**Estimated time:** ~60 minutes  
**broken_start:** true — the lab EC2 instance is missing the IAM instance profile with `AmazonSSMManagedInstanceCore`. Students must diagnose why Session Manager shows the instance as "offline" and fix it before proceeding.

## Objective

Diagnose why an EC2 instance is not reachable via Session Manager, fix the instance profile, then use Run Command and Parameter Store to manage Brewbase configuration.

## Prerequisites

- VPC from LAB06 (`$VPC_ID`, `$PRIVATE_SG_ID`)
- `brewbase-lab` CLI profile
- An EC2 instance already running (or launch one per Part A)

## Broken start — diagnose the issue

The lab starts with an EC2 instance that has no IAM instance profile attached. The expected symptom: in the SSM console under Fleet Manager, the instance either does not appear, or its ping status is `Connection Lost` / `Offline`.

**Task**: before reading Part B, determine what is missing and fix it. Clues:
1. Navigate to EC2 → Instances → select the instance → check the IAM Role field (Actions → Security → Modify IAM role)
2. Navigate to Systems Manager → Fleet Manager → check if the instance appears
3. If it does not appear, what does the SSM Agent need that the instance does not have?

**Expected diagnosis**: the instance has no IAM role attached (no instance profile), so the SSM Agent cannot authenticate to the SSM API. Fix: create a role with `AmazonSSMManagedInstanceCore` and attach it.

## Steps

### Part A: Launch the broken instance (if needed)

```bash
# Get the latest Amazon Linux 2023 AMI
AMI_ID=$(aws ec2 describe-images \
  --owners amazon \
  --filters 'Name=name,Values=al2023-ami-*-x86_64' 'Name=state,Values=available' \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text \
  --profile brewbase-lab)

# Launch WITHOUT an IAM instance profile (the broken state)
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id $AMI_ID \
  --instance-type t3.micro \
  --subnet-id $SUBNET_ID \
  --security-group-ids $PRIVATE_SG_ID \
  --no-associate-public-ip-address \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-ssm-lab},{Key=Environment,Value=production}]' \
  --query 'Instances[0].InstanceId' --output text \
  --profile brewbase-lab)

echo "Instance: $INSTANCE_ID"
aws ec2 wait instance-running --instance-ids $INSTANCE_ID --profile brewbase-lab
echo "Instance is running"
```

### Part B: Fix the broken instance profile

```bash
# 1. Create IAM role for EC2 with SSM trust policy
aws iam create-role \
  --role-name BrewbaseSSMRole \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' \
  --profile brewbase-lab

# 2. Attach the managed policy
aws iam attach-role-policy \
  --role-name BrewbaseSSMRole \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore \
  --profile brewbase-lab

# 3. Create instance profile
aws iam create-instance-profile \
  --instance-profile-name BrewbaseSSMProfile \
  --profile brewbase-lab

# 4. Add role to instance profile
aws iam add-role-to-instance-profile \
  --instance-profile-name BrewbaseSSMProfile \
  --role-name BrewbaseSSMRole \
  --profile brewbase-lab

# 5. Associate profile with instance
aws ec2 associate-iam-instance-profile \
  --instance-id $INSTANCE_ID \
  --iam-instance-profile Name=BrewbaseSSMProfile \
  --profile brewbase-lab

# Wait ~1 minute for SSM agent to register
echo "Waiting 60 seconds for SSM agent registration..."
sleep 60

# 6. Verify: instance should now appear as Online
aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=$INSTANCE_ID" \
  --query 'InstanceInformationList[0].{Status:PingStatus,Agent:AgentVersion}' \
  --profile brewbase-lab
# Expected: PingStatus: Online
```

### Part C: Run Command

```bash
# Run hostname and df -h on the production instance
CMD_ID=$(aws ssm send-command \
  --document-name AWS-RunShellScript \
  --targets '[{"Key":"tag:Environment","Values":["production"]}]' \
  --parameters '{"commands":["echo === hostname ===","hostname","echo === disk usage ===","df -h"]}' \
  --query 'Command.CommandId' --output text \
  --profile brewbase-lab)

echo "Command ID: $CMD_ID"
sleep 15

aws ssm list-command-invocations \
  --command-id "$CMD_ID" \
  --details \
  --query 'CommandInvocations[*].{Instance:InstanceId,Status:Status,Output:CommandPlugins[0].Output}' \
  --output table \
  --profile brewbase-lab
```

### Part D: Parameter Store

```bash
# Create configuration parameters
aws ssm put-parameter \
  --name /brewbase/production/db-host \
  --type String \
  --value "brewbase-pg.cluster-abc.ap-south-1.rds.amazonaws.com" \
  --profile brewbase-lab

aws ssm put-parameter \
  --name /brewbase/production/queue-url \
  --type String \
  --value "https://sqs.ap-south-1.amazonaws.com/123456789012/brewbase-orders" \
  --profile brewbase-lab

# Retrieve all parameters for the production path
aws ssm get-parameters-by-path \
  --path /brewbase/production \
  --query 'Parameters[*].{Name:Name,Value:Value}' \
  --output table \
  --profile brewbase-lab

# Retrieve a parameter from inside a Session Manager session
# (the IAM role on the instance already has ssm:GetParameter via AmazonSSMManagedInstanceCore)
# aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
# Then inside: aws ssm get-parameter --name /brewbase/production/db-host --query 'Parameter.Value' --output text --region ap-south-1
```

## Validation

Success criteria:
- `describe-instance-information` returns `PingStatus: Online` for the instance
- Run Command output shows `hostname` and `df -h` output with status `Success`
- `get-parameters-by-path /brewbase/production` returns both parameters

## Cleanup

```bash
# Delete parameters
aws ssm delete-parameter --name /brewbase/production/db-host --profile brewbase-lab
aws ssm delete-parameter --name /brewbase/production/queue-url --profile brewbase-lab

# Terminate the instance
aws ec2 terminate-instances --instance-ids $INSTANCE_ID --profile brewbase-lab

# Clean up IAM (wait for instance termination first)
sleep 60
aws iam remove-role-from-instance-profile \
  --instance-profile-name BrewbaseSSMProfile --role-name BrewbaseSSMRole --profile brewbase-lab
aws iam detach-role-policy \
  --role-name BrewbaseSSMRole \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore --profile brewbase-lab
aws iam delete-instance-profile --instance-profile-name BrewbaseSSMProfile --profile brewbase-lab
aws iam delete-role --role-name BrewbaseSSMRole --profile brewbase-lab
echo "Cleanup complete"
```
