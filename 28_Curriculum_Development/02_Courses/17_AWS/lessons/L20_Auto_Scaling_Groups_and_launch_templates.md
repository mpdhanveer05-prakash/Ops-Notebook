---
id: C17-L20
title: "Troubleshooting: 502s and unhealthy targets"
course: C17
module: C17-M4
lesson_number: 20
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Auto Scaling Groups (ASGs) automatically adjust the number of EC2 instances in response to load, replacing unhealthy instances and ensuring a minimum number of instances is always available. Launch templates define the instance configuration (AMI, instance type, IAM role, user data) that the ASG uses to launch new instances.

For Brewbase, the application tier (Node.js orders-api, .NET inventory-api, Python worker) runs in an ASG across two AZs. When CPU exceeds 70% for 5 minutes, the ASG scales out; when CPU drops below 30% for 15 minutes, it scales in.

## 2. Prerequisites

- Completed C17-L06 (VPC with private subnets)
- Completed C17-L07 (EC2 and security groups)
- Completed C17-L16 (ALB with target groups — the ASG will register with this target group)

## 3. Learning objectives

- Create a launch template with AMI, instance type, IAM instance profile, user data, and security group
- Create an ASG across multiple AZs with minimum, desired, and maximum capacity
- Configure target-tracking scaling to maintain CPU at a target percentage
- Attach an ASG to an ALB target group for automatic registration

## 4. Conceptual explanation

### Launch templates vs. launch configurations

Launch templates are the modern replacement for launch configurations. They support versioning (create a new version when updating the AMI, then update the ASG to use the new version), mixed instance types (combine On-Demand and Spot instances), and all current EC2 features (Nitro instances, IMDSv2 enforcement).

Launch configurations are immutable and deprecated; prefer launch templates for all new ASGs.

### ASG capacity settings

- **Minimum capacity**: the ASG never scales below this number; instances are always replaced if they terminate
- **Desired capacity**: the number of instances the ASG tries to maintain at all times when no scaling action is active
- **Maximum capacity**: the ASG never scales above this number, regardless of how high the load is

**Brewbase ASG**: minimum=2, desired=2, maximum=6. At minimum capacity, one instance is in each AZ for HA.

### Scaling policies

**Target tracking** (recommended): specify a target metric value (e.g., `ASGAverageCPUUtilization=60%`) and the ASG automatically adds or removes instances to maintain the target. It manages both scale-out and scale-in alarms automatically.

**Step scaling**: define thresholds and the number of instances to add or remove at each threshold. More flexible but more complex to configure.

**Scheduled scaling**: increase or decrease capacity at a specific time (e.g., scale to 4 instances every Monday morning before business hours).

**Predictive scaling**: uses ML to forecast load based on 14 days of history and proactively provisions instances before the load arrives.

### Instance refresh

When you update the launch template (new AMI, new user data), you need to roll out the change to all existing instances. Instance refresh replaces instances one at a time (or in batches), respecting the minimum healthy percentage (default 90%). It waits for new instances to pass ALB health checks before replacing the next batch.

```bash
aws autoscaling start-instance-refresh \
  --auto-scaling-group-name brewbase-asg \
  --preferences '{"MinHealthyPercentage": 90, "InstanceWarmup": 60}'
```

### Health checks

By default, the ASG uses EC2 health checks (the instance must be in `running` state). When the ASG is attached to an ALB target group, enable **ELB health checks** so the ASG uses the ALB's health check result — if the application is unhealthy (the ALB health check fails), the ASG replaces the instance even if it is still running.

### Key terms

| Term | Definition |
|---|---|
| Launch template | A versioned definition of EC2 instance configuration used by an ASG |
| Desired capacity | The number of instances the ASG targets when no scaling action is active |
| Target tracking | A scaling policy that adjusts capacity to maintain a target metric value |
| Instance refresh | A rolling update that replaces existing instances with the latest launch template version |
| ELB health check | Using the ALB's health check result to determine if an ASG instance is healthy |
| Warm-up period | Time (seconds) the ASG waits after launching an instance before including it in scaling metrics |

## 5. Architecture and working principles

```mermaid
%% C17-D10 — reference: Brewbase HA architecture showing ASG instances in both AZs
flowchart TD
    ALB["ALB (internet-facing)"]
    TG["Target Group\nbewbase-orders-api"]
    ASG["Auto Scaling Group\nmin=2 desired=2 max=6"]
    LT["Launch Template v2\nAMI + instance type\n+ IAM role + user data"]
    CW["CloudWatch Alarm\nCPU > 70% → scale out\nCPU < 30% → scale in"]
    I1["Instance 1\nap-south-1a"]
    I2["Instance 2\nap-south-1b"]
    I3["Instance 3..6\n(on scale-out)"]

    ALB --> TG
    TG --> I1
    TG --> I2
    TG --> I3
    ASG --> I1
    ASG --> I2
    ASG --> I3
    LT --> ASG
    CW --> ASG
```

## 6. Real-world engineering examples

**Scale-out triggered by a promotion**: Brewbase's marketing team runs a flash sale at 20:00. CPU on both instances jumps from 20% to 85%. The CloudWatch alarm fires after the CPU exceeds 70% for 5 minutes (5 × 1-minute evaluation periods). The target-tracking policy adds 2 instances. The new instances boot, run user data (install and start the application), and are registered to the ALB target group. After the warm-up period (60 seconds), the ALB distributes traffic across all 4 instances and CPU drops to ~45%.

**Unhealthy instance replacement**: an instance's application process crashes (e.g., the orders-api process exits due to an unhandled exception). The ALB health check (`GET /health`) starts failing. After 2 consecutive failures (threshold=2, interval=30s = 60 seconds), the ALB marks the target as `unhealthy`. Because the ASG uses ELB health checks, it terminates the unhealthy instance and launches a replacement, which is registered with the ALB once it passes health checks.

## 7. Technical demonstration

```bash
# 1. Create a launch template
aws ec2 create-launch-template \
  --launch-template-name brewbase-app \
  --version-description "v1 initial" \
  --launch-template-data '{
    "ImageId": "ami-0abcdef1234567890",
    "InstanceType": "t3.small",
    "IamInstanceProfile": {"Name": "BrewbaseAppInstanceProfile"},
    "SecurityGroupIds": ["sg-0abc123"],
    "MetadataOptions": {"HttpTokens": "required", "HttpPutResponseHopLimit": 1},
    "UserData": "'"$(base64 -w0 <<'EOF'
#!/bin/bash
yum install -y nodejs
aws s3 cp s3://brewbase-deploy/orders-api.tar.gz /opt/
tar -xzf /opt/orders-api.tar.gz -C /opt/
systemctl enable --now orders-api
EOF
)"'"
  }' \
  --profile brewbase-lab

# Get the launch template ID
LT_ID=$(aws ec2 describe-launch-templates \
  --launch-template-names brewbase-app \
  --query 'LaunchTemplates[0].LaunchTemplateId' --output text \
  --profile brewbase-lab)

# 2. Create the ASG
aws autoscaling create-auto-scaling-group \
  --auto-scaling-group-name brewbase-asg \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest" \
  --min-size 2 --desired-capacity 2 --max-size 6 \
  --vpc-zone-identifier "$APP_A,$APP_B" \
  --target-group-arns $TG_ARN \
  --health-check-type ELB \
  --health-check-grace-period 60 \
  --profile brewbase-lab

# 3. Add target-tracking scaling policy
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

# 4. Verify ASG status
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names brewbase-asg \
  --query 'AutoScalingGroups[0].{Min:MinSize,Desired:DesiredCapacity,Max:MaxSize,HealthCheck:HealthCheckType,Instances:Instances[*].{Id:InstanceId,State:LifecycleState,Health:HealthStatus}}' \
  --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB20 — Deploy the Brewbase ASG with target-tracking scaling](../labs/LAB20_Deploy_the_Brewbase_ASG/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Using EC2 health checks when attached to an ALB**: if the instance's application crashes but the EC2 instance itself is still running, the EC2 health check passes and the ASG does not replace the instance. Always set `--health-check-type ELB` when the ASG is behind a load balancer.
- **Setting maximum capacity too low**: if the maximum capacity is too close to the desired capacity, the ASG cannot scale out when there is a traffic spike. Leave enough headroom: if the desired is 2, the maximum should be at least 4–6.
- **Not using `$Latest` for the launch template version**: if you pin the ASG to a specific launch template version (e.g., `Version=1`), updating the launch template does not change the instances the ASG launches. Use `$Latest` or `$Default` so the ASG always uses the most recent version.
- **Forgetting the warm-up period**: a new instance needs time to start the application, connect to the database, and warm up its cache before it can handle full load. If the warm-up period is too short, the ALB routes traffic to the new instance before it is ready, causing errors.

## 10. Best practices

- **Enforce IMDSv2 in the launch template**: set `MetadataOptions.HttpTokens=required` to prevent SSRF attacks that steal EC2 instance credentials via IMDSv2 token-less requests.
- **Use lifecycle hooks for graceful shutdown**: configure a termination lifecycle hook that sends a notification to a queue before the instance is terminated. The application can drain in-flight requests (e.g., finish processing the current order) before the instance is shut down.
- **Separate scaling cooldowns for scale-out and scale-in**: scale out aggressively (short cooldown, e.g., 60 seconds) to handle traffic spikes, but scale in conservatively (long cooldown, e.g., 300 seconds) to avoid oscillation where you are constantly adding and removing instances.
- **Tag instances launched by the ASG**: use the `--tags` option on the ASG to propagate tags to instances. Tags on instances allow cost allocation, targeting with SSM, and filtering in the console.

## 11. Knowledge check

1. **What is the difference between minimum capacity and desired capacity in an ASG?**

<details><summary>Answer</summary>
Minimum capacity is the floor — the ASG will never have fewer instances than this, and if an instance terminates, the ASG replaces it to maintain the minimum. Desired capacity is the target the ASG tries to maintain when no scaling action is active. If the desired capacity is 3 and an instance terminates, the ASG launches a replacement to return to 3. If a scaling policy fires and reduces desired capacity to 2, the ASG terminates one instance and settles at 2 (never below the minimum). The desired capacity must always be between minimum and maximum (inclusive).
</details>

2. **When should you use ELB health checks vs. EC2 health checks for an ASG?**

<details><summary>Answer</summary>
Use ELB health checks whenever the ASG is attached to a load balancer. EC2 health checks only detect instance failures at the hypervisor level (the instance must be in `running` state). If the application process crashes or the application returns HTTP 500 errors, the EC2 health check still passes. ELB health checks use the load balancer's own health check result, so the ASG replaces the instance when the application is unhealthy (not just the instance). The only case where EC2 health checks are appropriate is when the ASG is not behind a load balancer (a worker pool, for example).
</details>

3. **What is an instance refresh, and when would you use it?**

<details><summary>Answer</summary>
An instance refresh is a rolling update of ASG instances to the latest launch template version. The ASG replaces instances one at a time (or in batches), waiting for new instances to pass health checks before replacing the next batch. Use it when you update the AMI (new OS patches), change user data (new application version), or modify instance type. Without an instance refresh, existing instances continue using the old launch template version until they are terminated and replaced naturally.
</details>

4. **What is the warm-up period, and what happens if it is set too short?**

<details><summary>Answer</summary>
The warm-up period is the time (in seconds) the ASG waits after launching a new instance before including that instance's metrics in the scaling decisions. If the warm-up period is too short, the ASG sees the new instance's metrics (high CPU as the application starts) and may trigger another scale-out before the first new instance is even ready to serve traffic. This causes runaway scaling where the ASG keeps adding instances. Set the warm-up period to cover the full startup time: OS boot + application start + initial cache warm.
</details>

5. **What does target-tracking scaling do differently from step scaling?**

<details><summary>Answer</summary>
Target-tracking scaling manages both scale-out and scale-in alarms automatically. You specify a target metric value (e.g., 60% CPU), and the ASG calculates how many instances to add or remove to reach and maintain that target. It is simpler to configure (one policy, one target value) and self-adjusting. Step scaling requires you to define the thresholds and step sizes manually: "if CPU > 70%, add 2; if CPU > 85%, add 4; if CPU < 30%, remove 1." Step scaling gives more control but requires more maintenance and tuning. For most use cases, target tracking is the right choice.
</details>

6. **What is a scale-in cooldown, and why should it be longer than the scale-out cooldown?**

<details><summary>Answer</summary>
A cooldown period is the time the ASG waits after a scaling action before allowing another scaling action. The scale-out cooldown (default 300s, often reduced to 60s) limits how fast you add instances. The scale-in cooldown (default 300s, usually left at 300s or higher) limits how fast you remove instances. Scale in should be more conservative because: (1) you want the new instances to stabilise and absorb load before you decide to remove one; (2) if CPU drops briefly (a 1-minute lull during a sustained load period) and you scale in, then the load returns, you trigger another scale-out cycle (thrashing). A longer scale-in cooldown prevents premature removal.
</details>

7. **How does an ASG distribute instances across AZs?**

<details><summary>Answer</summary>
The ASG distributes instances evenly across all configured AZs by default (the `--vpc-zone-identifier` option lists the subnets, one per AZ). If the ASG has 2 instances and 2 AZs, it places 1 in each AZ. When the desired capacity is increased by 2, it adds 1 to each AZ. If an AZ is unavailable and cannot launch instances, the ASG launches all instances in the available AZ (AZ rebalancing) until the unavailable AZ recovers. When the AZ recovers, the ASG rebalances by adding an instance to the recovered AZ and terminating one from the over-subscribed AZ.
</details>

8. **Why should you enforce IMDSv2 (require session tokens) in the launch template?**

<details><summary>Answer</summary>
IMDSv2 requires a PUT request to get a session token before making metadata requests. This two-step process prevents SSRF (Server-Side Request Forgery) attacks: if an attacker tricks the application into making an HTTP request to `http://169.254.169.254/latest/meta-data/iam/security-credentials/`, the first GET request fails without the session token, so the IAM credentials cannot be exfiltrated. With IMDSv1 (default if not set), a single GET request to the metadata endpoint from anywhere the application can reach is enough to steal the IAM role credentials. Set `MetadataOptions.HttpTokens=required` in every launch template.
</details>

## 12. Practical assignment

1. Create a launch template for Brewbase with IMDSv2 required, a user-data script that installs and starts the orders-api, and the correct instance profile
2. Create an ASG in two private subnets with minimum=2, desired=2, maximum=6
3. Attach the ASG to the ALB target group from LAB16 and set health check type to ELB
4. Add a target-tracking policy targeting 60% CPU utilisation
5. Terminate one instance manually and observe the ASG replace it

## 13. Lesson summary

- Launch templates version instance configurations; always use `$Latest` in the ASG to pick up updates automatically
- ASG minimum capacity guarantees availability; desired capacity is the steady-state target; maximum capacity caps costs
- Target-tracking scaling is the simplest and most effective scaling policy for CPU-based workloads
- ELB health checks (not just EC2 health checks) are required for the ASG to replace unhealthy application processes
- Instance refresh provides rolling updates without downtime when launch template changes are needed

## 14. Further learning

- [Auto Scaling Groups](https://docs.aws.amazon.com/autoscaling/ec2/userguide/auto-scaling-groups.html)
- [Launch templates for EC2 Auto Scaling](https://docs.aws.amazon.com/autoscaling/ec2/userguide/launch-templates.html)
- [Target tracking scaling policies](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-target-tracking.html)
- [Instance refresh](https://docs.aws.amazon.com/autoscaling/ec2/userguide/asg-instance-refresh.html)
- [Lifecycle hooks](https://docs.aws.amazon.com/autoscaling/ec2/userguide/lifecycle-hooks.html)
