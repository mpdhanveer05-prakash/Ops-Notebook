# LAB08 — Secure Brewbase tiers with chained security groups

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** ~$0.02 for 1 hour: 2 × t3.micro at $0.0104/hr (free if Free Tier active). S3 flow log storage negligible.  
**Estimated time:** ~60 minutes (plus 15 min wait for Flow Logs to appear)  

## Objective

Create the Brewbase three-tier security group chain (ALB → App → Database), enable VPC Flow Logs to S3, trigger a denied connection from the wrong tier, find the REJECT record in Flow Logs, and document the finding. Confirm that security group chaining works correctly by verifying that a cross-tier deny is in place and intentional.

## Prerequisites

- Brewbase VPC from LAB06 (VPC, subnets, route tables in place)
- `brewbase-instance-profile` exists from LAB03
- `brewbase-lab` CLI profile

## Steps

### Part A: Create the security group chain

1. Create `SG-ALB` (internet-facing, 443/80 inbound, 8080 to SG-APP outbound):
```bash
SG_ALB=$(aws ec2 create-security-group \
  --group-name SG-ALB \
  --description "Internet-facing ALB security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress --group-id $SG_ALB \
  --ip-permissions '[
    {"IpProtocol":"tcp","FromPort":443,"ToPort":443,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]},
    {"IpProtocol":"tcp","FromPort":80,"ToPort":80,"IpRanges":[{"CidrIp":"0.0.0.0/0"}]}
  ]' --profile brewbase-lab
```

2. Create `SG-APP` (8080 inbound from SG-ALB; 5432/6379 outbound to SG-DB):
```bash
SG_APP=$(aws ec2 create-security-group \
  --group-name SG-APP \
  --description "Application tier security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress --group-id $SG_APP \
  --ip-permissions "[{\"IpProtocol\":\"tcp\",\"FromPort\":8080,\"ToPort\":8080,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_ALB\"}]}]" \
  --profile brewbase-lab
```

3. Create `SG-DB` (5432 and 6379 inbound from SG-APP; remove default all-outbound):
```bash
SG_DB=$(aws ec2 create-security-group \
  --group-name SG-DB \
  --description "Database tier security group" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress --group-id $SG_DB \
  --ip-permissions "[
    {\"IpProtocol\":\"tcp\",\"FromPort\":5432,\"ToPort\":5432,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\"}]},
    {\"IpProtocol\":\"tcp\",\"FromPort\":6379,\"ToPort\":6379,\"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\"}]}
  ]" --profile brewbase-lab
aws ec2 revoke-security-group-egress --group-id $SG_DB \
  --ip-permissions '[{"IpProtocol":"-1","IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]' \
  --profile brewbase-lab
echo "Security groups: ALB=$SG_ALB, APP=$SG_APP, DB=$SG_DB"
```

### Part B: Enable VPC Flow Logs to S3

4. Create an S3 bucket for Flow Logs:
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)
FLOW_BUCKET="brewbase-flow-logs-$ACCOUNT_ID"
aws s3 mb s3://$FLOW_BUCKET --region ap-south-1 --profile brewbase-lab
```

5. Enable VPC Flow Logs:
```bash
aws ec2 create-flow-logs \
  --resource-type VPC \
  --resource-ids $VPC_ID \
  --traffic-type ALL \
  --log-destination-type s3 \
  --log-destination "arn:aws:s3:::$FLOW_BUCKET" \
  --profile brewbase-lab
```

### Part C: Launch test instances and trigger a denial

6. Launch an ALB-tier instance (with SG-ALB) and a DB-tier instance (with SG-DB):
```bash
INST_ALB=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro --subnet-id $PUB_A \
  --associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_ALB \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab08-alb}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)

INST_DB=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro --subnet-id $DATA_A \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_DB \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab08-db}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)
aws ec2 wait instance-running --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
```

7. Connect to the ALB instance via SSM and attempt a denied connection:
```bash
aws ssm start-session --target $INST_ALB --profile brewbase-lab
```

Inside the session:
```bash
DB_IP=$(curl -s http://169.254.169.254/latest/meta-data/local-ipv4) # (use the DB instance IP)
# Replace DB_IP below with the actual DB instance private IP
nc -zv <DB_PRIVATE_IP> 5432 -w 5
# Expected: Connection timed out or refused — REJECT in Flow Logs
exit
```

### Part D: Find the REJECT record in Flow Logs

8. Wait 15 minutes, then check the S3 bucket for flow log files:
```bash
aws s3 ls s3://$FLOW_BUCKET/ --recursive --profile brewbase-lab
```

9. Download and inspect the most recent log file:
```bash
# Download and decompress
aws s3 cp s3://$FLOW_BUCKET/<path-from-step-8> /tmp/flow.log.gz --profile brewbase-lab
gunzip /tmp/flow.log.gz
# Find REJECT records for port 5432
grep "5432" /tmp/flow.log | grep "REJECT"
```

Expected log line format:
```
2 123456789012 eni-xxxx 10.0.1.5 10.0.21.10 54321 5432 6 1 44 1700000000 1700000600 REJECT OK
```

The `action=REJECT` with `dstport=5432` from the ALB instance IP to the DB instance IP confirms the security group chain is working correctly.

## Validation

Success criteria:
- `SG-APP` has inbound 8080 from `SG-ALB` (using group reference)
- `SG-DB` has inbound 5432 and 6379 from `SG-APP` (using group references)
- `SG-DB` has no outbound rules
- Flow Logs show a REJECT record for the cross-tier (ALB → DB) connection attempt
- Flow Logs show no REJECT for in-tier connections (SG-APP → SG-DB on 5432)

## Cleanup

```bash
aws ec2 terminate-instances --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_DB --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_APP --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_ALB --profile brewbase-lab
aws s3 rb s3://$FLOW_BUCKET --force --profile brewbase-lab
```

## Stretch goals (optional)

1. Use CloudWatch Logs Insights to query a CloudWatch-based Flow Log group: find the top 10 source IPs by number of REJECT records in the last hour.
2. Add `SG-APP` to the ALB instance and verify that it can now reach the DB instance on port 5432 (and that Flow Logs show ACCEPT for that connection).
3. Add a NACL to the data subnet that explicitly denies SSH (port 22) from all sources. Verify this appears as a REJECT in Flow Logs (even though SG-DB already does not allow SSH).
