# L27 Knowledge Check — Answers

**C17-L27 — AWS Systems Manager**

---

**Q1.** The SSM Agent on the EC2 instance makes an outbound HTTPS (port 443) connection to the SSM service endpoint. SSM uses that existing connection (a persistent WebSocket channel) to send shell commands; the agent streams output back over the same connection. No inbound security group rules are required. Requirements: outbound HTTPS from the instance to `ssm.ap-south-1.amazonaws.com`, plus the `AmazonSSMManagedInstanceCore` policy on the instance profile.

**Q2.** (1) `com.amazonaws.ap-south-1.ssm` — SSM API; (2) `com.amazonaws.ap-south-1.ssmmessages` — Session Manager interactive channel; (3) `com.amazonaws.ap-south-1.ec2messages` — Run Command message delivery. An S3 Gateway endpoint is recommended for Run Command output logging.

**Q3.** `String` — stored in plaintext, appropriate for non-sensitive config (hostname, URL, feature flags). `SecureString` — encrypted with KMS; returned in plaintext only when the caller also has `kms:Decrypt`. Use `SecureString` for secrets (passwords, API keys).

**Q4.** A patch baseline defines which patches are approved. Parameters: (1) OS type; (2) patch classification (Critical, Important, etc.); (3) auto-approval delay in days; (4) auto-approval rules; (5) explicitly approved or rejected patches by CVE. It is associated with a maintenance window task and a `PatchGroup` tag.

**Q5.** The `PatchGroup` tag associates an EC2 instance with a Patch Manager baseline. When Patch Manager runs `AWS-RunPatchBaseline`, it applies the baseline registered to that tag value. E.g., `PatchGroup=brewbase-prod` → 7-day delay baseline; `PatchGroup=brewbase-dev` → immediate approval baseline.

**Q6.** `ssm:StartSession` controls Session Manager access. Restrict by instance tags: `Condition: StringEquals: ssm:resourceTag/Environment: development` limits access to instances with that tag without requiring separate IAM roles.

**Q7.** Run Command is instance-centric — executes a shell script or SSM Document on EC2 instances in parallel. SSM Automation is API-centric — executes multi-step workflows of AWS API calls, with control flow (branches, waits, approvals) that can create instances, snapshot RDS, update Route 53, or call Lambda without needing an agent.

**Q8.** `aws ssm get-parameters-by-path --path /brewbase/production`. Add `--recursive` for sub-paths. Add `--with-decryption` for `SecureString` parameters (requires `kms:Decrypt`). More efficient than individual `get-parameter` calls per parameter.
