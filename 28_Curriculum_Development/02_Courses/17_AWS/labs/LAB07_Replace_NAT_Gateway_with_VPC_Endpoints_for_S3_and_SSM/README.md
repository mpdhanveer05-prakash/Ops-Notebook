# LAB07 — Replace NAT Gateway with VPC Endpoints for S3 and SSM

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** ~$0.14 for interface endpoints (3 × $0.01/hr × 2 AZs = $0.06/hr). NAT Gateway costs saved during lab. t3.micro free if Free Tier active.  
**Estimated time:** ~90 minutes  

## Objective

Starting from the Brewbase VPC (LAB06), add a Gateway Endpoint for S3 and three Interface Endpoints for SSM. Delete the NAT Gateway and confirm that S3 access and SSM Session Manager still work from a private subnet instance. Verify that an internet curl command now fails (no NAT Gateway) while S3 and SSM continue working via their endpoints.

## Prerequisites

- LAB06 VPC resources still running (VPC, subnets, NAT Gateway, private subnet instance with `brewbase-instance-profile`)
- `brewbase-lab` CLI profile configured

## Steps

### Part A: Create the VPC Endpoints

1. Create the S3 Gateway Endpoint and add its route to the private route table:
```bash
GW_EP=$(aws ec2 create-vpc-endpoint \
  --vpc-id $VPC_ID \
  --service-name com.amazonaws.ap-south-1.s3 \
  --route-table-ids $PRIV_RT \
  --vpc-endpoint-type Gateway \
  --query 'VpcEndpoint.VpcEndpointId' --output text \
  --profile brewbase-lab)
echo "S3 Gateway Endpoint: $GW_EP"
```

2. Create a security group for the interface endpoints (allows port 443 from VPC):
```bash
SG_EP=$(aws ec2 create-security-group \
  --group-name brewbase-endpoints-sg \
  --description "HTTPS from VPC for interface endpoints" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress \
  --group-id $SG_EP \
  --protocol tcp --port 443 --cidr 10.0.0.0/16 \
  --profile brewbase-lab
```

3. Create the three SSM interface endpoints with private DNS enabled:
```bash
for SVC in ssm ec2messages ssmmessages; do
  aws ec2 create-vpc-endpoint \
    --vpc-id $VPC_ID \
    --service-name com.amazonaws.ap-south-1.$SVC \
    --vpc-endpoint-type Interface \
    --subnet-ids $PRIV_A $PRIV_B \
    --security-group-ids $SG_EP \
    --private-dns-enabled \
    --profile brewbase-lab
  echo "Created: $SVC"
done
```

4. Wait for all endpoints to become available:
```bash
aws ec2 describe-vpc-endpoints \
  --filters Name=vpc-id,Values=$VPC_ID \
  --query 'VpcEndpoints[*].{Id:VpcEndpointId,State:State,Service:ServiceName}' \
  --profile brewbase-lab
# Wait until all show State: available
```

### Part B: Verify endpoints work before removing NAT Gateway

5. Connect to the private subnet instance via SSM and test S3 access:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Test S3 access via Gateway Endpoint
aws s3 ls --region ap-south-1
echo "test" | aws s3 cp - s3://brewbase-lab07-test/test.txt --region ap-south-1

# Check that SSM hostname resolves to a private IP (endpoint ENI)
nslookup ssm.ap-south-1.amazonaws.com
# Expected: 10.0.11.x or 10.0.12.x — NOT a public IP

# Test internet access (this should still work while NAT Gateway is up)
curl --max-time 5 https://checkip.amazonaws.com && echo "internet works"
exit
```

### Part C: Delete the NAT Gateway

6. Delete the NAT Gateway:
```bash
aws ec2 delete-nat-gateway --nat-gateway-id $NAT_ID --profile brewbase-lab
echo "NAT Gateway deletion initiated. Wait 60s before testing."
sleep 60
```

7. Update the private route table to remove the NAT Gateway route (optional — it becomes inactive when the NAT Gateway is deleted, but removing it makes the routing explicit):
```bash
aws ec2 delete-route \
  --route-table-id $PRIV_RT \
  --destination-cidr-block 0.0.0.0/0 \
  --profile brewbase-lab
```

### Part D: Verify endpoints still work, internet does not

8. Reconnect via SSM Session Manager (this should work via SSM interface endpoints):
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Test S3 — should still work via Gateway Endpoint
aws s3 ls --region ap-south-1
echo "SUCCESS: S3 works via Gateway Endpoint"

# Test internet — should FAIL (no NAT Gateway)
curl --max-time 10 https://checkip.amazonaws.com || echo "EXPECTED: Internet blocked (no NAT Gateway)"

# Test SSM connectivity (the fact that you are in this session proves SSM works)
echo "SUCCESS: SSM Session Manager works via Interface Endpoint"
exit
```

9. Verify route table shows no `0.0.0.0/0` route:
```bash
aws ec2 describe-route-tables --route-table-ids $PRIV_RT \
  --query 'RouteTables[0].Routes' --profile brewbase-lab
# Expected: only 10.0.0.0/16 local route and the S3 prefix list route (pl-xxxx)
```

## Validation

Success criteria:
- `aws s3 ls` works from the private subnet instance (via Gateway Endpoint)
- SSM Session Manager connects (via interface endpoints)
- `curl https://checkip.amazonaws.com` times out (no internet route)
- Private route table has no `0.0.0.0/0` route
- `nslookup ssm.ap-south-1.amazonaws.com` returns a private IP (10.0.x.x)

## Cleanup

```bash
# Empty and delete the test S3 bucket
aws s3 rb s3://brewbase-lab07-test --force --profile brewbase-lab

# Delete all VPC endpoints
EP_IDS=$(aws ec2 describe-vpc-endpoints \
  --filters Name=vpc-id,Values=$VPC_ID \
  --query 'VpcEndpoints[*].VpcEndpointId' --output text \
  --profile brewbase-lab)
aws ec2 delete-vpc-endpoints --vpc-endpoint-ids $EP_IDS --profile brewbase-lab

# Delete endpoint security group (after endpoints are deleted)
aws ec2 delete-security-group --group-id $SG_EP --profile brewbase-lab

# Release the Elastic IP from the deleted NAT Gateway
aws ec2 release-address --allocation-id $EIP_ALLOC --profile brewbase-lab

# Terminate the test instance
aws ec2 terminate-instances --instance-ids $INSTANCE_ID --profile brewbase-lab

# (Optional: clean up full VPC from LAB06)
```

## Stretch goals (optional)

1. Add an interface endpoint for `com.amazonaws.ap-south-1.secretsmanager`. Retrieve a secret from Secrets Manager in the private subnet instance and confirm it works without internet access.
2. Write an S3 endpoint policy that restricts access to only your account's buckets and denies all other bucket access. Test by trying to list a public bucket from the instance.
3. Enable VPC Flow Logs on the private subnets. Run a few S3 uploads, then check the flow logs to confirm the traffic flows to `10.x.x.x` addresses (endpoint IPs) rather than internet IPs.
