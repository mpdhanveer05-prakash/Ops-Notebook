# L26 Practical Assignment — Solution

**C17-L26 — VPN and Direct Connect**

---

## Task 1: Create CGW, VGW, and VPN connection

```bash
# Create Customer Gateway (represents the on-premises router)
CGW_ID=$(aws ec2 create-customer-gateway \
  --type ipsec.1 \
  --bgp-asn 65000 \
  --public-ip 203.0.113.10 \
  --query 'CustomerGateway.CustomerGatewayId' --output text \
  --profile brewbase-lab)

# Create Virtual Private Gateway
VGW_ID=$(aws ec2 create-vpn-gateway \
  --type ipsec.1 \
  --query 'VpnGateway.VpnGatewayId' --output text \
  --profile brewbase-lab)

# Attach VGW to VPC
aws ec2 attach-vpn-gateway \
  --vpn-gateway-id $VGW_ID --vpc-id $VPC_ID \
  --profile brewbase-lab

# Create VPN connection with BGP (dynamic routing)
VPN_ID=$(aws ec2 create-vpn-connection \
  --type ipsec.1 \
  --customer-gateway-id $CGW_ID \
  --vpn-gateway-id $VGW_ID \
  --options StaticRoutesOnly=false \
  --query 'VpnConnection.VpnConnectionId' --output text \
  --profile brewbase-lab)

echo "VPN ID: $VPN_ID"
```

---

## Task 2: Enable BGP route propagation

```bash
aws ec2 enable-vgw-route-propagation \
  --route-table-id $PRIVATE_RT_ID \
  --gateway-id $VGW_ID \
  --profile brewbase-lab

# Verify: once the VPN is UP and BGP is established, on-premises routes appear
aws ec2 describe-route-tables \
  --route-table-ids $PRIVATE_RT_ID \
  --query 'RouteTables[0].Routes[?Origin==`EnableVgwRoutePropagation`]' \
  --profile brewbase-lab
# Expected: routes like 10.0.0.0/8 with GatewayId: vgw-xxx, Origin: EnableVgwRoutePropagation
```

---

## Task 3: Download CGW configuration and identify tunnel details

```bash
# Download the configuration
aws ec2 describe-vpn-connections \
  --vpn-connection-ids $VPN_ID \
  --query 'VpnConnections[0].CustomerGatewayConfiguration' \
  --output text \
  --profile brewbase-lab > vpn-config.xml

# Extract tunnel 1 outside IP (the AWS endpoint)
grep -A2 'ipsec_tunnel.*id="1"' vpn-config.xml | grep 'vpn_gateway'
# Expected: <vpn_gateway><tunnel_outside_address><ip_address>52.x.x.x</ip_address>...</vpn_gateway>

# The file contains two <ipsec_tunnel> blocks, one per tunnel:
# - Tunnel 1 outside IP (AWS endpoint in AZ1)
# - Tunnel 2 outside IP (AWS endpoint in AZ2)
# - Pre-shared key for each tunnel
# Configure both tunnels on the on-premises router
```

---

## Task 4: Cost calculation

**Site-to-Site VPN for 500 GB/day**:
- VPN connection: $0.05/hr × 720 hr = $36/month
- Data transfer out: 500 GB × 30 days × $0.09/GB = $1,350/month
- **Total VPN: $1,386/month**

**Direct Connect 1G hosted connection + 500 GB/day**:
- Port hour: $0.30/hr × 720 hr = $216/month
- Data transfer out: 500 GB × 30 days × $0.02/GB = $300/month
- Cross-connect at DX location: ~$50–100/month (colo fee, one-time setup + monthly)
- **Total DX: ~$566–$616/month**

**Monthly saving with DX: ~$770–$820/month**

**Break-even** (DX setup cost / monthly saving):
- Assuming $1,000 one-time setup cost (cross-connect + router config): $1,000 / $795 ≈ **1.3 months**
