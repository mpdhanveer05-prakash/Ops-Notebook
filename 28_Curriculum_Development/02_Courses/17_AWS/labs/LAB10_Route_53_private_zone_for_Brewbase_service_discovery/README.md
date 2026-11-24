# LAB10 — Route 53 private zone for Brewbase service discovery

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-free  
**Estimated cost:** No charge: Route 53 private hosted zones are $0.50/month (after 25 zones; first 25 are $0.50 each), plus $0.40/million queries. At lab scale the total cost is under $0.01.  
**Estimated time:** ~50 minutes  

## Objective

Create the `brewbase.internal` private hosted zone, add A, CNAME, and alias records for Brewbase services, verify DNS resolution from a private subnet instance via SSM, and confirm that the records are not resolvable from outside the VPC.

## Prerequisites

- Brewbase VPC from LAB06 (VPC ID, `$INSTANCE_ID` from LAB06, `brewbase-instance-profile`)
- DNS support and DNS hostnames enabled on the VPC (done in LAB06)
- `brewbase-lab` CLI profile

## Steps

### Part A: Create the private hosted zone

1. Create the `brewbase.internal` private hosted zone associated with the Brewbase VPC:
```bash
HOSTED_ZONE_ID=$(aws route53 create-hosted-zone \
  --name brewbase.internal \
  --caller-reference "brewbase-lab10-$(date +%s)" \
  --hosted-zone-config PrivateZone=true,Comment="Brewbase internal service discovery" \
  --vpc VPCRegion=ap-south-1,VPCId=$VPC_ID \
  --query 'HostedZone.Id' --output text)
HOSTED_ZONE_ID=$(echo $HOSTED_ZONE_ID | sed 's|/hostedzone/||')
echo "Hosted Zone ID: $HOSTED_ZONE_ID"
```

2. List the zone to confirm it was created:
```bash
aws route53 get-hosted-zone --id $HOSTED_ZONE_ID \
  --query 'HostedZone.{Name:Name,Private:Config.PrivateZone,VPCs:VPCs}' --output json
# Confirm: "Private": true and your VPC ID in VPCs array
```

### Part B: Create DNS records

3. Create an A record for the database tier (`db.brewbase.internal → 10.0.21.5`):
```bash
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Comment": "Lab10 records",
    "Changes":[
      {
        "Action":"CREATE",
        "ResourceRecordSet":{
          "Name":"db.brewbase.internal",
          "Type":"A",
          "TTL":60,
          "ResourceRecords":[{"Value":"10.0.21.5"}]
        }
      },
      {
        "Action":"CREATE",
        "ResourceRecordSet":{
          "Name":"rds.brewbase.internal",
          "Type":"CNAME",
          "TTL":60,
          "ResourceRecords":[{"Value":"brewbase-db.example.ap-south-1.rds.amazonaws.com"}]
        }
      },
      {
        "Action":"CREATE",
        "ResourceRecordSet":{
          "Name":"orders-api.brewbase.internal",
          "Type":"A",
          "TTL":60,
          "ResourceRecords":[{"Value":"10.0.11.100"}]
        }
      }
    ]
  }'
```

4. List all records in the hosted zone:
```bash
aws route53 list-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --query 'ResourceRecordSets[*].{Name:Name,Type:Type}' --output table
# Expected: NS, SOA (default), plus your 3 new records
```

### Part C: Verify DNS resolution from inside the VPC

5. Connect to the private subnet instance via SSM:
```bash
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

6. Inside the session, test name resolution:
```bash
# Install dig if not available
which dig || sudo dnf install -y bind-utils

# Test A record
nslookup db.brewbase.internal
# Expected: Address: 10.0.21.5

# Test CNAME record (follows CNAME to the placeholder value)
nslookup rds.brewbase.internal
# Expected: canonical name = brewbase-db.example.ap-south-1.rds.amazonaws.com

# Test orders API record
dig orders-api.brewbase.internal +short
# Expected: 10.0.11.100

# Confirm resolver address
cat /etc/resolv.conf | grep nameserver
# Expected: nameserver 10.0.0.2 (VPC resolver = VPC CIDR + 2)

# Test that an external domain still resolves (via VPC resolver → internet)
nslookup aws.amazon.com | head -5
exit
```

### Part D: Verify private zone isolation

7. From your local machine (outside the VPC), confirm the records are not resolvable:
```bash
nslookup db.brewbase.internal
# Expected: Can't find db.brewbase.internal: No answer (NXDOMAIN) or timeout
# The .internal TLD has no public delegation; private zone records are invisible outside the VPC
```

8. Document the resolution path: draw or describe what happens when `db.brewbase.internal` is queried:
   - EC2 → VPC Resolver (10.0.0.2) → Route 53 Private Zone for `brewbase.internal` → returns `10.0.21.5`
   - Each step and why the external internet cannot reach the private zone

## Validation

Success criteria:
- `nslookup db.brewbase.internal` from inside the VPC returns `10.0.21.5`
- `nslookup rds.brewbase.internal` returns the CNAME chain
- DNS resolver used is `10.0.0.2` (VPC resolver)
- Records are NOT resolvable from outside the VPC (`nslookup` from your laptop fails)
- Hosted zone has `PrivateZone: true` in the console

## Cleanup

```bash
# Delete all records (NS and SOA cannot be deleted manually)
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Changes":[
      {"Action":"DELETE","ResourceRecordSet":{"Name":"db.brewbase.internal","Type":"A","TTL":60,"ResourceRecords":[{"Value":"10.0.21.5"}]}},
      {"Action":"DELETE","ResourceRecordSet":{"Name":"rds.brewbase.internal","Type":"CNAME","TTL":60,"ResourceRecords":[{"Value":"brewbase-db.example.ap-south-1.rds.amazonaws.com"}]}},
      {"Action":"DELETE","ResourceRecordSet":{"Name":"orders-api.brewbase.internal","Type":"A","TTL":60,"ResourceRecords":[{"Value":"10.0.11.100"}]}}
    ]
  }'

# Delete the hosted zone
aws route53 delete-hosted-zone --id $HOSTED_ZONE_ID
```

## Stretch goals (optional)

1. Associate the private hosted zone with a second VPC (from LAB09, the staging VPC). Verify that `db.brewbase.internal` resolves from an instance in the staging VPC.
2. Create a Route 53 health check for `10.0.21.5` and configure the A record to have `Failover` routing: primary points to `10.0.21.5`, secondary to `10.0.21.6` (placeholder). Observe what happens to the DNS record when the health check fails.
3. Research the Route 53 Resolver pricing and calculate the monthly cost for 10 million DNS queries from VPC resources, 2 inbound endpoints (2 AZs), and 2 outbound endpoints.
