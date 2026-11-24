# C17-L07 — Egress options: NAT Gateway, VPC Endpoints and PrivateLink: Practical Assignment Solution

## Step 1: Create Gateway Endpoint for S3

```bash
# Add S3 Gateway Endpoint to the private route table
GW_EP=$(aws ec2 create-vpc-endpoint \
  --vpc-id $VPC_ID \
  --service-name com.amazonaws.ap-south-1.s3 \
  --route-table-ids $PRIV_RT \
  --vpc-endpoint-type Gateway \
  --policy-document '{
    "Version":"2012-10-17",
    "Statement":[{
      "Effect":"Allow",
      "Principal":"*",
      "Action":["s3:GetObject","s3:PutObject","s3:ListBucket"],
      "Resource":["arn:aws:s3:::brewbase-*","arn:aws:s3:::brewbase-*/*"]
    }]
  }' \
  --query 'VpcEndpoint.VpcEndpointId' --output text \
  --profile brewbase-lab)
echo "Gateway Endpoint: $GW_EP"

# Verify route entry was added
aws ec2 describe-route-tables --route-table-ids $PRIV_RT \
  --query 'RouteTables[0].Routes[?GatewayId!=null]' \
  --profile brewbase-lab
# Expected: a route with DestinationPrefixListId (pl-xxxx) pointing to the vpce- endpoint
```

## Step 2: Create three SSM Interface Endpoints

```bash
# Security group for endpoints — allows HTTPS from VPC
SG_EP=$(aws ec2 create-security-group \
  --group-name brewbase-endpoints-sg \
  --description "HTTPS from VPC for interface endpoints" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress \
  --group-id $SG_EP \
  --protocol tcp --port 443 --cidr 10.0.0.0/16 \
  --profile brewbase-lab

# Create three SSM interface endpoints
for SVC in ssm ec2messages ssmmessages; do
  EP_ID=$(aws ec2 create-vpc-endpoint \
    --vpc-id $VPC_ID \
    --service-name com.amazonaws.ap-south-1.$SVC \
    --vpc-endpoint-type Interface \
    --subnet-ids $PRIV_A $PRIV_B \
    --security-group-ids $SG_EP \
    --private-dns-enabled \
    --query 'VpcEndpoint.VpcEndpointId' --output text \
    --profile brewbase-lab)
  echo "Created interface endpoint $SVC: $EP_ID"
done
```

## Step 3: Test SSM Session Manager from private subnet instance

```bash
# Start session (should work via interface endpoint, not NAT Gateway)
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab

# Inside the session, verify SSM hostname resolves to private IP
nslookup ssm.ap-south-1.amazonaws.com
# Expected: returns 10.0.11.x or 10.0.12.x (private subnet IP of the ENI)
# NOT a public IP (52.x.x.x range)

exit
```

## Step 4: Upload a file to S3 and verify Gateway Endpoint is used

```bash
# Create an S3 bucket for testing
aws s3 mb s3://brewbase-lab07-test --region ap-south-1 --profile brewbase-lab

# Start a session and upload from the private subnet instance
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the SSM session:
```bash
# Upload a file — should use Gateway Endpoint (no NAT Gateway traffic)
echo "brewbase test" > /tmp/test.txt
aws s3 cp /tmp/test.txt s3://brewbase-lab07-test/test.txt --region ap-south-1
# Expected: upload successful

# Check S3 route (should show the pl- prefix list route, not the NAT Gateway)
ip route show
# The S3 upload traffic goes to 10.x.x.x (private prefix list addresses), not via NAT
```

Outside the session, confirm NAT Gateway bytes did not increase for S3 traffic:
```bash
# Check NAT Gateway CloudWatch metric BytesOutToDestination
# (In a lab environment, compare with/without gateway endpoint — NAT bytes should be lower)
aws cloudwatch get-metric-statistics \
  --namespace AWS/NATGateway \
  --metric-name BytesOutToDestination \
  --dimensions Name=NatGatewayId,Value=$NAT_ID \
  --start-time "$(date -u -d '10 minutes ago' +%Y-%m-%dT%H:%M:%SZ)" \
  --end-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --period 60 --statistics Sum \
  --profile brewbase-lab
```

## Cleanup

```bash
# Delete the S3 bucket
aws s3 rb s3://brewbase-lab07-test --force --profile brewbase-lab

# Delete all VPC endpoints
aws ec2 describe-vpc-endpoints --filters Name=vpc-id,Values=$VPC_ID \
  --query 'VpcEndpoints[*].VpcEndpointId' --output text --profile brewbase-lab
# Then for each endpoint ID:
# aws ec2 delete-vpc-endpoints --vpc-endpoint-ids vpce-xxxx --profile brewbase-lab

# Delete endpoint security group
aws ec2 delete-security-group --group-id $SG_EP --profile brewbase-lab
```
