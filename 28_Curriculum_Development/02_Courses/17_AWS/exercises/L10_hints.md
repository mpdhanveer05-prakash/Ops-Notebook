# C17-L10 — DNS with Route 53: private hosted zones and resolver: Knowledge Check Hints

**Q1 hint:** AWS reserves the VPC CIDR base address plus 2 as the DNS resolver IP. If the VPC CIDR is `10.0.0.0/16`, what is 10.0.0.0 + 2?

**Q2 hint:** Alias records resolve at the Route 53 layer (single lookup). CNAME records require an extra resolution step. Which supports the zone apex, and which incurs an additional charge per query?

**Q3 hint:** A private hosted zone is associated with specific VPCs. VPC peering creates a network path but does not share DNS associations. What CLI command explicitly adds a VPC to a private zone's association list?

**Q4 hint:** "Hybrid DNS" means both directions: AWS to on-premises AND on-premises to AWS. What type of Resolver endpoint handles each direction?

**Q5 hint:** DNS mandates that NS and SOA records must exist at the zone apex. What DNS constraint prevents any other record type from coexisting with a CNAME at the same name?

**Q6 hint:** RDS Multi-AZ failover happens at the database layer. The DNS name is updated to point to the standby. What is the typical time for the DNS change to propagate after the failover begins?

**Q7 hint:** An ALB's IPs change as it scales. A CNAME works but requires an extra lookup. What AWS-specific record type resolves an ALB DNS name to its current IPs in a single response, and can be used at the zone apex?

**Q8 hint:** DNS TTL is a client-side cache duration. After a record changes, old clients keep using the cached IP until the TTL expires. With TTL=300, what is the maximum time a client can use a stale IP after the failover?
