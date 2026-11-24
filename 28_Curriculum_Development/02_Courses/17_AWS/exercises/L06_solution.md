# C17-L06 — VPC fundamentals: subnets, route tables and gateways: Practical Assignment Solution

## Step 1: Create the full Brewbase VPC

```bash
# 1a. Create VPC
VPC_ID=$(aws ec2 create-vpc \
  --cidr-block 10.0.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-vpc},{Key=Project,Value=brewbase},{Key=Environment,Value=lab}]' \
  --query 'Vpc.VpcId' --output text --profile brewbase-lab)

aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-hostnames --profile brewbase-lab
aws ec2 modify-vpc-attribute --vpc-id $VPC_ID --enable-dns-support --profile brewbase-lab
echo "VPC: $VPC_ID"

# 1b. Internet Gateway
IGW_ID=$(aws ec2 create-internet-gateway \
  --tag-specifications 'ResourceType=internet-gateway,Tags=[{Key=Name,Value=brewbase-igw}]' \
  --query 'InternetGateway.InternetGatewayId' --output text --profile brewbase-lab)
aws ec2 attach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --profile brewbase-lab

# 1c. Public subnets
PUB_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.1.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PUB_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.2.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-public-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

# 1d. Private subnets
PRIV_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.11.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
PRIV_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.12.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-private-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)

# 1e. Data subnets
DATA_A=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.21.0/24 \
  --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-data-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
DATA_B=$(aws ec2 create-subnet --vpc-id $VPC_ID --cidr-block 10.0.22.0/24 \
  --availability-zone ap-south-1b \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=brewbase-data-1b}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
```

## Step 2: Route tables and NAT Gateway

```bash
# Public route table (routes to IGW)
PUB_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-public-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PUB_RT --destination-cidr-block 0.0.0.0/0 --gateway-id $IGW_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PUB_RT --subnet-id $PUB_B --profile brewbase-lab

# NAT Gateway
EIP_ALLOC=$(aws ec2 allocate-address --domain vpc --query 'AllocationId' --output text --profile brewbase-lab)
NAT_ID=$(aws ec2 create-nat-gateway --subnet-id $PUB_A --allocation-id $EIP_ALLOC \
  --tag-specifications 'ResourceType=natgateway,Tags=[{Key=Name,Value=brewbase-nat-1a}]' \
  --query 'NatGateway.NatGatewayId' --output text --profile brewbase-lab)
# Wait for NAT Gateway to become available
aws ec2 wait nat-gateway-available --nat-gateway-ids $NAT_ID --profile brewbase-lab

# Private route table (routes to NAT Gateway)
PRIV_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-private-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 create-route --route-table-id $PRIV_RT --destination-cidr-block 0.0.0.0/0 --nat-gateway-id $NAT_ID --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $PRIV_RT --subnet-id $PRIV_B --profile brewbase-lab

# Data route table (no internet route)
DATA_RT=$(aws ec2 create-route-table --vpc-id $VPC_ID \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=brewbase-data-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 associate-route-table --route-table-id $DATA_RT --subnet-id $DATA_A --profile brewbase-lab
aws ec2 associate-route-table --route-table-id $DATA_RT --subnet-id $DATA_B --profile brewbase-lab
```

## Step 3: Launch private subnet instance and test via SSM

```bash
# Create a security group allowing only SSM (SSM uses HTTPS outbound, no inbound needed)
SG_SSM=$(aws ec2 create-security-group \
  --group-name brewbase-ssm-sg \
  --description "Allow SSM access" \
  --vpc-id $VPC_ID \
  --query 'GroupId' --output text --profile brewbase-lab)
# SSM needs outbound HTTPS (port 443) — the default all-outbound-allow SG rule covers this

# Launch a t3.micro instance in the private subnet
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $PRIV_A \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_SSM \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab06-test},{Key=Project,Value=brewbase}]' \
  --query 'Instances[0].InstanceId' --output text \
  --profile brewbase-lab)
echo "Instance: $INSTANCE_ID"

# Wait for instance to be running
aws ec2 wait instance-running --instance-ids $INSTANCE_ID --profile brewbase-lab

# Connect via SSM (no SSH key needed)
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

## Step 4: Test outbound internet access via NAT Gateway

Inside the SSM session:
```bash
# Verify outbound internet access via NAT Gateway
curl https://checkip.amazonaws.com
# Should return the NAT Gateway's Elastic IP address

# Verify no public IP on the instance
curl http://169.254.169.254/latest/meta-data/public-ipv4
# Should return a 404 or empty response (no public IP)
```

Expected: `checkip.amazonaws.com` returns the NAT Gateway's Elastic IP (not the instance's private IP or any public IP directly on the instance).

## Cleanup (run after completing the lab)

```bash
# Terminate instance
aws ec2 terminate-instances --instance-ids $INSTANCE_ID --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INSTANCE_ID --profile brewbase-lab

# Delete NAT Gateway (stops billing immediately)
aws ec2 delete-nat-gateway --nat-gateway-id $NAT_ID --profile brewbase-lab

# Release Elastic IP (wait a minute for NAT GW to delete)
aws ec2 release-address --allocation-id $EIP_ALLOC --profile brewbase-lab

# Detach and delete IGW
aws ec2 detach-internet-gateway --internet-gateway-id $IGW_ID --vpc-id $VPC_ID --profile brewbase-lab
aws ec2 delete-internet-gateway --internet-gateway-id $IGW_ID --profile brewbase-lab

# Delete subnets, route tables, security groups, then VPC
aws ec2 delete-subnet --subnet-id $PUB_A --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $PUB_B --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $PRIV_A --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $PRIV_B --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $DATA_A --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $DATA_B --profile brewbase-lab
aws ec2 delete-route-table --route-table-id $PUB_RT --profile brewbase-lab
aws ec2 delete-route-table --route-table-id $PRIV_RT --profile brewbase-lab
aws ec2 delete-route-table --route-table-id $DATA_RT --profile brewbase-lab
aws ec2 delete-security-group --group-id $SG_SSM --profile brewbase-lab
aws ec2 delete-vpc --vpc-id $VPC_ID --profile brewbase-lab
```
