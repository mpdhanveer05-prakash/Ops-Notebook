# C17-L08 — Security groups and VPC Flow Logs: Practical Assignment Solution

## Step 1: Create the three-tier security group chain

```bash
# Create SG-ALB
SG_ALB=$(aws ec2 create-security-group \
  --group-name SG-ALB \
  --description "Internet-facing ALB: 443 and 80 inbound; 8080 to SG-APP outbound" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

# Create SG-APP
SG_APP=$(aws ec2 create-security-group \
  --group-name SG-APP \
  --description "Application tier: 8080 from SG-ALB inbound; 5432/6379 to SG-DB outbound" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

# Create SG-DB
SG_DB=$(aws ec2 create-security-group \
  --group-name SG-DB \
  --description "Database tier: 5432/6379 from SG-APP inbound; no outbound" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)

# SG-ALB inbound: 443 and 80 from internet
aws ec2 authorize-security-group-ingress --group-id $SG_ALB \
  --ip-permissions '[
    {"IpProtocol":"tcp","FromPort":443,"ToPort":443,"IpRanges":[{"CidrIp":"0.0.0.0/0","Description":"HTTPS from internet"}]},
    {"IpProtocol":"tcp","FromPort":80,"ToPort":80,"IpRanges":[{"CidrIp":"0.0.0.0/0","Description":"HTTP from internet for redirect"}]}
  ]' --profile brewbase-lab

# SG-APP inbound: 8080 from SG-ALB
aws ec2 authorize-security-group-ingress --group-id $SG_APP \
  --ip-permissions "[{
    \"IpProtocol\":\"tcp\",\"FromPort\":8080,\"ToPort\":8080,
    \"UserIdGroupPairs\":[{\"GroupId\":\"$SG_ALB\",\"Description\":\"From ALB on app port\"}]
  }]" --profile brewbase-lab

# SG-DB inbound: 5432 from SG-APP
aws ec2 authorize-security-group-ingress --group-id $SG_DB \
  --ip-permissions "[{
    \"IpProtocol\":\"tcp\",\"FromPort\":5432,\"ToPort\":5432,
    \"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\",\"Description\":\"PostgreSQL from app tier\"}]
  },{
    \"IpProtocol\":\"tcp\",\"FromPort\":6379,\"ToPort\":6379,
    \"UserIdGroupPairs\":[{\"GroupId\":\"$SG_APP\",\"Description\":\"Valkey from app tier\"}]
  }]" --profile brewbase-lab

# Remove default all-outbound rule from SG-DB (database should not initiate connections)
aws ec2 revoke-security-group-egress --group-id $SG_DB \
  --ip-permissions '[{"IpProtocol":"-1","IpRanges":[{"CidrIp":"0.0.0.0/0"}]}]' \
  --profile brewbase-lab

echo "Security groups created: ALB=$SG_ALB, APP=$SG_APP, DB=$SG_DB"
```

## Step 2: Enable VPC Flow Logs to S3

```bash
# Create S3 bucket for flow logs
FLOW_BUCKET="brewbase-flow-logs-$(aws sts get-caller-identity --query Account --output text --profile brewbase-lab)"
aws s3 mb s3://$FLOW_BUCKET --region ap-south-1 --profile brewbase-lab

# Set 30-day lifecycle policy on the bucket
aws s3api put-bucket-lifecycle-configuration \
  --bucket $FLOW_BUCKET \
  --lifecycle-configuration '{
    "Rules":[{
      "ID":"expire-flow-logs",
      "Status":"Enabled",
      "Filter":{"Prefix":""},
      "Expiration":{"Days":30}
    }]
  }' --profile brewbase-lab

# Enable Flow Logs on the VPC
aws ec2 create-flow-logs \
  --resource-type VPC \
  --resource-ids $VPC_ID \
  --traffic-type ALL \
  --log-destination-type s3 \
  --log-destination "arn:aws:s3:::$FLOW_BUCKET" \
  --profile brewbase-lab
```

## Step 3: Launch two test instances

```bash
# Instance with SG-ALB in public subnet
INST_ALB=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $PUB_A \
  --associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_ALB \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab08-alb}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)

# Instance with SG-DB in data subnet
INST_DB=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $DATA_A \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_DB \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab08-db}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)

aws ec2 wait instance-running --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
DB_PRIVATE_IP=$(aws ec2 describe-instances --instance-ids $INST_DB \
  --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text --profile brewbase-lab)
echo "DB instance private IP: $DB_PRIVATE_IP"
```

## Step 4: Trigger a denied connection and find it in Flow Logs

```bash
# Connect to the ALB-tier instance via SSM
aws ssm start-session --target $INST_ALB --profile brewbase-lab
```

Inside the session:
```bash
# Attempt TCP connection to DB instance on port 5432
# SG-ALB has no egress to SG-DB on port 5432 — this should fail
nc -zv <DB_PRIVATE_IP> 5432 -w 5 || echo "Connection DENIED (expected — SG-ALB cannot reach SG-DB on 5432)"
# timeout is expected
exit
```

After ~15 minutes, query Flow Logs in S3:
```bash
# List flow log files (after 15+ minutes)
aws s3 ls s3://$FLOW_BUCKET/ --recursive --profile brewbase-lab

# Download a log file and grep for REJECT on port 5432
aws s3 cp s3://$FLOW_BUCKET/<path-to-log-file> /tmp/flow.log.gz --profile brewbase-lab
gunzip /tmp/flow.log.gz
grep "5432.*REJECT\|REJECT.*5432" /tmp/flow.log
# Expected: a line with dstport=5432 and action=REJECT from the ALB instance's private IP
```

## Step 5: Fix by adding SG-APP (not SG-ALB) and verify ACCEPT

The correct fix is NOT to add SG-ALB access to SG-DB — the ALB should not reach the database directly. The flow should be ALB → SG-APP → SG-DB. This is intentional. Document the finding: "SG-ALB to SG-DB port 5432 is correctly blocked; traffic must route through SG-APP."

## Cleanup

```bash
aws ec2 terminate-instances --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INST_ALB $INST_DB --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_DB --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_APP --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_ALB --profile brewbase-lab
aws s3 rb s3://$FLOW_BUCKET --force --profile brewbase-lab
```
