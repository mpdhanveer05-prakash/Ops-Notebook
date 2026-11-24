# C17-L11 — EC2: instance types, launch templates and autoscaling: Practical Assignment Solution

## Step 1: Create the launch template

```bash
# Get the latest AL2023 AMI
AMI_ID=$(aws ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameter.Value' --output text --profile brewbase-lab)

# Create the launch template
LT_ID=$(aws ec2 create-launch-template \
  --launch-template-name brewbase-app-lt \
  --version-description "v1 - AL2023 t3.micro app server" \
  --launch-template-data "{
    \"ImageId\": \"$AMI_ID\",
    \"InstanceType\": \"t3.micro\",
    \"IamInstanceProfile\": {\"Name\": \"brewbase-instance-profile\"},
    \"SecurityGroupIds\": [\"$SG_APP\"],
    \"MetadataOptions\": {
      \"HttpTokens\": \"required\",
      \"HttpPutResponseHopLimit\": 1
    },
    \"TagSpecifications\": [{
      \"ResourceType\": \"instance\",
      \"Tags\": [
        {\"Key\":\"Name\",\"Value\":\"brewbase-app\"},
        {\"Key\":\"Project\",\"Value\":\"brewbase\"},
        {\"Key\":\"Environment\",\"Value\":\"lab\"}
      ]
    }]
  }" \
  --query 'LaunchTemplate.LaunchTemplateId' --output text \
  --profile brewbase-lab)
echo "Launch Template: $LT_ID"
```

> Note: `HttpTokens: required` enforces IMDSv2 (covered in C17-L03) — always set this in production launch templates.

## Step 2: Create the Auto Scaling Group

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
  --tags \
    Key=Project,Value=brewbase,PropagateAtLaunch=true \
    Key=Environment,Value=lab,PropagateAtLaunch=true \
  --profile brewbase-lab
echo "ASG created: brewbase-app-asg"

# Wait for instances to launch
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState,Health:HealthStatus}' \
  --profile brewbase-lab
```

## Step 3: Add target tracking scaling policy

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
echo "Target tracking policy added (CPU 70%)"
```

## Step 4: Terminate one instance and observe self-healing

```bash
# Get one instance ID from the ASG
INSTANCE_TO_TERMINATE=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' \
  --output text --profile brewbase-lab)

# Terminate it
aws ec2 terminate-instances --instance-ids $INSTANCE_TO_TERMINATE --profile brewbase-lab
echo "Terminated $INSTANCE_TO_TERMINATE — ASG should replace it within 2 minutes"

# Watch the ASG detect the unhealthy instance and launch a replacement
watch -n 15 'aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-app-asg \
  --query "AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState}" \
  --output table --profile brewbase-lab'
# Press Ctrl+C when you see 2 InService instances again
```

## Step 5: View the scaling activity history

```bash
aws autoscaling describe-scaling-activities \
  --auto-scaling-group-name brewbase-app-asg \
  --query 'Activities[*].{Status:StatusCode,Cause:Cause,Start:StartTime}' \
  --output table --profile brewbase-lab
# Expected: entries for the initial launch, the termination, and the replacement launch
# Cause: "An instance was taken out of service in response to a EC2 health check indicating it has been terminated or stopped."
```

## Cleanup

```bash
# Delete the ASG (terminates all instances)
aws autoscaling delete-auto-scaling-group \
  --auto-scaling-group-name brewbase-app-asg \
  --force-delete \
  --profile brewbase-lab

# Wait for instances to terminate
aws ec2 wait instance-terminated \
  --instance-ids $(aws ec2 describe-instances \
    --filters Name=tag:Project,Values=brewbase Name=instance-state-name,Values=shutting-down,running \
    --query 'Reservations[*].Instances[*].InstanceId' --output text \
    --profile brewbase-lab) \
  --profile brewbase-lab 2>/dev/null || true

# Delete the launch template
aws ec2 delete-launch-template \
  --launch-template-id $LT_ID \
  --profile brewbase-lab
```
