# C17-L09 — VPC Peering and Transit Gateway: Knowledge Check Answers

**Q1:** VPC-A peers with VPC-B, and VPC-B peers with VPC-C. Can an instance in VPC-A reach an instance in VPC-C via VPC-B?

**A1:** No. VPC peering is non-transitive. Traffic from VPC-A to VPC-B via peering is allowed (if routes are in place), but VPC-B does not forward that traffic onward to VPC-C via its peering with VPC-C. For VPC-A to reach VPC-C, you must create a separate VPC-A↔VPC-C peering connection and add corresponding routes.

---

**Q2:** You have 10 VPCs that all need to communicate with each other. How many VPC Peering connections are required?

**A2:** N×(N-1)/2 = 10×9/2 = 45 peering connections. Each peering connection requires route table entries in both VPCs, so this also means managing 90 route table entries (45 × 2). At this scale, Transit Gateway is significantly more manageable.

---

**Q3:** What is the per-hour cost of a Transit Gateway with five VPC attachments (no data transfer)?

**A3:** $0.05/hr × 5 attachments = $0.25/hr = $6/day = ~$180/month. Data transfer charges ($0.02/GB) are additional. Compare this against the operational cost of maintaining 10 peering connections (45 connections for 10 VPCs), which is free but complex to manage.

---

**Q4:** How do you share a Transit Gateway from account A with account B in the same AWS Organization?

**A4:** Share the Transit Gateway from account A using AWS Resource Access Manager (RAM): `aws ram create-resource-share --name tgw-share --resource-arns arn:aws:ec2:ap-south-1:ACCOUNT_A:transit-gateway/$TGW_ID --principals ACCOUNT_B_ID`. Account B then sees the shared TGW and can create attachments to it. Within an Organization, RAM sharing can be done without individual account invitations by using the organization ID as the principal.

---

**Q5:** Brewbase has a production VPC and a staging VPC connected to a Transit Gateway. How do you prevent staging from reaching the production RDS database?

**A5:** Create two TGW route tables: `rt-prod` (associated with the prod VPC attachment, routes to shared services only) and `rt-staging` (associated with the staging VPC attachment, routes to staging and shared services only). Do not add a route to the prod VPC in `rt-staging`. This prevents staging from routing to the production VPC at the Transit Gateway level, regardless of security group configuration.

---

**Q6:** What must both VPCs have in order for VPC peering to work?

**A6:** (1) A VPC peering connection accepted by both sides (requester and accepter). (2) Non-overlapping CIDR blocks. (3) Route table entries in each VPC pointing to the other VPC's CIDR via the peering connection ID (`pcx-xxx`). All three are required. Missing any one of them means traffic cannot flow, even if the peering connection is in the "active" state.

---

**Q7:** What is the data transfer cost for traffic between two EC2 instances in the same AZ using VPC peering?

**A7:** Free. VPC peering data transfer within the same AWS Region and same AZ is free. Cross-AZ peering within the same region costs $0.01/GB in each direction (the standard cross-AZ data transfer charge). Cross-region peering costs at the inter-region data transfer rate.

---

**Q8:** Why does Transit Gateway support VPN and Direct Connect attachments, but VPC Peering does not?

**A8:** VPC Peering is a pure VPC-to-VPC networking construct — it only connects two VPC CIDRs. Transit Gateway is a network hub that supports multiple attachment types: VPC attachments, Site-to-Site VPN attachments, Direct Connect Gateway attachments, and even TGW peering attachments (connecting two TGWs). The TGW's route tables can then route between all attachment types, allowing an on-premises network connected via VPN to reach all VPCs attached to the TGW.
