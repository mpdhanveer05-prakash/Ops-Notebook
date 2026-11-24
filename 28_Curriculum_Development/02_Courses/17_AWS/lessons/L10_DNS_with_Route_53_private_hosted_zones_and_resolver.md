---
id: C17-L10
title: "Troubleshooting: the private subnet that cannot talk"
course: C17
module: C17-M2
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

DNS is the backbone of service discovery in AWS. Every resource that moves (autoscaling EC2 instances, RDS failover, ALB IP changes) uses DNS names rather than fixed IPs so that clients do not need to track changing addresses. Route 53 provides public hosted zones (internet-facing DNS), private hosted zones (internal DNS within a VPC), and a Resolver (for hybrid connectivity between AWS and on-premises DNS). Brewbase uses private hosted zones to give database endpoints, internal services, and ECS task IPs stable DNS names, and uses resolver rules to forward queries for the on-premises `brewbase.internal` domain to the on-premises DNS servers.

## 2. Prerequisites

- Completed C17-L06 (VPC fundamentals — DNS hostnames and DNS support must be enabled)
- Basic understanding of DNS records (A, CNAME, alias)

## 3. Learning objectives

- Create a Route 53 private hosted zone and associate it with a VPC
- Create A, CNAME, and alias records for Brewbase services
- Explain the difference between Route 53 Resolver inbound and outbound endpoints
- Configure a resolver rule to forward a domain to on-premises DNS

## 4. Conceptual explanation

### Route 53 Hosted Zones

A hosted zone is a container for DNS records. A **public** hosted zone is authoritative for a domain on the internet (`brewbase.io`). A **private** hosted zone is authoritative only within associated VPCs — no external DNS resolver can query it.

Brewbase private hosted zone: `brewbase.internal` (not a real TLD — only resolvable within the VPC).

**Common records:**
| Record | Use | Example |
|---|---|---|
| A | IP address | `api.brewbase.internal → 10.0.21.5` |
| CNAME | Alias to another hostname | `db.brewbase.internal → brewbase-db.xxxxxxx.ap-south-1.rds.amazonaws.com` |
| Alias | AWS-aware CNAME (no TTL, free) | `app.brewbase.internal → ALB DNS name` |

### Route 53 Resolver

The Route 53 Resolver runs at the VPC DNS address (the second IP in the VPC CIDR, e.g. `10.0.0.2`). By default, it resolves `amazonaws.com` and `brewbase.internal` names. For hybrid connectivity:

- **Inbound endpoint**: Allows on-premises DNS resolvers to forward queries to Route 53. Assign ENIs in private subnets; on-premises servers send queries to these IPs.
- **Outbound endpoint**: Allows the VPC Resolver to forward queries for specific domains (e.g. `corp.brewbase.internal`) to on-premises DNS servers. Route 53 Resolver rules define which domain is forwarded and to which on-premises DNS server IP.

### Key terms

| Term | Definition |
|---|---|
| Public hosted zone | A Route 53 container for DNS records that are authoritative on the public internet |
| Private hosted zone | A Route 53 container for DNS records visible only within associated VPCs |
| Alias record | An AWS-specific DNS record type that resolves to an AWS resource (ALB, CloudFront, S3) without an additional DNS lookup; free for Route 53 resources |
| Route 53 Resolver | The DNS resolver built into every VPC, available at the VPC+2 IP address; handles all DNS queries from VPC resources |
| Inbound endpoint | Resolver ENIs in a VPC that accept DNS queries from outside (e.g. on-premises servers) |
| Outbound endpoint | Resolver ENIs in a VPC that forward DNS queries for specific domains to external resolvers (e.g. on-premises DNS) |
| Resolver rule | A Route 53 Resolver configuration that specifies a domain to forward and the target DNS server IPs |
| Split-horizon DNS | A configuration where the same domain name resolves differently inside and outside a VPC (private zone returns private IP, public zone returns public IP) |

## 5. Architecture and working principles

```mermaid
%% C17-D04 — Brewbase VPC topology (reference — see L06)
flowchart LR
    EC2["EC2/ECS\nApp Instance"] -->|"DNS query\ndb.brewbase.internal"| Resolver["Route 53 Resolver\n10.0.0.2"]
    Resolver -->|"Private hosted zone\nbrewbase.internal"| PHZ["Private Hosted Zone\ndb → RDS endpoint\napi → ALB alias"]
    Resolver -->|"Forward rule\ncorp.brewbase.internal"| OB_EP["Outbound Endpoint"]
    OB_EP -->|"UDP/TCP 53"| OnPrem["On-premises\nDNS server"]
    OnPrem_Query["On-premises\nHost"] -->|"Query AWS services\napi.brewbase.internal"| IB_EP["Inbound Endpoint"]
    IB_EP -->|"Resolves via\nprivate hosted zone"| Resolver
```

## 6. Real-world engineering examples

**RDS failover with DNS**: Brewbase's PostgreSQL RDS Multi-AZ instance fails over from AZ-a to AZ-b. The RDS endpoint DNS name (`brewbase-db.xxxxxxx.ap-south-1.rds.amazonaws.com`) is updated to point to the new primary within 60 seconds. Because the application uses the DNS name (not the IP), it reconnects automatically after a brief interruption. If the app had used a hardcoded IP, it would have needed a code change to update the connection string.

**Split-horizon DNS for the orders API**: `api.brewbase.io` resolves to the ALB's public IP from the internet (for public customers). Inside the VPC, `api.brewbase.internal` resolves to the ALB's internal IP (or directly to the ECS task IPs for internal services). This reduces latency and prevents internal traffic from leaving the VPC.

## 7. Technical demonstration

```bash
# Create a private hosted zone for brewbase.internal
HOSTED_ZONE_ID=$(aws route53 create-hosted-zone \
  --name brewbase.internal \
  --caller-reference $(date +%s) \
  --hosted-zone-config PrivateZone=true,Comment="Brewbase internal DNS" \
  --vpc VPCRegion=ap-south-1,VPCId=$VPC_ID \
  --query 'HostedZone.Id' --output text)
echo "Hosted Zone: $HOSTED_ZONE_ID"

# Create an A record for the database
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Changes":[{
      "Action":"CREATE",
      "ResourceRecordSet":{
        "Name":"db.brewbase.internal",
        "Type":"A",
        "TTL":60,
        "ResourceRecords":[{"Value":"10.0.21.5"}]
      }
    }]
  }'

# Create a CNAME record pointing to the RDS endpoint
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Changes":[{
      "Action":"CREATE",
      "ResourceRecordSet":{
        "Name":"rds.brewbase.internal",
        "Type":"CNAME",
        "TTL":60,
        "ResourceRecords":[{"Value":"brewbase-db.xxxxxxx.ap-south-1.rds.amazonaws.com"}]
      }
    }]
  }'

# Verify from an instance inside the VPC
# nslookup db.brewbase.internal   # should return 10.0.21.5
# nslookup rds.brewbase.internal  # should return the RDS endpoint, then its private IP

# Create outbound resolver endpoints for forwarding corp.brewbase.internal to on-premises
aws route53resolver create-resolver-endpoint \
  --creator-request-id $(date +%s) \
  --security-group-ids $SG_EP \
  --direction OUTBOUND \
  --ip-addresses SubnetId=$PRIV_A,Ip=10.0.11.100 SubnetId=$PRIV_B,Ip=10.0.12.100 \
  --name brewbase-outbound-resolver
```

## 8. Hands-on lab

See [LAB10 — Route 53 private zone for Brewbase service discovery](../labs/LAB10_Route_53_private_zone_for_Brewbase_service_discovery/README.md) for the full instructions.

Lab summary:
- Create the `brewbase.internal` private hosted zone and associate it with the Brewbase VPC
- Create A, CNAME, and alias records for database and API endpoints
- Verify DNS resolution from a private subnet instance using `nslookup` and `dig`
- Confirm that the records are NOT resolvable from outside the VPC (private zone isolation)

## 9. Common mistakes and troubleshooting
- **DNS support and DNS hostnames not enabled on the VPC**: Route 53 private hosted zones only work in VPCs with both DNS support (`enableDnsSupport`) and DNS hostnames (`enableDnsHostnames`) enabled. If either is disabled, resources cannot resolve hostnames at all, let alone private hosted zone records.
- **Not associating the private hosted zone with peered VPCs**: A private hosted zone is associated with one or more VPCs at creation. If you later add VPC peering, the private hosted zone must be explicitly associated with the peered VPC — it does not automatically extend.
- **Using CNAME at the zone apex**: DNS does not allow CNAME records at the zone apex (e.g. `brewbase.internal` itself). Use Route 53 Alias records for zone apex resources. Alias records resolve to AWS resource DNS names and have no additional charge.
- **Assuming on-premises DNS can query private hosted zones without inbound endpoints**: Route 53 private hosted zones are only accessible to VPC resolver queries. On-premises DNS servers cannot query them unless you create Resolver Inbound Endpoints and direct on-premises queries to the endpoint IPs.
- **Creating overlapping private hosted zones without understanding zone precedence**: If you have both a public and private hosted zone for `brewbase.io`, queries from within the VPC go to the private zone first. This is split-horizon DNS — useful, but can cause confusion if records in the two zones diverge unexpectedly.

## 10. Best practices

- **Use private hosted zones for all internal service discovery**: Never hardcode IP addresses in application configuration. Always use DNS names — when resources move or fail over, the DNS name follows without a code change.
- **Use alias records for ALBs, CloudFront, and S3**: Alias records resolve to the current IP of the target resource (which changes over time), have no extra charge, and support the zone apex. CNAME records cannot be used at the apex and have an extra resolution step.
- **Set short TTLs for records that change**: For RDS endpoints and ALB IPs, use TTL 60 or lower. Long TTLs cause clients to cache stale IPs during failover events, extending the outage window.
- **Associate private zones with all VPCs that need them**: When adding new VPCs (dev, staging), associate the shared `brewbase.internal` zone with each VPC. Use Route 53 console or CLI to add the VPC association.
- **Document the internal DNS naming convention**: Establish a convention (`service-name.environment.brewbase.internal`) and document it. Without a convention, teams create inconsistent names and internal service discovery becomes hard to audit.

## 11. Knowledge check

1. **What is the DNS resolver address for a VPC with CIDR `10.0.0.0/16`?**

<details><summary>Answer</summary>
`10.0.0.2` — the VPC CIDR base address plus 2. For `10.0.0.0/16`, the resolver is at `10.0.0.2`. For `172.31.0.0/16`, it would be `172.31.0.2`. This is always the second IP in the VPC CIDR block. All DNS queries from VPC resources go to this address by default.
</details>

2. **What is the difference between a Route 53 Alias record and a CNAME?**

<details><summary>Answer</summary>
Alias records are AWS-specific: they resolve directly to the IP address of the target resource (ALB, CloudFront distribution, S3 bucket) in a single lookup. CNAME records point to another hostname, requiring an additional DNS lookup. Alias records can be used at the zone apex (`brewbase.internal`), CNAME records cannot. Alias records to AWS resources are free; CNAME records count as standard Route 53 queries.
</details>

3. **You create a private hosted zone for `brewbase.internal` and associate it with VPC-A. You then peer VPC-A with VPC-B. Can instances in VPC-B resolve `db.brewbase.internal`?**

<details><summary>Answer</summary>
No, not automatically. VPC peering does not extend private hosted zone associations. You must explicitly associate the `brewbase.internal` private hosted zone with VPC-B using `aws route53 associate-vpc-with-hosted-zone`. After association, instances in VPC-B can resolve the private zone records.
</details>

4. **What two Route 53 Resolver endpoint types are needed for hybrid DNS (AWS ↔ on-premises)?**

<details><summary>Answer</summary>
Inbound endpoints (allow on-premises DNS servers to query Route 53 private zones by forwarding queries to the endpoint's private IPs in the VPC) and outbound endpoints (allow VPC resolver to forward queries for specific domains to on-premises DNS servers). Both are ENIs in private subnets. The outbound endpoint requires a Resolver Rule specifying which domain to forward and to which IP.
</details>

5. **Why can you not create a CNAME record for the zone apex `brewbase.internal`?**

<details><summary>Answer</summary>
RFC 1912 (and standard DNS implementations) prohibit CNAME records at the zone apex because other record types (NS, SOA) must exist there, and DNS requires that no other records coexist with a CNAME. `brewbase.internal` must have NS and SOA records, so a CNAME is not allowed. Use Route 53 Alias records instead — they behave like CNAME but are resolved by Route 53 before the response is sent, making them safe at the zone apex.
</details>

6. **An RDS Multi-AZ instance fails over. How long does it take for the DNS name to point to the new primary?**

<details><summary>Answer</summary>
Typically 60–120 seconds. During Multi-AZ failover, AWS promotes the standby and updates the CNAME in Route 53 to point to the new primary endpoint. Applications that use the DNS endpoint name (not a hardcoded IP) will reconnect within the DNS TTL plus the failover time. For fastest recovery, use a TTL of 60 seconds and implement application-level retry logic with exponential backoff.
</details>

7. **You want `api.brewbase.internal` to resolve to the ALB's current IP from inside the VPC. Which record type should you use?**

<details><summary>Answer</summary>
An Alias record pointing to the ALB's DNS name. Alias records resolve to the ALB's current IPs (which change as the ALB scales). Using an A record with a hardcoded IP would break when the ALB's IP changes. Using a CNAME would work but incurs an extra DNS lookup. An Alias record is the best practice: it resolves in a single query, is free, and always returns the current IPs.
</details>

8. **A record for `db.brewbase.internal` has TTL 300. The database IP changes due to failover. How long can clients cache the stale IP?**

<details><summary>Answer</summary>
Up to 300 seconds (5 minutes). DNS clients cache responses for the duration of the TTL. After failover, clients that cached the old IP before the change continue using it for up to 5 minutes, causing connection failures until the TTL expires and they re-query. For database endpoints, use TTL 60 or lower. Route 53 health checks combined with TTL 60 can reduce the visible outage window to under 2 minutes.
</details>

## 12. Practical assignment

1. Create the `brewbase.internal` private hosted zone and associate it with your Brewbase VPC
2. Create an A record `db.brewbase.internal` pointing to `10.0.21.5` (the data subnet gateway IP as a placeholder)
3. Create a CNAME record `rds.brewbase.internal` pointing to the placeholder RDS endpoint `brewbase-db.example.ap-south-1.rds.amazonaws.com`
4. From a private subnet instance via SSM, run `nslookup db.brewbase.internal` and confirm it returns `10.0.21.5`
5. Confirm the record does NOT resolve from outside the VPC (from your laptop, `nslookup db.brewbase.internal` should fail or return an NXDOMAIN error)

## 13. Lesson summary

- Route 53 private hosted zones provide internal DNS visible only within associated VPCs; use them for all internal service discovery
- DNS support and DNS hostnames must both be enabled on a VPC for private zones to work; the VPC resolver listens at VPC-CIDR+2
- Alias records are the right choice for AWS resources (ALB, CloudFront, S3); they resolve in one lookup, are free, and support the zone apex
- Private hosted zones do not automatically extend across VPC peering — each peered VPC must be explicitly associated
- Route 53 Resolver inbound endpoints allow on-premises to query private zones; outbound endpoints forward specific domains to on-premises DNS

## 14. Further learning

- [Route 53 Private Hosted Zones](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zones-private.html) — Creating, associating, and managing private hosted zones
- [Route 53 Resolver](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver.html) — Inbound endpoints, outbound endpoints, and resolver rules for hybrid DNS
- [Alias vs CNAME](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resource-record-sets-choosing-alias-non-alias.html) — When to use each, pricing differences, and zone apex behavior
- [DNS with Amazon VPC Peering](https://aws.amazon.com/premiumsupport/knowledge-center/route53-resolve-with-inbound-endpoint/) — Enabling private zone resolution across peered VPCs and accounts
