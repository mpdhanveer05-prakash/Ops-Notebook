# L20 Practical Assignment — Solution

**C17-L20 — Auto Scaling Groups and launch templates**

---

## Task 1: Create a launch template

```bash
# Encode the user-data script
USER_DATA=$(base64 -w0 << 'USERDATA'
#!/bin/bash
set -e
yum install -y nodejs
aws s3 cp s3://brewbase-deploy/orders-api.tar.gz /opt/
tar -xzf /opt/orders-api.tar.gz -C /opt/orders-api/
cat > /etc/systemd/system/orders-api.service << 'SVC'
[Unit]
Description=Brewbase Orders API

[Service]
WorkingDirectory=/opt/orders-api
ExecStart=/usr/bin/node server.js
Restart=always
Environment=NODE_ENV=production
Environment=PORT=3000

[Install]
WantedBy=multi-user.target
SVC
systemctl daemon-reload
systemctl enable --now orders-api
USERDATA
)

aws ec2 create-launch-template \
  --launch-template-name brewbase-app \
  --version-description "v1 initial" \
  --launch-template-data "{
    \"ImageId\": \"$AMI_ID\",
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

---

## Task 2: Create the ASG across two private subnets

```bash
aws autoscaling create-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest" \
  --min-size 2 \
  --desired-capacity 2 \
  --max-size 6 \
  --vpc-zone-identifier "$APP_A,$APP_B" \
  --health-check-grace-period 60 \
  --tags \
    "Key=Name,Value=brewbase-app,PropagateAtLaunch=true" \
    "Key=Environment,Value=production,PropagateAtLaunch=true" \
    "Key=Course,Value=C17,PropagateAtLaunch=true" \
  --profile brewbase-lab
echo "ASG created"
```

---

## Task 3: Attach to ALB target group and set ELB health check

```bash
# Attach the target group
aws autoscaling attach-load-balancer-target-groups \
  --auto-scaling-group-name brewbase-asg \
  --target-group-arns $TG_ARN \
  --profile brewbase-lab

# Update health check type to ELB
aws autoscaling update-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --health-check-type ELB \
  --profile brewbase-lab

echo "Target group attached, health check type set to ELB"

# Verify
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].{HealthCheckType:HealthCheckType,TGs:TargetGroupARNs}' \
  --profile brewbase-lab
# Expected: HealthCheckType: ELB
```

---

## Task 4: Add target-tracking scaling policy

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

echo "Target tracking policy created"

# Verify — the policy creates two CloudWatch alarms automatically
aws cloudwatch describe-alarms \
  --query 'MetricAlarms[?contains(AlarmName, `brewbase-asg`)].{Name:AlarmName,State:StateValue}' \
  --profile brewbase-lab
```

---

## Task 5: Terminate one instance and observe replacement

```bash
# Get one instance ID from the ASG
INSTANCE_TO_TERMINATE=$(aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text \
  --profile brewbase-lab)
echo "Terminating: $INSTANCE_TO_TERMINATE"

# Terminate it
aws autoscaling terminate-instance-in-auto-scaling-group \
  --instance-id $INSTANCE_TO_TERMINATE \
  --no-should-decrement-desired-capacity \
  --profile brewbase-lab

# Watch the ASG replace it (refresh every 15 seconds)
watch -n 15 "aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].Instances[*].{Id:InstanceId,State:LifecycleState,Health:HealthStatus}' \
  --profile brewbase-lab"
# Expected: within 3-5 minutes, a new instance appears in Pending, then InService
```

---

## Cleanup

```bash
aws autoscaling update-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --min-size 0 --desired-capacity 0 \
  --profile brewbase-lab

sleep 30

aws autoscaling delete-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --force-delete \
  --profile brewbase-lab

aws ec2 delete-launch-template \
  --launch-template-name brewbase-app \
  --profile brewbase-lab

echo "Cleanup complete"
```
