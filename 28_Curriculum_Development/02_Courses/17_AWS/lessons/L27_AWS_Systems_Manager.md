---
id: C17-L27
title: "Systems Manager for fleet operations"
course: C17
module: C17-M6
lesson_number: 27
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

AWS Systems Manager (SSM) is a unified operations platform for managing EC2 instances, on-premises servers, and ECS containers. For Brewbase, SSM replaces SSH and bastion hosts, provides a central parameter store for configuration, automates patch management, and executes runbooks for operational tasks.

The core principle: no inbound ports, no SSH keys, no bastion hosts. The SSM Agent on each EC2 instance communicates outbound to the SSM endpoint over HTTPS (port 443), and SSM sends commands back through that established connection.

## 2. Prerequisites

- Completed C17-L07 (EC2 — the SSM agent runs on the instance)
- Completed C17-L08 (IAM — the instance profile must have the `AmazonSSMManagedInstanceCore` policy)

## 3. Learning objectives

- Explain how Session Manager replaces SSH without opening port 22
- Run commands on multiple instances simultaneously with Run Command
- Store configuration in Parameter Store and retrieve it in EC2 user data
- Automate patch management with Patch Manager

## 4. Conceptual explanation

### Session Manager

Session Manager opens an interactive browser-based or CLI-based shell session to an EC2 instance without any inbound security group rules (no port 22). It uses the SSM Agent (pre-installed on Amazon Linux 2 / AL2023) polling SSM over outbound HTTPS.

Sessions are logged to CloudWatch Logs and S3 for audit. IAM policies control who can start sessions (`ssm:StartSession`) and which instances they can access (using `ssm:resourceTag` conditions).

```bash
# Start a session via CLI (no SSH key needed)
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

### Run Command

Run Command executes a script or document on one or more instances in parallel. Use it for: installing packages, applying configuration changes, collecting diagnostics, and triggering deployment scripts.

```bash
aws ssm send-command \
  --document-name AWS-RunShellScript \
  --targets '[{"Key":"tag:Environment","Values":["production"]}]' \
  --parameters 'commands=["systemctl restart orders-api", "systemctl status orders-api"]' \
  --profile brewbase-lab
```

Targets can be specific instance IDs or tag-based filters (all instances with `Environment=production`). Command output is streamed to CloudWatch Logs.

### Parameter Store

Parameter Store stores configuration values as strings or encrypted strings (`SecureString`, encrypted with KMS). It supports:
- **Standard parameters**: free, up to 10,000 parameters, 4 KB each
- **Advanced parameters**: $0.05/parameter/month, up to 100 KB, TTL (expiry), parameter labels

**Hierarchy pattern for Brewbase**:
```
/brewbase/production/db-host
/brewbase/production/db-port
/brewbase/production/queue-url
/brewbase/staging/db-host
```

Retrieve a whole path in EC2 user data:
```bash
DB_HOST=$(aws ssm get-parameter \
  --name /brewbase/production/db-host \
  --query 'Parameter.Value' --output text)
```

### Patch Manager

Patch Manager automates OS patching for EC2 instances. It uses a **patch baseline** (which patches to approve: Critical, Important, by CVE, by age) and a **maintenance window** (when to apply patches: every Sunday 02:00–04:00).

For Brewbase: a custom patch baseline approves Critical and Important patches for Amazon Linux 2023 that have been available for at least 7 days. The maintenance window runs every Sunday at 02:00 IST with a 2-hour cutoff and patch scan on all instances tagged `PatchGroup=brewbase-prod`.

### Automation documents

SSM Automation documents (SSM Documents of type `Automation`) define multi-step operational procedures using `aws:executeAwsApi`, `aws:runInstances`, `aws:waitForAwsResourceProperty`, and `aws:branch` actions. Use them to automate: DR failover steps (promote RDS read replica, scale ASG), golden AMI creation, and compliance remediations triggered by AWS Config rules.

### Key terms

| Term | Definition |
|---|---|
| SSM Agent | Software pre-installed on Amazon Linux that communicates with SSM over outbound HTTPS |
| Session Manager | SSH replacement — interactive shell sessions without inbound ports |
| Run Command | Execute scripts on multiple instances in parallel |
| Parameter Store | Hierarchical configuration store (free Standard tier, $0.05/month Advanced) |
| Patch baseline | A filter defining which OS patches to approve for Patch Manager |
| Maintenance window | A scheduled time window for Patch Manager to apply patches |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — reference: Brewbase VPC topology showing EC2 instances managed by SSM without inbound port 22
flowchart TD
    Admin["Admin / Developer\n(CLI or console)"]
    SSM["AWS SSM Service\n(HTTPS endpoint)"]
    Agent["SSM Agent\n(EC2 instance)\noutbound HTTPS:443"]
    ParamStore["Parameter Store\n/brewbase/production/*"]
    PatchMgr["Patch Manager\nbaseline + maintenance window"]
    CloudTrail["CloudTrail\nSession audit logs"]

    Admin -->|"start-session / send-command"| SSM
    SSM -->|"command over established connection"| Agent
    Agent -->|"poll SSM endpoint\n(no inbound rules needed)"| SSM
    Agent -->|"reads config at startup"| ParamStore
    PatchMgr -->|"patches via Run Command"| Agent
    SSM -->|"session logs"| CloudTrail
```

## 6. Real-world engineering examples

**No more SSH keys**: Brewbase's new security policy mandates zero SSH key management. All 12 EC2 instances are accessed exclusively via Session Manager. The security group for all app instances has no inbound rules (not even port 22). When a developer needs to debug production, they run `aws ssm start-session --target i-xxx` from their laptop. The session is logged to CloudWatch Logs (`/aws/ssm/sessions`). Access is controlled by IAM: junior engineers have `ssm:StartSession` restricted to instances with `tag:Environment=development`.

**Automated patch cycle**: every Sunday at 02:00 IST, the Patch Manager maintenance window runs `AWS-RunPatchBaseline` on all `PatchGroup=brewbase-prod` instances. The patch baseline approves `CRITICAL` and `IMPORTANT` patches for AL2023 available for 7+ days. The process: (1) scan for missing patches, (2) download and install, (3) reboot if required, (4) verify post-patch status. Patch compliance reports appear in the SSM console and SNS sends a summary email to the platform team.

## 7. Technical demonstration

```bash
# 1. Verify SSM connectivity to an instance
aws ssm describe-instance-information \
  --filters Key=InstanceIds,Values=$INSTANCE_ID \
  --query 'InstanceInformationList[0].{Status:PingStatus,Agent:AgentVersion,OS:PlatformName}' \
  --profile brewbase-lab
# Expected: PingStatus: Online

# 2. Run a command on all production instances
CMD_ID=$(aws ssm send-command \
  --document-name AWS-RunShellScript \
  --targets '[{"Key":"tag:Environment","Values":["production"]}]' \
  --parameters '{"commands":["hostname","uptime","cat /etc/os-release | head -3"]}' \
  --output-s3-bucket-name brewbase-ssm-logs \
  --query 'Command.CommandId' --output text \
  --profile brewbase-lab)

# Wait and check output
aws ssm list-command-invocations \
  --command-id $CMD_ID \
  --details \
  --query 'CommandInvocations[*].{Instance:InstanceId,Status:Status,Output:CommandPlugins[0].Output}' \
  --profile brewbase-lab

# 3. Store a parameter
aws ssm put-parameter \
  --name /brewbase/production/db-host \
  --type String \
  --value "brewbase-pg.xxxxx.ap-south-1.rds.amazonaws.com" \
  --profile brewbase-lab

# Retrieve a parameter
aws ssm get-parameter \
  --name /brewbase/production/db-host \
  --query 'Parameter.Value' --output text \
  --profile brewbase-lab

# Get all parameters by path
aws ssm get-parameters-by-path \
  --path /brewbase/production \
  --query 'Parameters[*].{Name:Name,Value:Value}' \
  --profile brewbase-lab

# 4. Start a session (interactive — requires terminal)
# aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

## 8. Hands-on lab

See [LAB27 — Manage Brewbase instances with SSM and Parameter Store](../labs/LAB27_SSM_and_Parameter_Store/README.md) for the full instructions.

## 9. Common mistakes and troubleshooting
- **Missing the `AmazonSSMManagedInstanceCore` policy on the instance profile**: the SSM Agent cannot register with SSM or receive commands without this policy. It grants `ssm:*`, `ec2messages:*`, `cloudwatch:PutMetricData`, and `s3:GetObject` for SSM-managed content. Without it, the instance never appears in the SSM console.
- **No VPC endpoint for SSM in private subnets**: EC2 instances in private subnets (no NAT gateway) need three Interface VPC endpoints to reach SSM: `com.amazonaws.ap-south-1.ssm`, `com.amazonaws.ap-south-1.ssmmessages`, and `com.amazonaws.ap-south-1.ec2messages`. Missing any of these causes Session Manager to fail with a timeout.
- **Storing secrets in Parameter Store Standard without encryption**: Parameter Store Standard string parameters are not encrypted at rest. For secrets (API keys, database passwords), use `SecureString` type with a KMS key. For non-secret configuration (db-host, queue-url), plain `String` is fine.
- **Not setting a parameter hierarchy**: storing all parameters at the root level (`/db-host`, `/queue-url`) without environment prefixes causes confusion and cross-environment access. Use `/service/environment/parameter` hierarchy.

## 10. Best practices

- **Replace all SSH with Session Manager**: Session Manager provides better audit logging, IAM-based access control, and no key management overhead. The only reason to keep SSH is for tools that do not support SSM (some deployment tools, old CI/CD systems).
- **Use Parameter Store for environment-specific configuration**: do not bake environment-specific values into AMIs or Docker images. At instance start, the user-data script retrieves all configuration from Parameter Store for the correct environment.
- **Use `PatchGroup` tags to separate patch baselines**: tag production instances with `PatchGroup=brewbase-prod` and development instances with `PatchGroup=brewbase-dev`. Create separate patch baselines for each group: production delays patches 7 days, development applies patches immediately.
- **Enable SSM Inventory**: SSM Inventory collects metadata from EC2 instances (installed software, network configuration, services, registry). It populates the SSM Explorer dashboard and helps identify instances running unsupported software versions.

## 11. Knowledge check

1. **How does Session Manager connect to an EC2 instance without opening port 22?**

<details><summary>Answer</summary>
The SSM Agent on the EC2 instance makes an outbound HTTPS (port 443) connection to the SSM service endpoint. When you start a Session Manager session, SSM uses that existing outbound connection (a persistent WebSocket channel) to send shell commands to the agent. The agent streams the output back over the same connection. Since the connection is initiated by the agent (outbound), no inbound security group rules are required. The only requirements are: (1) outbound HTTPS from the instance to `ssm.ap-south-1.amazonaws.com`, (2) the `AmazonSSMManagedInstanceCore` IAM policy on the instance profile.
</details>

2. **What three VPC Interface endpoints are required for Session Manager to work in a private subnet without a NAT gateway?**

<details><summary>Answer</summary>
(1) `com.amazonaws.ap-south-1.ssm` — the SSM API endpoint (for command dispatch and parameter retrieval); (2) `com.amazonaws.ap-south-1.ssmmessages` — the SSM Messages endpoint (for Session Manager's interactive shell channel); (3) `com.amazonaws.ap-south-1.ec2messages` — the EC2 Messages endpoint (for Run Command message delivery). Additionally, an S3 Gateway endpoint is recommended for Run Command output logging to S3.
</details>

3. **What is the difference between a `String` and `SecureString` parameter in Parameter Store?**

<details><summary>Answer</summary>
A `String` parameter is stored in plaintext and returned in plaintext on retrieval. It is appropriate for non-sensitive configuration (database hostname, queue URL, feature flags). A `SecureString` parameter is encrypted with a KMS key (either the default SSM key `aws/ssm` or a CMK). It is returned in plaintext only when the caller has both `ssm:GetParameter` permission and `kms:Decrypt` permission on the key. Use `SecureString` for secrets (API keys, passwords) and `String` for non-sensitive configuration.
</details>

4. **What is a Patch Manager patch baseline, and what parameters does it define?**

<details><summary>Answer</summary>
A patch baseline defines which OS patches are approved for installation by Patch Manager. Parameters: (1) operating system (Amazon Linux 2023, Ubuntu, Windows Server, etc.); (2) patch classification filters (Critical, Important, Moderate, Low, Informational); (3) patch approval delay in days (approve patches N days after they are released, to allow time for stability testing); (4) auto-approval rules; (5) explicitly approved or rejected patch lists (by CVE or KB article ID). The baseline is associated with a maintenance window task and a `PatchGroup` tag value.
</details>

5. **What is the `PatchGroup` tag, and how does Patch Manager use it?**

<details><summary>Answer</summary>
The `PatchGroup` tag (case-sensitive, key must be `Patch Group` or the SSM API identifier `PatchGroup`) on an EC2 instance associates it with a Patch Manager patch baseline and maintenance window target. When Patch Manager runs `AWS-RunPatchBaseline`, it applies the baseline associated with the `PatchGroup` tag. For example, instances tagged `PatchGroup=brewbase-prod` use the production baseline (7-day delay, Critical+Important only), while `PatchGroup=brewbase-dev` uses the development baseline (no delay, all severities).
</details>

6. **What IAM action controls who can start a Session Manager session, and how can you restrict it to specific instances?**

<details><summary>Answer</summary>
The IAM action `ssm:StartSession` controls Session Manager access. To restrict it to specific instances, use a condition on the resource ARN and instance tags: `Condition: StringEquals: ssm:resourceTag/Environment: production`. For example, to allow engineers to access only development instances: `Allow ssm:StartSession on arn:aws:ec2:*:*:instance/* if ssm:resourceTag/Environment = development`. This prevents production access without requiring separate IAM roles.
</details>

7. **What is SSM Automation, and how does it differ from Run Command?**

<details><summary>Answer</summary>
SSM Run Command executes a shell script or SSM Document on one or more EC2 instances in parallel. It is instance-centric: the action runs on the instance's OS. SSM Automation executes a multi-step workflow using AWS API calls, AWS CLI commands, and control flow logic (branches, waits, approvals). It is API-centric: it can create EC2 instances, snapshot RDS, update Route 53 records, and call Lambda functions — none of which require an agent on an instance. Use Run Command for instance-level operations (restarting a service, running a script); use Automation for orchestrating AWS resources (DR failover, golden AMI creation).
</details>

8. **How do you retrieve multiple parameters by path in a single API call?**

<details><summary>Answer</summary>
Use `aws ssm get-parameters-by-path --path /brewbase/production`. This returns all parameters under the `/brewbase/production/` hierarchy in one call (paginated). Add `--recursive` to retrieve parameters in sub-paths too (e.g., `/brewbase/production/db/host` if the hierarchy has sub-levels). Add `--with-decryption` to decrypt `SecureString` parameters in the same call (requires `kms:Decrypt` permission). This is more efficient than individual `get-parameter` calls per parameter.
</details>

## 12. Practical assignment

1. Verify that an EC2 instance's SSM agent is online with `describe-instance-information`
2. Use Run Command (`AWS-RunShellScript`) to run `hostname` and `df -h` on all instances tagged `Environment=production`
3. Create Parameter Store parameters at `/brewbase/production/db-host` and `/brewbase/production/queue-url`
4. Start a Session Manager session to an EC2 instance and retrieve a Parameter Store value inside the session
5. Configure a custom patch baseline for Amazon Linux 2023 that approves Critical and Important patches with a 7-day delay

## 13. Lesson summary

- Session Manager replaces SSH: no port 22, no keys, IAM-controlled, audit-logged
- Private subnets need three Interface VPC endpoints (ssm, ssmmessages, ec2messages) for SSM without NAT
- Parameter Store Standard (free) for non-secret config; `SecureString` (KMS-encrypted) for secrets
- Patch Manager uses patch baselines (what to patch) + maintenance windows (when to patch) + `PatchGroup` tags (who to patch)
- SSM Automation orchestrates multi-step AWS API workflows; Run Command executes scripts on instance OSes

## 14. Further learning

- [AWS Systems Manager User Guide](https://docs.aws.amazon.com/systems-manager/latest/userguide/)
- [Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
- [Parameter Store](https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-parameter-store.html)
- [Patch Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-patch.html)
- [SSM Automation](https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-automation.html)
