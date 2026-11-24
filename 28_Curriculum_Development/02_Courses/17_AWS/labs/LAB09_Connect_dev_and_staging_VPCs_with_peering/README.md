# LAB09 — Connect dev and staging VPCs with peering

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: VPC peering, routes, and t3.micro instances (Free Tier) are all free for same-region, same-AZ connectivity.  
**Estimated time:** ~50 minutes  

## Objective

Create a staging VPC with CIDR `10.1.0.0/16`, establish VPC peering with the prod Brewbase VPC, add routes in both VPCs, and verify that an instance in one VPC can ping an instance in the other. Demonstrate that peering is non-transitive by explaining (not testing) why traffic from a hypothetical third VPC would not flow through the staging VPC.

## Prerequisites

- Brewbase VPC from LAB06 (`$VPC_ID`, `$PRIV_A`, `$PRIV_RT` variables)
- `brewbase-instance-profile` from LAB03
- `brewbase-lab` CLI profile

## Steps

### Part A: Create the staging VPC

1. Create a staging VPC with CIDR `10.1.0.0/16`:
```bash
VPC_B=$(aws ec2 create-vpc --cidr-block 10.1.0.0/16 \
  --tag-specifications 'ResourceType=vpc,Tags=[{Key=Name,Value=brewbase-staging-vpc}]' \
  --query 'Vpc.VpcId' --output text --profile brewbase-lab)
aws ec2 modify-vpc-attribute --vpc-id $VPC_B --enable-dns-hostnames --profile brewbase-lab
aws ec2 modify-vpc-attribute --vpc-id $VPC_B --enable-dns-support --profile brewbase-lab
echo "Staging VPC: $VPC_B"
```

2. Create a private subnet in the staging VPC:
```bash
PRIV_STAGING=$(aws ec2 create-subnet \
  --vpc-id $VPC_B --cidr-block 10.1.11.0/24 --availability-zone ap-south-1a \
  --tag-specifications 'ResourceType=subnet,Tags=[{Key=Name,Value=staging-private-1a}]' \
  --query 'Subnet.SubnetId' --output text --profile brewbase-lab)
RT_STAGING=$(aws ec2 create-route-table --vpc-id $VPC_B \
  --tag-specifications 'ResourceType=route-table,Tags=[{Key=Name,Value=staging-rt}]' \
  --query 'RouteTable.RouteTableId' --output text --profile brewbase-lab)
aws ec2 associate-route-table --route-table-id $RT_STAGING --subnet-id $PRIV_STAGING --profile brewbase-lab
```

### Part B: Create and accept the VPC Peering connection

3. Request the peering connection from prod VPC to staging VPC:
```bash
PEERING_ID=$(aws ec2 create-vpc-peering-connection \
  --vpc-id $VPC_ID \
  --peer-vpc-id $VPC_B \
  --tag-specifications 'ResourceType=vpc-peering-connection,Tags=[{Key=Name,Value=prod-to-staging}]' \
  --query 'VpcPeeringConnection.VpcPeeringConnectionId' --output text \
  --profile brewbase-lab)
echo "Peering: $PEERING_ID"
```

4. Accept the peering connection:
```bash
aws ec2 accept-vpc-peering-connection \
  --vpc-peering-connection-id $PEERING_ID --profile brewbase-lab
# Verify status
aws ec2 describe-vpc-peering-connections \
  --vpc-peering-connection-ids $PEERING_ID \
  --query 'VpcPeeringConnections[0].Status.Code' --output text --profile brewbase-lab
# Expected: active
```

### Part C: Add routes in both VPCs

5. Add a route in the prod VPC's private route table pointing to the staging VPC CIDR:
```bash
aws ec2 create-route \
  --route-table-id $PRIV_RT \
  --destination-cidr-block 10.1.0.0/16 \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab
```

6. Add a route in the staging VPC's route table pointing to the prod VPC CIDR:
```bash
aws ec2 create-route \
  --route-table-id $RT_STAGING \
  --destination-cidr-block 10.0.0.0/16 \
  --vpc-peering-connection-id $PEERING_ID \
  --profile brewbase-lab
```

### Part D: Launch a staging instance and test connectivity

7. Create a security group in the staging VPC that allows ICMP and SSH from the prod VPC:
```bash
SG_STAGING=$(aws ec2 create-security-group \
  --group-name brewbase-staging-test-sg \
  --description "Allow ping from prod VPC 10.0.0.0/16" \
  --vpc-id $VPC_B \
  --query 'GroupId' --output text --profile brewbase-lab)
aws ec2 authorize-security-group-ingress --group-id $SG_STAGING \
  --protocol icmp --port -1 --cidr 10.0.0.0/16 --profile brewbase-lab
```

8. Launch a t3.micro instance in the staging subnet:
```bash
INST_STAGING=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t3.micro \
  --subnet-id $PRIV_STAGING \
  --no-associate-public-ip-address \
  --iam-instance-profile Name=brewbase-instance-profile \
  --security-group-ids $SG_STAGING \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=brewbase-lab09-staging}]' \
  --query 'Instances[0].InstanceId' --output text --profile brewbase-lab)
aws ec2 wait instance-running --instance-ids $INST_STAGING --profile brewbase-lab
STAGING_PRIVATE_IP=$(aws ec2 describe-instances --instance-ids $INST_STAGING \
  --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text --profile brewbase-lab)
echo "Staging instance IP: $STAGING_PRIVATE_IP"
```

9. Connect to the prod VPC instance and ping the staging instance:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Ping the staging instance across the VPC peering connection
ping -c 3 <STAGING_PRIVATE_IP>
# Expected: 3 packets transmitted, 3 received — 0% packet loss
exit
```

10. Document the non-transitive behavior: explain in one paragraph why a third VPC (10.2.0.0/16) peered only with staging would NOT be able to reach the prod VPC through staging, even with both peering connections active.

## Validation

Success criteria:
- VPC peering shows status `active`
- Prod VPC private route table has a route to `10.1.0.0/16` via `pcx-xxx`
- Staging VPC route table has a route to `10.0.0.0/16` via `pcx-xxx`
- Ping from prod instance to staging instance succeeds (0% packet loss)
- Written explanation of non-transitive routing is correct

## Cleanup

```bash
aws ec2 terminate-instances --instance-ids $INST_STAGING --profile brewbase-lab
aws ec2 wait instance-terminated --instance-ids $INST_STAGING --profile brewbase-lab
# Remove peering route from prod route table
aws ec2 delete-route --route-table-id $PRIV_RT \
  --destination-cidr-block 10.1.0.0/16 --profile brewbase-lab
# Delete peering connection
aws ec2 delete-vpc-peering-connection \
  --vpc-peering-connection-id $PEERING_ID --profile brewbase-lab
# Delete staging resources
aws ec2 delete-security-group --group-id $SG_STAGING --profile brewbase-lab
aws ec2 delete-route-table --route-table-id $RT_STAGING --profile brewbase-lab
aws ec2 delete-subnet --subnet-id $PRIV_STAGING --profile brewbase-lab
aws ec2 delete-vpc --vpc-id $VPC_B --profile brewbase-lab
```

## Stretch goals (optional)

1. Create a third VPC (`10.2.0.0/16`), peer it with the staging VPC only, and confirm that the third VPC cannot reach the prod VPC — demonstrating non-transitive routing in practice.
2. Modify the staging security group to allow TCP port 5432 from the prod VPC (`10.0.0.0/16`). Connect from a prod instance to the staging instance's private IP on port 5432 and confirm the connection is accepted (or refused at the application level, not the network level).
3. Research Transit Gateway pricing for the Brewbase scenario (3 VPCs: prod, staging, shared services + 1 on-premises VPN). Calculate the monthly cost and compare it to the VPC peering approach.
