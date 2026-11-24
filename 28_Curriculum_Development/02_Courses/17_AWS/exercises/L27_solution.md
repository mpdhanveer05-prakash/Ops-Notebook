# L27 Practical Assignment — Solution

**C17-L27 — AWS Systems Manager**

---

## Task 1: Verify SSM agent connectivity

```bash
INSTANCE_ID="i-0123456789abcdef0"  # replace with your instance ID

aws ssm describe-instance-information \
  --filters "Key=InstanceIds,Values=$INSTANCE_ID" \
  --query 'InstanceInformationList[0].{Status:PingStatus,Agent:AgentVersion,OS:PlatformName,IP:IPAddress}' \
  --output table \
  --profile brewbase-lab
# Expected: PingStatus: Online
```

---

## Task 2: Run Command on all production instances

```bash
# Send command and capture command ID
CMD_ID=$(aws ssm send-command \
  --document-name AWS-RunShellScript \
  --targets '[{"Key":"tag:Environment","Values":["production"]}]' \
  --parameters '{"commands":["hostname","df -h"]}' \
  --comment "L27 hands-on lab: hostname and disk usage" \
  --query 'Command.CommandId' --output text \
  --profile brewbase-lab)

echo "Command ID: $CMD_ID"

# Wait for completion (poll until all invocations complete)
sleep 10

# List command output per instance
aws ssm list-command-invocations \
  --command-id "$CMD_ID" \
  --details \
  --query 'CommandInvocations[*].{Instance:InstanceId,Status:Status,Output:CommandPlugins[0].Output}' \
  --output table \
  --profile brewbase-lab
```

---

## Task 3: Create Parameter Store parameters

```bash
# Non-sensitive config: String type
aws ssm put-parameter \
  --name /brewbase/production/db-host \
  --type String \
  --value "brewbase-pg.cluster-abc123.ap-south-1.rds.amazonaws.com" \
  --description "Brewbase RDS cluster endpoint" \
  --profile brewbase-lab

aws ssm put-parameter \
  --name /brewbase/production/queue-url \
  --type String \
  --value "https://sqs.ap-south-1.amazonaws.com/123456789012/brewbase-orders" \
  --description "Brewbase SQS order queue URL" \
  --profile brewbase-lab

# Verify: retrieve all parameters by path
aws ssm get-parameters-by-path \
  --path /brewbase/production \
  --query 'Parameters[*].{Name:Name,Type:Type,Value:Value}' \
  --output table \
  --profile brewbase-lab
```

---

## Task 4: Session Manager — start a session and retrieve a parameter

```bash
# Start a session (this opens an interactive shell — requires a terminal)
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab

# Inside the session, retrieve the parameter using instance metadata credentials:
# DB_HOST=$(aws ssm get-parameter \
#   --name /brewbase/production/db-host \
#   --query 'Parameter.Value' --output text \
#   --region ap-south-1)
# echo "DB host: $DB_HOST"
# exit
```

---

## Task 5: Create a custom Patch Manager patch baseline

```bash
# Create a custom patch baseline for Amazon Linux 2023
BASELINE_ID=$(aws ssm create-patch-baseline \
  --name brewbase-prod-al2023 \
  --description "Brewbase production: Critical+Important patches, 7-day delay" \
  --operating-system AMAZON_LINUX_2023 \
  --approval-rules '{"PatchRules":[{"PatchFilterGroup":{"PatchFilters":[{"Key":"CLASSIFICATION","Values":["Security","Bugfix"]},{"Key":"SEVERITY","Values":["Critical","Important"]}]},"ApproveAfterDays":7,"EnableNonSecurity":false}]}' \
  --query 'BaselineId' --output text \
  --profile brewbase-lab)

echo "Baseline ID: $BASELINE_ID"

# Register the baseline for the PatchGroup tag value
aws ssm register-default-patch-baseline \
  --baseline-id "$BASELINE_ID" \
  --profile brewbase-lab

# Associate the baseline with the PatchGroup tag value
aws ssm register-patch-baseline-for-patch-group \
  --baseline-id "$BASELINE_ID" \
  --patch-group brewbase-prod \
  --profile brewbase-lab

# Tag the EC2 instance with the PatchGroup (run on EC2 instance or via console)
aws ec2 create-tags \
  --resources $INSTANCE_ID \
  --tags Key=PatchGroup,Value=brewbase-prod \
  --profile brewbase-lab

# Run a patch scan (Scan only — does not install patches)
aws ssm send-command \
  --document-name AWS-RunPatchBaseline \
  --targets "Key=instanceids,Values=$INSTANCE_ID" \
  --parameters '{"Operation":["Scan"]}' \
  --comment "L27: Patch compliance scan" \
  --profile brewbase-lab

echo "Patch baseline configured for brewbase-prod"
```
