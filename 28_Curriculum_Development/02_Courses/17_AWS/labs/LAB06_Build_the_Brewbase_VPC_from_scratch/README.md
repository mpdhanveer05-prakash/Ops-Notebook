# LAB06 — Build the Brewbase VPC from scratch

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** ~$0.14 for 2 hours: NAT Gateway $0.045/hour, Elastic IP free when attached. t3.micro free if Free Tier active, else ~$0.0104/hour.  
**Estimated time:** ~90 minutes  

## Objective

Build the Brewbase three-tier VPC from scratch using only the CLI: public subnets (ALB, NAT Gateway), private subnets (compute), and data subnets (databases), across two AZs. Launch a private subnet instance, connect via SSM Session Manager, and confirm outbound internet access flows through the NAT Gateway.

## Prerequisites

- C17-LAB01, C17-LAB02, C17-LAB03 completed (`brewbase-instance-profile` exists)
- `brewbase-lab` CLI profile configured
- `aws ssm` plugin installed for Session Manager connections

## Steps

### Part A: Create the VPC and subnets

1. Create the VPC with CIDR `10.0.0.0/16` and enable DNS hostnames:
```bash
VPC_ID=$(aws ec2 create-vpc \
  --cidr-block 10.0.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-vpc},{Key=Project,Value=brewbase}]' \
  --query 'Vpc.VpcId' --output text --profile brewbase-lab)
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-hostnames --profile brewbase-lab
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-support --profile brewbase-lab
echo "VPC: $VPC_ID"
```

2. Create the Internet Gateway and attach it to the VPC:
```bash
IGW_ID=$(aws ec2 create-internet-gateway \
  --tag-specifications 'ResourceType=internet-gateway,Tags=[{Key=Name,Value=brewbase-igw}]' \
  --query 'InternetGateway.InternetGatewayId' --output text --profile brewbase-lab)
aws ec2 attach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --profile brewbase-lab
```

3. Create all six subnets (two each for public, private, data):
```bash
PUB_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.1.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PUB_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.2.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PRIV_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.11.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PRIV_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.12.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
DATA_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.21.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-data-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
DATA_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.22.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-data-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
```

### Part B: Route tables and NAT Gateway

4. Create the public route table (routes to IGW) and associate with public subnets:
```bash
PUB_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-public-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PUB_RT \
  --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_B --profile brewbase-lab
```

5. Create the NAT Gateway in the AZ-a public subnet:
```bash
EIP_ALLOC=$(aws ec2 allocate-address --domain vpc --query 'AllocationId' --output text --profile brewbase-lab)
NAT_ID=$(aws ec2 create-nat-gateway --subnet-id $PUB_A --allocation-id $EIP_ALLOC \
  --tag-specifications 'ResourceType=natgateway,Tags=[{Key=Name,Value=brewbase-nat-1a}]' \
  --query 'NatGateway.NatGatewayId' --output text --profile brewbase-lab)
echo "Waiting for NAT Gateway to become available..."
aws ec2 wait nat-gateway-available --nat-gateway-ids $NAT_ID --profile brewbase-lab
echo "NAT Gateway ready: $NAT_ID"
```

6. Create the private route table (routes to NAT Gateway) and data route table (no internet route):
```bash
PRIV_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-private-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PRIV_RT \
  --destination-cidr-block 0.0.0.0/0 --nat-gateway-id $NAT_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_B --profile brewbase-lab

DATA_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-data-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 associate-route-table --route-table-id $DATA_RT --subnet-id $DATA_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $DATA_RT --subnet-id $DATA_B --profile brewbase-lab
```

### Part C: Launch a private subnet instance and test

7. Create a security group for the test instance (SSM needs outbound 443):
```bash
SG_ID=$(aws ec2 create-security-group \
  --group-name brewbase-lab06-sg \
  --description "Lab06 test instance SG" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
```

8. Launch a t3.micro instance in the private subnet (no public IP):
```bash
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $PRIV_A \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_ID \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab06-test},{Key=Project,Value=brewbase}]' \
  --query 'Instances[0].InstanceId' --output text \
  --profile brewbase-lab)
aws ec2 wait instance-running --instance-ids $INSTANCE_ID --profile brewbase-lab
echo "Instance running: $INSTANCE_ID"
```

9. Connect via SSM Session Manager (no SSH key needed):
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

10. Inside the SSM session, confirm internet access via NAT Gateway:
```bash
# Should return the NAT Gateway's Elastic IP (not an instance IP)
curl https://checkip.amazonaws.com

# Confirm no public IP on the instance
curl -s http://169.254.169.254/latest/meta-data/public-ipv4 || echo "No public IP — correct"
```

11. Confirm the instance private IP is in the private subnet CIDR (10.0.11.x):
```bash
ip addr show eth0 | grep 'inet '
# Expected: inet 10.0.11.x/24
exit
```

12. Verify data subnet has no internet route:
```bash
aws ec2 describe-route-tables --route-table-ids $DATA_RT \
  --query 'RouteTables[0].Routes' --profile brewbase-lab
# Expected: only the local 10.0.0.0/16 route — no 0.0.0.0/0
```

## Validation

Success criteria:
- `curl https://checkip.amazonaws.com` from the private subnet instance returns the NAT Gateway EIP
- The instance has no public IP
- The data subnet route table has no `0.0.0.0/0` route
- All six subnets are in the correct AZs and CIDRs

## Cleanup

```bash
# Terminate instance first
aws ec2 terminate-instances --instance-ids $INSTANCE_ID --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INSTANCE_ID --profile brewbase-lab

# Delete NAT Gateway (stops billing)
aws ec2 delete-nat-gateway --nat-gateway-id $NAT_ID --profile brewbase-lab
# Wait ~1 minute for deletion before releasing EIP
sleep 60
aws ec2 release-address --allocation-id $EIP_ALLOC --profile brewbase-lab

# Detach and delete IGW
aws ec2 detach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --profile brewbase-lab
aws ec2 delete-internet-gateway --internet-gateway-id $IGW_ID --profile brewbase-lab

# Delete subnets
for SUBNET_ID in $PUB_A $PUB_B $PRIV_A $PRIV_B $DATA_A $DATA_B; do
  aws ec2 delete-subnet --subnet-id $SUBNET_ID --profile brewbase-lab
done

# Delete route tables
for RT_ID in $PUB_RT $PRIV_RT $DATA_RT; do
  aws ec2 delete-route-table --route-table-id $RT_ID --profile brewbase-lab
done

# Delete security group and VPC
aws ec2 delete-security-group --group-id $SG_ID --profile brewbase-lab
aws ec2 delete-vpc --vpc-id $VPC_ID --profile brewbase-lab
```

## Stretch goals (optional)

1. Add a second NAT Gateway in AZ-b and a second private route table pointing to it. Verify that each private subnet's route table uses its own AZ's NAT Gateway.
2. Enable VPC Flow Logs on the VPC, send them to CloudWatch Logs, and trigger a curl request from the test instance. Find the flow log entry for the outbound connection.
3. Add a NACL to the data subnets that explicitly denies all traffic from outside the VPC CIDR (10.0.0.0/16). Verify that the private subnet instance cannot reach the data subnet.
