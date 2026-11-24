# C17-L09 — VPC Peering and Transit Gateway: Practical Assignment Solution

## Step 1: Create a second VPC with a non-overlapping CIDR

```bash
VPC_B=$(aws ec2 create-vpc --cidr-block 10.1.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-staging-vpc},{Key=Project,Value=brewbase}]' \
  --query 'Vpc.VpcId' --output text --profile brewbase-lab)
aws ec2 modify-vpc-attribute --vpc-id $VPC_B --enable-dns-hostnames --profile brewbase-lab
aws ec2 modify-vpc-attribute --vpc-id $VPC_B --enable-dns-support --profile brewbase-lab

# Create a private subnet in the staging VPC
PRIV_B_SUBNET=$(aws ec2 create-subnet \
  --vpc-id $VPC_B --cidr-block 10.1.11.0/24 --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=staging-private-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

# Create a route table for the staging VPC private subnet
RT_STAGING=$(aws ec2 create-route-table --vpc-id $VPC_B \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=staging-private-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 associate-route-table --route-table-id $RT_STAGING --subnet-id $PRIV_B_SUBNET --profile brewbase-lab

echo "Staging VPC: $VPC_B, Subnet: $PRIV_B_SUBNET"
```

## Step 2: Create the VPC Peering connection

```bash
# Create peering connection (requester = prod VPC, accepter = staging VPC)
PEERING_ID=$(aws ec2 create-vpc-peering-connection \
  --vpc-id $VPC_ID \
  --peer-vpc-id $VPC_B \
  --tag-specifications 'ResourceType=vpc-peering-connection,Tags=[{Key=Name,Value=prod-to-staging-peer}]' \
  --query 'VpcPeeringConnection.VpcPeeringConnectionId' --output text \
  --profile brewbase-lab)
echo "Peering connection: $PEERING_ID"

# Accept the peering connection (same account — requester and accepter are the same)
aws ec2 accept-vpc-peering-connection \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab

# Verify the peering is active
aws ec2 describe-vpc-peering-connections \
  --vpc-peering-connection-ids $PEERING_ID \
  --query 'VpcPeeringConnections[0].Status.Code' --output text \
  --profile brewbase-lab
# Expected: active
```

## Step 3: Add routes in both VPCs

```bash
# In prod VPC private route table: route to staging CIDR via peering
aws ec2 create-route \
  --route-table-id $PRIV_RT \
  --destination-cidr-block 10.1.0.0/16 \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab

# In staging VPC route table: route to prod CIDR via peering
aws ec2 create-route \
  --route-table-id $RT_STAGING \
  --destination-cidr-block 10.0.0.0/16 \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab

echo "Routes added in both VPCs"
```

## Step 4: Launch instances and verify connectivity

```bash
# Create a security group in staging VPC
SG_STAGING=$(aws ec2 create-security-group \
  --group-name brewbase-staging-test-sg \
  --description "Allow ping from prod VPC" \
  --vpc-id $VPC_B \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress --group-id $SG_STAGING \
  --protocol icmp --port -1 --cidr 10.0.0.0/16 --profile brewbase-lab

# Launch a test instance in the staging VPC
INST_STAGING=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $PRIV_B_SUBNET \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_STAGING \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab09-staging}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)
aws ec2 wait instance-running --instance-ids $INST_STAGING --profile brewbase-lab

STAGING_IP=$(aws ec2 describe-instances --instance-ids $INST_STAGING \
  --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text --profile brewbase-lab)
echo "Staging instance private IP: $STAGING_IP"
```

From the prod VPC instance (via SSM):
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
# Inside the session:
ping -c 3 <STAGING_IP>  # Replace with the staging instance IP from above
# Expected: 3 packets received — peering works!
exit
```

## Step 5: Explain overlapping CIDR failure

If VPC-A has CIDR `10.0.0.0/16` and VPC-B has CIDR `10.0.1.0/24`:
- `10.0.1.0/24` is a subset of `10.0.0.0/16` (all addresses in `10.0.1.0/24` are within `10.0.0.0/16`)
- AWS would reject the peering connection with error: "The VPC CIDR block is not allowed to be in an overlapping range"
- Even if the connection could be created, routing would be ambiguous: a packet to `10.0.1.5` would match both the local `10.0.0.0/16` route (direct, local) and any route to VPC-B, making the routing table ambiguous and preventing predictable connectivity

## Cleanup

```bash
aws ec2 terminate-instances --instance-ids $INST_STAGING --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INST_STAGING --profile brewbase-lab
aws ec2 delete-vpc-peering-connection --vpc-peering-connection-id $PEERING_ID --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_STAGING --profile brewbase-lab
aws ec2 delete-route-table --route-table-id $RT_STAGING --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $PRIV_B_SUBNET --profile brewbase-lab
aws ec2 delete-vpc --vpc-id $VPC_B --profile brewbase-lab
# Also remove the peering route from prod VPC private route table
aws ec2 delete-route --route-table-id $PRIV_RT \
  --destination-cidr-block 10.1.0.0/16 --profile brewbase-lab
```
