# LAB11 — Deploy a self-healing Brewbase app tier with an ASG

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** 2 × t3.micro at $0.0104/hr (free under Free Tier) for ~1 hour. No other charges.  
**Estimated time:** ~70 minutes  

## Objective

Create a launch template for the Brewbase app tier, deploy an Auto Scaling Group with desired=2 across two private subnets, add a target tracking scaling policy at 70% CPU, manually terminate one instance and observe the ASG self-heal by replacing it, then clean up.

## Prerequisites

- Brewbase VPC from LAB06 (`$VPC_ID`, `$PRIV_A`, `$PRIV_B`, `$SG_APP`)
- `brewbase-instance-profile` from LAB03
- `brewbase-lab` CLI profile

## Steps

### Part A: Create the launch template

1. Get the latest Amazon Linux 2023 AMI:
```bash
AMI_ID=$(aws ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameter.Value' --output text --profile brewbase-lab)
echo "AMI: $AMI_ID"
```

2. Create the launch template for the app server:
```bash
LT_ID=$(aws ec2 create-launch-template \
  --launch-template-name brewbase-app-lt \
  --version-description "v1 - AL2023 t3.micro app server" \
  --launch-template-data "{
    \"ImageId\": \"$AMI_ID\",
    \"InstanceType\": \"t3.micro\",
    \"IamInstanceProfile\": {\"Name\": \"brewbase-instance-profile\"},
    \"SecurityGroupIds\": [\"$SG_APP\"],
    \"MetadataOptions\": {\"HttpTokens\": \"required\", \"HttpPutResponseHopLimit\": 1},
    \"TagSpecifications\": [{
      \"ResourceType\": \"instance\",
      \"Tags\": [{\"Key\":\"Name\",\"Value\":\"brewbase-app\"},{\"Key\":\"Project\",\"Value\":\"brewbase\"}]
    }]
  }" \
  --query 'LaunchTemplate.LaunchTemplateId' --output text \
  --profile brewbase-lab)
echo "Launch Template: $LT_ID"
```

### Part B: Create the Auto Scaling Group

3. Create the ASG with desired=2, min=1, max=4 across two AZs:
```bash
aws autoscaling create-auto-scaling-group \
  --auto-scaling-group-name brewbase-app-asg \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest" \
  --min-size 1 \
  --max-size 4 \
  --desired-capacity 2 \
  --vpc-zone-identifier "$PRIV_A,$PRIV_B" \
  --health-check-type EC2 \
  --health-check-grace-period 120 \
  --tags Key=Project,Value=brewbase,PropagateAtLaunch=true \
  --profile brewbase-lab
echo "ASG created"
```

4. Wait for instances to be InService:
```bash
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState}' \
  --profile brewbase-lab
# Wait until both show LifecycleState: InService
```

### Part C: Add target tracking scaling policy

5. Add a CPU target tracking policy at 70%:
```bash
aws autoscaling put-scaling-policy \
  --auto-scaling-group-name brewbase-app-asg \
  --policy-name cpu-target-70 \
  --policy-type TargetTrackingScaling \
  --target-tracking-configuration '{
    "PredefinedMetricSpecification": {
      "PredefinedMetricType": "ASGAverageCPUUtilization"
    },
    "TargetValue": 70.0,
    "ScaleInCooldown": 300,
    "ScaleOutCooldown": 60
  }' \
  --profile brewbase-lab
echo "Scaling policy added"
```

### Part D: Observe self-healing

6. Get the instance ID of one ASG member:
```bash
INSTANCE_TO_KILL=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' \
  --output text --profile brewbase-lab)
echo "Will terminate: $INSTANCE_TO_KILL"
```

7. Terminate the instance:
```bash
aws ec2 terminate-instances --instance-ids $INSTANCE_TO_KILL --profile brewbase-lab
echo "Terminated. Watch the ASG replace it..."
```

8. Monitor ASG activity (check every 30 seconds):
```bash
aws autoscaling describe-scaling-activities \
  --auto-scaling-group-name brewbase-app-asg \
  --max-items 5 \
  --query 'Activities[*].{Status:StatusCode,Cause:Cause}' \
  --output table --profile brewbase-lab
```

9. Wait until the ASG has 2 InService instances again (usually 1–3 minutes):
```bash
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState,AZ:AvailabilityZone}' \
  --output table --profile brewbase-lab
```

10. Record the self-healing:
    - What was the cause in the activity history?
    - How long did it take for the replacement instance to reach InService?
    - Which AZ did the new instance launch in?

## Validation

Success criteria:
- Launch template exists and references the correct AMI and instance profile
- ASG shows desired=2, min=1, max=4 with two InService instances across two AZs
- Scaling policy shows CPU target=70%, scale-in=300s, scale-out=60s
- After terminating one instance, the ASG launches a replacement and reaches 2 InService within 3 minutes
- Scaling activity shows the termination and launch events with cause

## Cleanup

```bash
# Delete the ASG (terminates all instances)
aws autoscaling delete-auto-scaling-group \
  --auto-scaling-group-name brewbase-app-asg \
  --force-delete \
  --profile brewbase-lab
echo "ASG deletion initiated (instances terminating...)"

# Wait ~2 minutes then delete the launch template
sleep 90
aws ec2 delete-launch-template \
  --launch-template-id $LT_ID \
  --profile brewbase-lab
```

## Stretch goals (optional)

1. Update the launch template to version 2 by changing the user data to write a startup message. Start an instance refresh on the ASG and observe it replacing instances one at a time without downtime.
2. Configure a Mixed Instances Policy: add `t3a.micro` as a second instance type. Set the on-demand base capacity to 1 and 50% on-demand above the base (the remaining 50% would be Spot in a real scenario). Observe that the ASG uses different instance types across launches.
3. Enable EC2 Instance Connect for one instance in the public subnet and connect via the EC2 console (no SSH key needed). Note how Instance Connect differs from SSM Session Manager.
