# C17-L10 — DNS with Route 53: private hosted zones and resolver: Knowledge Check Answers

**Q1:** What is the DNS resolver address for a VPC with CIDR `10.0.0.0/16`?

**A1:** `10.0.0.2` — the VPC CIDR base address plus 2. For `10.0.0.0/16`, the resolver is at `10.0.0.2`. For `172.31.0.0/16`, it would be `172.31.0.2`. This is always the second IP in the VPC CIDR block. All DNS queries from VPC resources go to this address by default.

---

**Q2:** What is the difference between a Route 53 Alias record and a CNAME?

**A2:** Alias records are AWS-specific: they resolve directly to the IP address of the target resource (ALB, CloudFront distribution, S3 bucket) in a single lookup. CNAME records point to another hostname, requiring an additional DNS lookup. Alias records can be used at the zone apex (`brewbase.internal`), CNAME records cannot. Alias records to AWS resources are free; CNAME records count as standard Route 53 queries.

---

**Q3:** You create a private hosted zone for `brewbase.internal` and associate it with VPC-A. You then peer VPC-A with VPC-B. Can instances in VPC-B resolve `db.brewbase.internal`?

**A3:** No, not automatically. VPC peering does not extend private hosted zone associations. You must explicitly associate the `brewbase.internal` private hosted zone with VPC-B using `aws route53 associate-vpc-with-hosted-zone`. After association, instances in VPC-B can resolve the private zone records.

---

**Q4:** What two Route 53 Resolver endpoint types are needed for hybrid DNS (AWS ↔ on-premises)?

**A4:** Inbound endpoints (allow on-premises DNS servers to query Route 53 private zones by forwarding queries to the endpoint's private IPs in the VPC) and outbound endpoints (allow VPC resolver to forward queries for specific domains to on-premises DNS servers). Both are ENIs in private subnets. The outbound endpoint requires a Resolver Rule specifying which domain to forward and to which IP.

---

**Q5:** Why can you not create a CNAME record for the zone apex `brewbase.internal`?

**A5:** RFC 1912 (and standard DNS implementations) prohibit CNAME records at the zone apex because other record types (NS, SOA) must exist there, and DNS requires that no other records coexist with a CNAME. `brewbase.internal` must have NS and SOA records, so a CNAME is not allowed. Use Route 53 Alias records instead — they behave like CNAME but are resolved by Route 53 before the response is sent, making them safe at the zone apex.

---

**Q6:** An RDS Multi-AZ instance fails over. How long does it take for the DNS name to point to the new primary?

**A6:** Typically 60–120 seconds. During Multi-AZ failover, AWS promotes the standby and updates the CNAME in Route 53 to point to the new primary endpoint. Applications that use the DNS endpoint name (not a hardcoded IP) will reconnect within the DNS TTL plus the failover time. For fastest recovery, use a TTL of 60 seconds and implement application-level retry logic with exponential backoff.

---

**Q7:** You want `api.brewbase.internal` to resolve to the ALB's current IP from inside the VPC. Which record type should you use?

**A7:** An Alias record pointing to the ALB's DNS name. Alias records resolve to the ALB's current IPs (which change as the ALB scales). Using an A record with a hardcoded IP would break when the ALB's IP changes. Using a CNAME would work but incurs an extra DNS lookup. An Alias record is the best practice: it resolves in a single query, is free, and always returns the current IPs.

---

**Q8:** A record for `db.brewbase.internal` has TTL 300. The database IP changes due to failover. How long can clients cache the stale IP?

**A8:** Up to 300 seconds (5 minutes). DNS clients cache responses for the duration of the TTL. After failover, clients that cached the old IP before the change continue using it for up to 5 minutes, causing connection failures until the TTL expires and they re-query. For database endpoints, use TTL 60 or lower. Route 53 health checks combined with TTL 60 can reduce the visible outage window to under 2 minutes.
