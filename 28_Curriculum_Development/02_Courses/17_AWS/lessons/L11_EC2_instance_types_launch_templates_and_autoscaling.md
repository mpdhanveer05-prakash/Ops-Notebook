---
id: C17-L11
title: "EC2 instances done properly"
course: C17
module: C17-M3
lesson_number: 11
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

EC2 is AWS's virtual machine service and the foundation of most AWS compute architectures. Even if Brewbase runs primarily on containers (ECS Fargate), EC2 is used for the ECS control plane nodes, the bastion-less access via SSM, and any workload that requires persistent local storage or specific hardware. Understanding instance types, launch templates, and autoscaling groups lets you deploy, right-size, and automatically scale compute capacity.

This lesson covers EC2 instance families, instance type nomenclature, launch templates, and Auto Scaling Groups (ASGs) with target tracking policies.

## 2. Prerequisites

- Completed C17-L06 (VPC with private subnets) and C17-L03 (instance profiles)
- Basic understanding of CPU, memory, and disk concepts

## 3. Learning objectives

- Read an EC2 instance type name and identify its family, generation, and size
- Create a launch template with the minimum required configuration
- Create an Auto Scaling Group with a target tracking scaling policy
- Explain the difference between on-demand, reserved, spot, and savings-plan pricing

## 4. Conceptual explanation

### Instance type nomenclature

EC2 instance type names follow the pattern: `family` + `generation` + `attributes` + `.size`

Examples:
- `t3.micro`: Burstable (t), 3rd generation, micro size (2 vCPU, 1 GB RAM)
- `m6i.large`: General purpose (m), 6th generation, Intel (i), large (2 vCPU, 8 GB RAM)
- `c7g.2xlarge`: Compute optimized (c), 7th generation, Graviton (g), 2×large (8 vCPU, 16 GB RAM)
- `r6a.xlarge`: Memory optimized (r), 6th generation, AMD (a), xlarge (4 vCPU, 32 GB RAM)

**Key families:**
| Family | Optimized for | Brewbase use case |
|---|---|---|
| t (burstable) | Dev/test, variable load | Bastion hosts, dev instances |
| m (general purpose) | Balanced CPU/memory | App servers, workers |
| c (compute) | High CPU | Build servers, batch processing |
| r (memory) | High RAM | In-memory caches, databases |
| g/p (GPU) | ML, graphics | Not in Brewbase scope |

### Launch Templates

A launch template captures the configuration needed to launch an EC2 instance: AMI ID, instance type, key pair, security groups, IAM instance profile, user data, and EBS volumes. Launch templates support versioning — you can update the template without changing running instances, and ASGs can reference a specific version or `$Latest`.

### Auto Scaling Groups

An ASG manages a fleet of EC2 instances, launching new ones when capacity is needed and terminating them when demand drops. Key components:
- **Launch template**: defines what to launch
- **Desired/min/max capacity**: the fleet size bounds
- **Scaling policies**: how to adjust capacity

**Target tracking scaling policy**: the simplest and most common policy type. You specify a target metric (e.g. `CPU utilization = 70%`) and the ASG automatically adjusts capacity to maintain that target, adding instances when CPU is above 70% and removing them when below.

### Pricing models

| Model | Cost | Commitment | Use case |
|---|---|---|---|
| On-demand | 100% | None | Spiky/unknown workloads, dev/test |
| Reserved (1yr RI) | ~40% discount | 1 year | Steady baseline workloads |
| Reserved (3yr RI) | ~60% discount | 3 years | Long-term steady workloads |
| Savings Plans | 20–66% discount | 1–3 years | Flexible compute (EC2, Fargate, Lambda) |
| Spot | 60–90% discount | None (interruptible) | Fault-tolerant, stateless batch jobs |

**Brewbase strategy**: baseline on Reserved Instances or Savings Plans; burst capacity on Spot using ASG with Mixed Instances Policy.

### Key terms

| Term | Definition |
|---|---|
| AMI | Amazon Machine Image — a template for the OS, pre-installed software, and storage volumes used to launch EC2 instances |
| Launch template | An EC2 configuration document (AMI, instance type, SGs, IAM role, user data) used by ASGs and manual launches |
| Auto Scaling Group | A managed fleet of EC2 instances that scales between min and max based on demand |
| Target tracking policy | An ASG scaling policy that keeps a metric (e.g. CPU) at a specified target value by adding or removing instances |
| Instance profile | The IAM role wrapper that attaches a role to an EC2 instance so its processes can call AWS APIs |
| User data | A shell script or cloud-init directive run once when an instance first launches |
| Spot interruption | A 2-minute notice given to Spot instances before AWS reclaims them; applications must handle termination gracefully |
| Savings Plans | A flexible pricing commitment ($/hr compute spend) that applies to EC2, Fargate, and Lambda; more flexible than Reserved Instances |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    ASG["Auto Scaling Group\nmin=1 max=5 desired=2"]
    LT["Launch Template\nAMI + t3.medium\n+ brewbase-instance-profile\n+ SG-APP"]
    EC2_A["EC2 Instance\nAZ-a"]
    EC2_B["EC2 Instance\nAZ-b"]
    CW["CloudWatch\nCPU Target 70%"]
    ASG -- uses --> LT
    ASG -- manages --> EC2_A & EC2_B
    CW -- scale out/in --> ASG
```

## 6. Real-world engineering examples

**Right-sizing saves 40%**: Brewbase's initial EC2 fleet uses `m5.xlarge` (4 vCPU, 16 GB) instances running the orders-api. CloudWatch metrics show average CPU of 12% and memory of 30%. Right-sizing to `t3.large` (2 vCPU, 8 GB burstable) saves 40% on compute cost while handling the same load with burst capacity for traffic spikes.

**Spot in the ASG save 70%**: The Brewbase background worker (Python data processor) runs in an ASG with a Mixed Instances Policy: 1 on-demand base capacity + up to 4 Spot instances. The workers are stateless and retry-able (jobs are queued in SQS). When Spot instances are interrupted (2-minute warning), the job is returned to the SQS queue. Total compute cost drops 70% compared to all on-demand.

## 7. Technical demonstration

```bash
# Get the latest Amazon Linux 2023 AMI for ap-south-1
AMI_ID=$(aws ssm get-parameter \
  --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameter.Value' --output text --profile brewbase-lab)
echo "AMI: $AMI_ID"

# Create a launch template for the Brewbase app server
LT_ID=$(aws ec2 create-launch-template \
  --launch-template-name brewbase-app-lt \
  --version-description "v1 initial" \
  --launch-template-data "{
    \"ImageId\": \"$AMI_ID\",
    \"InstanceType\": \"t3.micro\",
    \"IamInstanceProfile\": {\"Name\": \"brewbase-instance-profile\"},
    \"SecurityGroupIds\": [\"$SG_APP\"],
    \"UserData\": \"$(echo '#!/bin/bash
echo \"Brewbase app server started\" >> /var/log/user-data.log' | base64)\",
    \"TagSpecifications\": [{
      \"ResourceType\": \"instance\",
      \"Tags\": [{\"Key\":\"Name\",\"Value\":\"brewbase-app\"},{\"Key\":\"Project\",\"Value\":\"brewbase\"}]
    }]
  }" \
  --query 'LaunchTemplate.LaunchTemplateId' --output text \
  --profile brewbase-lab)
echo "Launch Template: $LT_ID"

# Create an Auto Scaling Group
aws autoscaling create-auto-scaling-group \
  --auto-scaling-group-name brewbase-app-asg \
  --launch-template "LaunchTemplateId=$LT_ID,Version=\$Latest" \
  --min-size 1 \
  --max-size 5 \
  --desired-capacity 2 \
  --vpc-zone-identifier "$PRIV_A,$PRIV_B" \
  --tags Key=Project,Value=brewbase,PropagateAtLaunch=true \
  --profile brewbase-lab

# Add a target tracking scaling policy (CPU target 70%)
aws autoscaling put-scaling-policy \
  --auto-scaling-group-name brewbase-app-asg \
  --policy-name cpu-target-tracking \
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
```

## 8. Hands-on lab

See [LAB11 — Deploy a self-healing Brewbase app tier with an ASG](../labs/LAB11_Deploy_a_self-healing_Brewbase_app_tier_with_an_ASG/README.md) for the full instructions.

Lab summary:
- Create a launch template for the Brewbase app server (AL2023 AMI, t3.micro, brewbase-instance-profile)
- Create an ASG with desired=2, min=1, max=5 across two private subnets
- Add a target tracking policy at 70% CPU
- Terminate one instance manually and observe the ASG replacing it (self-healing)
- Run a CPU stress test and observe the ASG scaling out

## 9. Common mistakes and troubleshooting
- **Using the latest AMI without pinning a version in the launch template**: `resolve:ssm:/aws/service/ami-amazon-linux-latest/...` resolves to a different AMI over time. For production ASGs, pin a specific AMI ID after testing. Unexpected AMI changes can break user data scripts or introduce OS bugs.
- **Setting max capacity too low**: An ASG with max=2 cannot scale beyond 2 instances even if traffic demands 10. The ASG respects the max as a hard ceiling. Set max to the highest you would ever want to pay for, not the expected number of instances.
- **Not separating scale-out and scale-in cooldowns**: The default cooldown for target tracking is 300 seconds for both directions. Use a shorter scale-out cooldown (60 seconds) to respond quickly to load spikes, and a longer scale-in cooldown (300 seconds) to prevent thrashing.
- **Leaving Spot instances without termination handling**: Spot instances receive a 2-minute interruption notice via EC2 instance metadata and EventBridge. Without a handler that gracefully stops the application (flush queues, complete current jobs), Spot interruptions cause data loss or dropped requests.
- **Forgetting to tag instances and volumes**: Launch template tags do not automatically apply to EBS volumes unless `PropagateAtLaunch=true` is set. Without tags, Cost Explorer cannot attribute costs to the correct team.

## 10. Best practices

- **Use launch templates, not launch configurations**: Launch configurations are legacy and do not support all EC2 features (Spot Mixed Instances, Graviton). Always use launch templates.
- **Enable EC2 instance type flexibility in the ASG**: Use a Mixed Instances Policy with multiple similar instance types (t3.large, t3a.large, m6a.large). This increases Spot availability and reduces on-demand costs when Spot is unavailable.
- **Set a scale-out cooldown of 60 seconds and scale-in of 300 seconds**: Scale out fast to absorb traffic spikes; scale in slowly to avoid removing capacity during transient dips.
- **Use managed termination protection for stateful instances**: Enable `InstanceProtectionFromScaleIn` for any instance that is draining connections or processing a critical job. The ASG will not terminate protected instances during scale-in.
- **Review the ASG activity history after incidents**: `aws autoscaling describe-scaling-activities` shows every launch, terminate, and failed event with reasons. This is the first place to look when an ASG is not scaling as expected.

## 11. Knowledge check

1. **What do the components of the instance type name `c6g.4xlarge` tell you?**

<details><summary>Answer</summary>
`c` = Compute optimized family (high CPU-to-RAM ratio). `6` = 6th generation (newer silicon, better price-performance). `g` = Graviton (ARM-based AWS chip, typically 10–20% cheaper than x86 at same performance). `4xlarge` = 4 × large = 16 vCPU, 32 GB RAM (the multiplier doubles with each size step from large).
</details>

2. **You want to run Brewbase on the cheapest possible compute for a production baseline that runs 24/7. Which pricing model should you use?**

<details><summary>Answer</summary>
1-year or 3-year Reserved Instances (or Compute Savings Plans) provide the best discount (40–60%) for steady 24/7 workloads. Spot instances would be cheaper but are not suitable for production baselines because they can be interrupted. Savings Plans offer similar discounts to Reserved Instances but with more flexibility (apply to EC2, Fargate, and Lambda, and to any region).
</details>

3. **What is a launch template and why is it preferred over manually specifying parameters each time?**

<details><summary>Answer</summary>
A launch template is a versioned EC2 configuration document containing AMI, instance type, security groups, IAM profile, user data, and other parameters. It is preferred because: (1) it ensures consistent configuration across all instances in an ASG; (2) it supports versioning so you can update and roll back configuration; (3) it supports Mixed Instances Policies and Spot; (4) launch configurations (the older alternative) are deprecated. Auto Scaling Groups require a launch template or configuration; launch templates are the modern standard.
</details>

4. **An ASG has min=1, max=10, desired=3. A target tracking policy targets 70% CPU. Load increases and all 3 instances are at 90% CPU. What does the ASG do?**

<details><summary>Answer</summary>
The ASG launches additional instances to bring CPU utilization down to 70%. It calculates the number of instances needed: if 3 instances at 90% CPU need to become 70%, it needs approximately 3 × (90/70) ≈ 3.9 → 4 instances. The ASG launches 1 new instance (bringing total to 4) and monitors the effect. If CPU is still above 70% after the scale-out cooldown, it may launch another. This continues until CPU is at or below the target, or until max=10 is reached.
</details>

5. **What is the 2-minute notice, and which workloads must handle it?**

<details><summary>Answer</summary>
When AWS reclaims a Spot instance, it sends a termination notice 2 minutes before the instance is stopped. The notice is available via EC2 instance metadata (`/latest/meta-data/spot/termination-time`) and as an EventBridge event. Workloads that must handle it: any stateful or long-running Spot jobs (batch processors, data pipelines). Stateless workloads (web servers behind an ALB) handle it automatically via connection draining. Workloads that cannot handle it should NOT use Spot: databases, session stores, or anything without checkpoint/retry logic.
</details>

6. **What is the difference between desired capacity, minimum capacity, and maximum capacity in an ASG?**

<details><summary>Answer</summary>
Minimum capacity: the ASG will never go below this number of instances, even if scaling policies suggest scaling to 0. Maximum capacity: the hard ceiling; the ASG will never launch more than this number, even if CPU is at 100%. Desired capacity: the current target number of instances; the ASG launches or terminates to reach this number. Scaling policies and scheduled actions change desired capacity (within the min/max bounds). Manually setting desired capacity overrides what scaling policies have set.
</details>

7. **You update the AMI in a launch template to version 2. Do existing instances in the ASG use the new AMI immediately?**

<details><summary>Answer</summary>
No. Existing running instances are not affected by launch template updates. The new AMI only applies to instances launched after the update. To roll out the new AMI to the entire fleet, you must perform an instance refresh (`aws autoscaling start-instance-refresh`) or manually terminate and replace instances. Instance refresh performs a rolling replacement with configurable health check grace periods.
</details>

8. **A Savings Plan covers 70% of your Brewbase compute spend (EC2 and Fargate). What happens to the remaining 30%?**

<details><summary>Answer</summary>
The remaining 30% is charged at on-demand rates. Savings Plans provide a commitment ($/hr) that is applied to EC2, Fargate, and Lambda usage in the order: EC2 first (highest discount), then Fargate, then Lambda. Any usage above the commitment amount is charged on-demand. To fully cover compute spend, you would need to increase the Savings Plan commitment to cover 100% of the baseline; burst capacity above the commitment is charged on-demand.
</details>

## 12. Practical assignment

1. Using the CLI from Section 7, create a launch template for a Brewbase app server
2. Create an ASG with desired=2, min=1, max=4 across two private subnets
3. Add a target tracking policy targeting 70% CPU with scale-out cooldown 60s and scale-in cooldown 300s
4. Terminate one instance from the ASG and observe the ASG automatically launching a replacement within 2 minutes
5. Use `aws autoscaling describe-scaling-activities` to view the launch event

## 13. Lesson summary

- Instance type names encode family (compute profile), generation, processor variant, and size; newer generations are almost always cheaper per unit of work
- Launch templates are versioned EC2 configurations used by ASGs; use them instead of launch configurations (deprecated)
- ASGs maintain a desired number of instances between min and max, automatically replacing failed instances and scaling based on policies
- Target tracking is the simplest scaling policy: set a target metric (CPU 70%) and the ASG adjusts capacity to maintain it
- Pricing: on-demand > reserved/savings plans (40–60% discount) > spot (60–90% discount but interruptible); use savings plans for baseline, spot for fault-tolerant bursts

## 14. Further learning

- [EC2 Instance Types](https://aws.amazon.com/ec2/instance-types/) — Full family and size matrix with vCPU, RAM, and pricing
- [Launch Templates Documentation](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-launch-templates.html) — Creating, versioning, and using launch templates
- [Auto Scaling User Guide](https://docs.aws.amazon.com/autoscaling/ec2/userguide/what-is-amazon-ec2-auto-scaling.html) — ASG lifecycle, scaling policies, and instance refresh
- [EC2 Spot Best Practices](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/spot-best-practices.html) — Spot interruption handling, mixed instances policies, and diversification
- [AWS Pricing Calculator](https://calculator.aws/) — Compare on-demand, reserved, savings plan, and spot pricing for specific workloads
