# C17-L10 — DNS with Route 53: private hosted zones and resolver: Practical Assignment Solution

## Step 1: Create the `brewbase.internal` private hosted zone

```bash
HOSTED_ZONE_ID=$(aws route53 create-hosted-zone \
  --name brewbase.internal \
  --caller-reference "brewbase-internal-$(date +%s)" \
  --hosted-zone-config PrivateZone=true,Comment="Brewbase internal service discovery" \
  --vpc VPCRegion=ap-south-1,VPCId=$VPC_ID \
  --query 'HostedZone.Id' --output text)
# Strip the /hostedzone/ prefix
HOSTED_ZONE_ID=$(echo $HOSTED_ZONE_ID | sed 's|/hostedzone/||')
echo "Hosted Zone ID: $HOSTED_ZONE_ID"
```

## Step 2: Create A and CNAME records

```bash
# A record: db.brewbase.internal → 10.0.21.5
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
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
      }
    ]
  }'
echo "Records created"

# Verify record creation
aws route53 list-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --query 'ResourceRecordSets[*].{Name:Name,Type:Type,Value:ResourceRecords[0].Value}'
```

## Step 3: Verify resolution from inside the VPC

```bash
# Connect to the private subnet instance via SSM
aws ssm start-session --target $INSTANCE_ID --profile brewbase-lab
```

Inside the session:
```bash
# Test A record resolution
nslookup db.brewbase.internal
# Expected output:
# Server: 10.0.0.2         (the VPC resolver)
# Address: 10.0.0.2#53
# Non-authoritative answer:
# Name:    db.brewbase.internal
# Address: 10.0.21.5

# Test CNAME record resolution (will fail to resolve the final IP — placeholder RDS endpoint)
nslookup rds.brewbase.internal
# Expected: returns the CNAME chain to brewbase-db.example.ap-south-1.rds.amazonaws.com

# Confirm resolver is at VPC+2 address
cat /etc/resolv.conf
# Expected: nameserver 10.0.0.2
exit
```

## Step 4: Confirm records do NOT resolve from outside the VPC

```bash
# From your local machine (not inside the VPC):
nslookup db.brewbase.internal
# Expected: NXDOMAIN or timeout — the private hosted zone is not visible on the public internet

# Alternative: use dig
dig db.brewbase.internal
# Expected: SERVFAIL or NXDOMAIN — the .internal TLD is not publicly routable
```

The key insight: Route 53 private hosted zones are served only by the VPC resolver (`10.0.0.2`). DNS resolvers on the public internet have no way to query your private zone, so the records are invisible outside the VPC.

## Step 5 (optional): Create an Alias record for an ALB

```bash
# If you have an ALB (from later labs), create an alias record
# Replace alb-dns-name and hosted-zone-id with your ALB's values
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Changes":[{
      "Action":"CREATE",
      "ResourceRecordSet":{
        "Name":"api.brewbase.internal",
        "Type":"A",
        "AliasTarget":{
          "HostedZoneId":"Z1UJRXOUMOOFQ8",
          "DNSName":"brewbase-alb-1234567890.ap-south-1.elb.amazonaws.com",
          "EvaluateTargetHealth":true
        }
      }
    }]
  }'
# Note: Z1UJRXOUMOOFQ8 is the hosted zone ID for AP-SOUTH-1 ALBs (varies by region)
```

## Cleanup

```bash
# Delete the records first
aws route53 change-resource-record-sets \
  --hosted-zone-id $HOSTED_ZONE_ID \
  --change-batch '{
    "Changes":[
      {"Action":"DELETE","ResourceRecordSet":{"Name":"db.brewbase.internal","Type":"A","TTL":60,"ResourceRecords":[{"Value":"10.0.21.5"}]}},
      {"Action":"DELETE","ResourceRecordSet":{"Name":"rds.brewbase.internal","Type":"CNAME","TTL":60,"ResourceRecords":[{"Value":"brewbase-db.example.ap-south-1.rds.amazonaws.com"}]}}
    ]
  }'

# Delete the hosted zone (must be empty of non-default records first)
aws route53 delete-hosted-zone --id $HOSTED_ZONE_ID
```
