# LAB26 — Configure a Site-to-Site VPN for Brewbase

**Course:** C17 AWS Cloud Engineering  
**Tier:** cloud-paid  
**Estimated cost:** VPN connection: $0.05/hr × 2hr = $0.10. VGW: free while attached. Total ≈ $0.10.  
**Estimated time:** ~75 minutes  

## Objective

Create a Customer Gateway, Virtual Private Gateway, and Site-to-Site VPN connection. Enable BGP route propagation on the VPC's private route table. Download and inspect the CGW configuration to identify both tunnel endpoints and pre-shared keys.

## Prerequisites

- VPC from LAB06 (`$VPC_ID`, `$PRIVATE_RT_ID`)
- `brewbase-lab` CLI profile
- Note: the lab does not complete an actual VPN connection (we have no on-premises router), but students configure the AWS side and understand the configuration

## Steps

### Part A: Create the VPN components

1. Create the Customer Gateway:
```bash
CGW_ID=$(aws ec2 create-customer-gateway \
  --type ipsec.1 --bgp-asn 65000 --public-ip 203.0.113.10 \
  --tag-specifications 'ResourceType=customer-gateway,Tags=[{Key=Name,Value=brewbase-onprem}]' \
  --query 'CustomerGateway.CustomerGatewayId' --output text \
  --profile brewbase-lab)
echo "CGW: $CGW_ID"
```

2. Create and attach the VGW:
```bash
VGW_ID=$(aws ec2 create-vpn-gateway \
  --type ipsec.1 \
  --tag-specifications 'ResourceType=vpn-gateway,Tags=[{Key=Name,Value=brewbase-vgw}]' \
  --query 'VpnGateway.VpnGatewayId' --output text \
  --profile brewbase-lab)

aws ec2 attach-vpn-gateway --vpn-gateway-id $VGW_ID --vpc-id $VPC_ID --profile brewbase-lab
echo "VGW attached: $VGW_ID"
```

3. Create the VPN connection:
```bash
VPN_ID=$(aws ec2 create-vpn-connection \
  --type ipsec.1 \
  --customer-gateway-id $CGW_ID \
  --vpn-gateway-id $VGW_ID \
  --options StaticRoutesOnly=false \
  --query 'VpnConnection.VpnConnectionId' --output text \
  --profile brewbase-lab)
echo "VPN: $VPN_ID"
```

4. Enable route propagation:
```bash
aws ec2 enable-vgw-route-propagation \
  --route-table-id $PRIVATE_RT_ID \
  --gateway-id $VGW_ID \
  --profile brewbase-lab
echo "Route propagation enabled"
```

### Part B: Inspect the configuration

5. Download the CGW configuration:
```bash
aws ec2 describe-vpn-connections \
  --vpn-connection-ids $VPN_ID \
  --query 'VpnConnections[0].CustomerGatewayConfiguration' \
  --output text --profile brewbase-lab > vpn-config.xml

echo "Tunnel 1 outside IP:"
grep -o '<ip_address>[^<]*</ip_address>' vpn-config.xml | head -1

echo "Number of tunnels in configuration:"
grep -c 'ipsec_tunnel' vpn-config.xml
# Expected: 2 tunnels
```

6. Check the VPN tunnel status (will show DOWN since no on-premises router is configured):
```bash
aws ec2 describe-vpn-connections \
  --vpn-connection-ids $VPN_ID \
  --query 'VpnConnections[0].VgwTelemetry[*].{Status:Status,IP:OutsideIpAddress}' \
  --profile brewbase-lab
# Expected: Status: DOWN (no peer), two entries (two tunnels)
```

## Validation

Success criteria:
- VGW `brewbase-vgw` is attached to the VPC (state: attached)
- VPN connection `$VPN_ID` exists (state: pending or available)
- `vpn-config.xml` contains two `ipsec_tunnel` sections with different outside IP addresses
- Route propagation is enabled on the private route table

## Cleanup

```bash
aws ec2 delete-vpn-connection --vpn-connection-id $VPN_ID --profile brewbase-lab
sleep 30
aws ec2 detach-vpn-gateway --vpn-gateway-id $VGW_ID --vpc-id $VPC_ID --profile brewbase-lab
sleep 30
aws ec2 delete-vpn-gateway --vpn-gateway-id $VGW_ID --profile brewbase-lab
aws ec2 delete-customer-gateway --customer-gateway-id $CGW_ID --profile brewbase-lab
rm -f vpn-config.xml
echo "Cleanup complete"
```
