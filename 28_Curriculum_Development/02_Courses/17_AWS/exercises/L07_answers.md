# C17-L07 — Egress options: NAT Gateway, VPC Endpoints and PrivateLink: Knowledge Check Answers

**Q1:** You want to route S3 traffic from private subnets through the AWS backbone without paying NAT Gateway data processing charges. What do you create and where?

**A1:** Create a Gateway VPC Endpoint for S3 (`com.amazonaws.ap-south-1.s3`). When creating it, specify the private route table IDs — the endpoint automatically adds a route entry for the S3 prefix list to each route table. Traffic from private subnet instances to S3 then uses the prefix list route (AWS backbone) instead of the `0.0.0.0/0` route (NAT Gateway). Gateway endpoints are free.

---

**Q2:** An interface endpoint for SSM is created in private subnets. An EC2 instance still uses the public SSM endpoint. What is the most likely cause?

**A2:** Private DNS is not enabled on the interface endpoint, or the VPC's DNS support/hostnames attributes are not enabled. With private DNS disabled, the hostname `ssm.ap-south-1.amazonaws.com` still resolves to a public IP. The endpoint also needs a security group that allows port 443 from the VPC CIDR. Check all three: `PrivateDnsEnabled: true`, VPC DNS support enabled, and endpoint security group allows 443 inbound.

---

**Q3:** What three Interface VPC Endpoints are required for SSM Session Manager to work in a private subnet with no NAT Gateway?

**A3:** `com.amazonaws.ap-south-1.ssm`, `com.amazonaws.ap-south-1.ec2messages`, and `com.amazonaws.ap-south-1.ssmmessages`. All three must be in the same subnets as the instances, with private DNS enabled, and a security group allowing port 443 from the VPC CIDR.

---

**Q4:** What is the cost of a Gateway VPC Endpoint for S3 in ap-south-1?

**A4:** Free. Gateway VPC Endpoints for S3 and DynamoDB have no hourly charge and no per-GB charge. The savings come from the NAT Gateway traffic they replace: S3 and DynamoDB traffic that previously went through the NAT Gateway (at $0.045/GB) now goes directly via the AWS backbone at no charge.

---

**Q5:** A PrivateLink service consumer creates an Interface Endpoint pointing to your NLB service. Does traffic between the consumer VPC and your VPC cross the public internet?

**A5:** No. PrivateLink traffic stays on the AWS private backbone. The consumer's interface endpoint has a private IP in their VPC subnet. Packets flow from the consumer's ENI to the producer's NLB via the AWS backbone — no internet gateway or NAT Gateway is involved on either side. The VPCs do not need to have non-overlapping CIDRs (unlike VPC peering), because traffic goes through the PrivateLink service, not IP routing.

---

**Q6:** You restrict a Gateway S3 Endpoint policy to `arn:aws:s3:::brewbase-*`. What does this prevent?

**A6:** It prevents any principal accessing S3 through that endpoint from accessing buckets that do not start with `brewbase-`. Even if an application bug or compromised credential tries to exfiltrate data to an attacker's bucket, the endpoint policy blocks the request at the network level. This is a defence-in-depth layer: IAM policies control identity-level access, endpoint policies control which S3 resources are reachable via this VPC at all.

---

**Q7:** What is the difference between a Gateway Endpoint and an Interface Endpoint at the networking layer?

**A7:** A Gateway Endpoint modifies route tables — it adds a route for the S3/DynamoDB prefix list to the AWS backbone. No ENI is created; there is no IP address for the endpoint itself. An Interface Endpoint creates one or more ENIs in your subnet with private IP addresses. DNS resolves the service hostname to these private IPs. Interface endpoints consume subnet IP addresses, appear as ENIs in your VPC, and have associated security groups.

---

**Q8:** When would you use PrivateLink instead of VPC peering to share a service between two VPCs?

**A8:** Use PrivateLink when: (1) the VPCs have overlapping CIDR blocks (PrivateLink does not require non-overlapping CIDRs, peering does); (2) you want to share a specific service rather than full VPC connectivity; (3) you are sharing across accounts or organizations; (4) you want to limit what the consumer can reach (they can only connect to the specific service, not any resource in the producer VPC). Use VPC peering when you need full IP-level connectivity between two VPCs with non-overlapping CIDRs.
