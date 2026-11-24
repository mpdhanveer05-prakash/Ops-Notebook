# C17-L09 — VPC Peering and Transit Gateway: Knowledge Check Hints

**Q1 hint:** "Non-transitive" means peering does not forward traffic. VPC-B is a peering endpoint, not a router. Can a peering endpoint pass traffic through itself to another peering?

**Q2 hint:** The formula for the number of connections needed to connect N nodes in a full mesh is N×(N−1)/2. Try it with N=10.

**Q3 hint:** Each VPC attachment has its own hourly charge. Multiply the per-attachment rate by the number of attachments to get the total hourly cost.

**Q4 hint:** AWS Resource Access Manager (RAM) is the service for sharing AWS resources across accounts. Which resource do you share: the VPC, the VPC attachment, or the Transit Gateway itself?

**Q5 hint:** Transit Gateway route tables control which attachments can route to which destinations. What prevents staging from routing to production if the route to the production VPC CIDR is simply absent from the staging route table?

**Q6 hint:** Think about the three things you do after creating a peering connection: accept it, then add routes. What happens if you skip the route table entries in one VPC?

**Q7 hint:** AWS data transfer pricing has three tiers for peering: same AZ, cross-AZ (same region), and cross-region. Which is the cheapest?

**Q8 hint:** VPC Peering connects two VPCs at the network layer. Transit Gateway is a routing hub. What types of network connections can a routing hub terminate that a VPC-to-VPC link cannot?
