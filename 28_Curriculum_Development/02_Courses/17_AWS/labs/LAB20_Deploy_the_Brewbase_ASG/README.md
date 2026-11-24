# LAB20 — Deploy the Brewbase ASG with target-tracking scaling

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** 2× `t3.small` On-Demand (~$0.023/hr × 2 × 2 hours = ~$0.09). No RDS in this lab.  
**Estimated time:** ~90 minutes  

## Objective

Create a launch template with IMDSv2 required, deploy an ASG across two private subnets with ELB health checks, attach it to the ALB target group from LAB16, add a target-tracking CPU scaling policy, and verify automatic instance replacement.

## Prerequisites

- VPC from LAB06 (`$APP_A`, `$APP_B`, `$SG_APP`)
- ALB and target group ARN from LAB16 (`$TG_ARN`)
- An IAM instance profile named `BrewbaseAppInstanceProfile` with S3 read access and SSM access
- Broken start: the security group `$SG_APP` is missing an outbound rule to allow HTTPS (443) to the VPC endpoint for SSM — a student must diagnose and fix this before the lab works

## Steps

### Part A: Create the launch template

1. Encode the user-data script:
```bash
USER_DATA=$(base64 -w0 << 'USERDATA'
#!/bin/bash
yum install -y amazon-ssm-agent
systemctl enable --now amazon-ssm-agent
# Placeholder: install and start orders-api
echo "orders-api would start here" > /var/log/app-startup.log
USERDATA
)
echo "User data encoded"
```

2. Create the launch template:
```bash
aws ec2 create-launch-template \
  --launch-template-name brewbase-app \
  --version-description "v1 initial" \
  --launch-template-data "{
    \"ImageId\": \"$(aws ec2 describe-images \
      --owners amazon \
      --filters 'Name=name,Values=al2023-ami-*-x86_64' 'Name=state,Values=available' \
      --query 'sort_by(Images,&CreationDate)[-1].ImageId' \
      --output text --profile brewbase-lab)\",
    \"InstanceType\": \"t3.small\",
    \"IamInstanceProfile\": {\"Name\": \"BrewbaseAppInstanceProfile\"},
    \"SecurityGroupIds\": [\"$SG_APP\"],
    \"MetadataOptions\": {
      \"HttpTokens\": \"required\",
      \"HttpPutResponseHopLimit\": 1
    },
    \"UserData\": \"$USER_DATA\"
  }" \
  --profile brewbase-lab

LT_ID=$(aws ec2 describe-launch-templates \
  --launch-template-names brewbase-app \
  --query 'LaunchTemplates[0].LaunchTemplateId' --output text \
  --profile brewbase-lab)
echo "Launch template: $LT_ID"
```

### Part B: Create the ASG

3. Create the ASG:
```bash
aws autoscaling create-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest" \
  --min-size 2 --desired-capacity 2 --max-size 6 \
  --vpc-zone-identifier "$APP_A,$APP_B" \
  --target-group-arns $TG_ARN \
  --health-check-type ELB \
  --health-check-grace-period 90 \
  --tags "Key=Name,Value=brewbase-app,PropagateAtLaunch=true" \
  --profile brewbase-lab
echo "ASG created"
```

4. Wait for instances to reach InService:
```bash
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState,Health:HealthStatus}' \
  --profile brewbase-lab
# Wait until both instances show LifecycleState: InService, HealthStatus: Healthy
```

### Part C: Add target-tracking scaling

5. Create the scaling policy:
```bash
aws autoscaling put-scaling-policy \
  --auto-scaling-group-name brewbase-asg \
  --policy-name cpu-target-tracking \
  --policy-type TargetTrackingScaling \
  --target-tracking-configuration '{
    "PredefinedMetricSpecification": {
      "PredefinedMetricType": "ASGAverageCPUUtilization"
    },
    "TargetValue": 60.0,
    "ScaleInCooldown": 300,
    "ScaleOutCooldown": 60
  }' \
  --profile brewbase-lab
```

6. Verify the two CloudWatch alarms that target tracking created:
```bash
aws cloudwatch describe-alarms \
  --query 'MetricAlarms[?contains(AlarmName, `brewbase-asg`)].{Name:AlarmName,State:StateValue}' \
  --profile brewbase-lab
# Expected: two alarms (scale-out and scale-in)
```

### Part D: Test automatic instance replacement

7. Terminate one instance without decrementing the desired count:
```bash
INSTANCE_ID=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text \
  --profile brewbase-lab)

aws autoscaling terminate-instance-in-auto-scaling-group \
  --instance-id $INSTANCE_ID \
  --no-should-decrement-desired-capacity \
  --profile brewbase-lab
echo "Terminated $INSTANCE_ID"
```

8. Observe the replacement (check every 30 seconds for 5 minutes):
```bash
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState,Health:HealthStatus,AZ:AvailabilityZone}' \
  --profile brewbase-lab
# Expected: a new instance appears (Pending → InService) within 3–5 minutes
```

## Validation

Success criteria:
- ASG shows 2 instances, both `LifecycleState: InService`, `HealthStatus: Healthy`
- `HealthCheckType: ELB` on the ASG
- Two CloudWatch alarms created by target tracking (one for scale-out, one for scale-in)
- After terminating one instance, the ASG replaces it within 5 minutes

## Cleanup

```bash
aws autoscaling update-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --min-size 0 --desired-capacity 0 \
  --profile brewbase-lab

sleep 60

aws autoscaling delete-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --force-delete \
  --profile brewbase-lab

aws ec2 delete-launch-template \
  --launch-template-name brewbase-app \
  --profile brewbase-lab

echo "Cleanup complete"
```

## Stretch goals (optional)

1. **Instance refresh**: create a new launch template version (change the instance type from `t3.small` to `t3.medium`) and start an instance refresh. Watch the rolling replacement via `aws autoscaling describe-instance-refreshes --auto-scaling-group-name brewbase-asg`.
2. **Scheduled scaling**: add a scheduled action that sets desired capacity to 4 every day at 08:00 UTC and back to 2 at 18:00 UTC.
3. **Mixed instances policy**: modify the ASG to use a mixed instances policy with 50% On-Demand and 50% Spot instances.
