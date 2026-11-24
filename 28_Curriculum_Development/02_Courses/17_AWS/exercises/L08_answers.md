# C17-L08 — Security groups and VPC Flow Logs: Knowledge Check Answers

**Q1:** A security group allows inbound port 8080 from `SG-ALB`. A new ALB is deployed and assigned `SG-ALB`. Does the existing app security group rule need to be updated?

**A1:** No. The rule references the security group ID `SG-ALB`, not an IP address. Any ENI with `SG-ALB` attached can connect on port 8080, regardless of the IP address assigned to that ALB. This is the key advantage of security group chaining — the rule automatically applies to all current and future resources that have `SG-ALB` attached.

---

**Q2:** You enable VPC Flow Logs at the VPC level with traffic type ALL. A connection is blocked by a security group. Will it appear as REJECT or ACCEPT in the logs?

**A2:** REJECT. Flow Logs record the action taken for each flow: ACCEPT when the connection was allowed by the security group (or NACL), and REJECT when it was denied. A security group deny and a NACL deny both show as REJECT. The `dstport` field tells you which service was being accessed when the rejection occurred.

---

**Q3:** Why do security groups not need outbound rules for responses to inbound connections?

**A3:** Security groups are stateful. They track the state of TCP connections. When an inbound connection is allowed (e.g. port 8080 from the ALB), the security group automatically allows the response traffic in the other direction (from the app server back to the ALB on ephemeral ports). No explicit outbound rule is needed. This is fundamentally different from NACLs, which are stateless and require explicit rules for both directions.

---

**Q4:** What is the minimum wait time before you can expect to see a Flow Log record for a connection made now?

**A4:** ~10–15 minutes. Flow Logs use a capture window (typically 10 minutes) during which records are aggregated. After the capture window closes, the logs are delivered to the destination (CloudWatch or S3) within another few minutes. For real-time traffic analysis, use VPC Traffic Mirroring or a third-party tool. Flow Logs are suitable for retrospective analysis, not live debugging.

---

**Q5:** A database security group has no outbound rules (all outbound removed). The database successfully replies to queries from the app server. Why?

**A5:** Because security groups are stateful. The database did not initiate the connection — the app server did. The inbound rule allows the app's connection on port 5432. Once the inbound connection is established, the response traffic from the database back to the app is automatically allowed by stateful tracking, even with no outbound rules. Outbound rules only matter for connections that the database itself initiates.

---

**Q6:** You want to audit which security groups allow inbound access from `0.0.0.0/0` on any port. Write the CLI command.

**A6:**
```bash
aws ec2 describe-security-groups \
  --filters Name=ip-permission.cidr,Values="0.0.0.0/0" \
  --query 'SecurityGroups[*].{GroupId:GroupId,Name:GroupName,Rules:IpPermissions}' \
  --profile brewbase-lab
```
This returns all security groups that have at least one inbound rule allowing traffic from `0.0.0.0/0`.

---

**Q7:** Flow Logs show REJECT for `dstport 5432` from `10.0.11.5`. The security group allows port 5432 from `SG-APP`, and the app instance has `SG-APP` attached. What else could cause the REJECT?

**A7:** A NACL explicit deny. NACLs are evaluated before security groups for inbound traffic at the subnet boundary. If the data subnet's NACL has a deny rule for port 5432 (or for all traffic from the private subnet CIDR), the connection is rejected at the subnet level before the security group is even evaluated. Check the data subnet's inbound NACL rules for any deny entries that match port 5432.

---

**Q8:** You need to allow an RDS instance to call an external payment API. The RDS instance is in the data subnet with `SG-DB` and no outbound rules. What is the minimum change needed?

**A8:** Add an outbound rule to `SG-DB`: allow TCP port 443 to `0.0.0.0/0` (or the specific CIDR of the payment API). The data subnet route table must also have a route to the internet (NAT Gateway). However, allowing an RDS instance to initiate outbound internet connections is a security concern — consider using a Lambda function as a proxy to keep the database isolated and route outbound calls through the application tier instead.
