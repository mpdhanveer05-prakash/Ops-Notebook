---
id: C04-L24
title: "How a cloud network is built from the pieces you know"
course: C04
module: C04-M8
type: mixed
level: intermediate
duration: 150
lab_id: C04-LAB24
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# How a cloud network is built from the pieces you know

## 1. Lesson introduction

The Brewbase team is migrating from a single rented server to a cloud environment. The cloud console shows concepts like VPCs, subnets, route tables, security groups, NAT gateways and internet gateways. The infrastructure engineer stares at the screen. She has studied networking — she knows IP addressing, routing, NAT, firewalls and security. But the cloud has its own vocabulary, and it is not obvious how these new terms map to what she already understands.

This lesson is a translation guide. Every component in a cloud virtual network is a software implementation of a networking concept you have already studied in this course. A VPC is an isolated IP address space. A subnet is a CIDR block with a route table. A security group is a stateful per-interface firewall. A NAT gateway does source NAT. An internet gateway is a router with a default route.

You will not deploy anything to a real cloud provider here — the cloud-specific implementation lessons live in C16-C19. You will instead build a **laptop model** of a cloud VPC using Linux network namespaces, and understand why the cloud worked the way it did.

## 2. Prerequisites

- **C04-L09 NAT, port forwarding and connection tracking:** source NAT and masquerade.
- **C04-L10 Firewalls and packet filtering:** stateful filtering and default-deny policies.
- **C04-L12 DNS from resolver to authoritative server:** split-horizon DNS and private zones.
- **C04-L07 Routing and the path a packet takes:** route tables and longest-prefix match.
- **C04-L05 Designing an address plan with VLSM:** address planning and non-overlapping ranges.

## 3. Learning objectives

After this lesson you will be able to:

1. **Map** VPC, subnet, route table, internet gateway, NAT gateway, elastic IP and security group to routing, NAT and firewall concepts you already know.
2. **Distinguish** public and private subnets as a routing decision, not an intrinsic property.
3. **Compare** stateful security groups with stateless network ACLs and explain when each applies.
4. **Explain** cloud private DNS and flow logs and what each would show during an incident.
5. **Build** a laptop model of a two-zone VPC with public and private subnets using network namespaces.

## 4. Conceptual explanation

### 4.1 Software-defined networking and overlays

In a physical data centre, your network consists of physical switches, routers and cables. In a cloud provider, those physical devices are shared infrastructure. Your VPC is a **software-defined overlay** running on top of the provider's physical network.

When an instance in your VPC sends a packet to another instance, the cloud's hypervisor encapsulates the packet and tunnels it to the destination hypervisor, which decapsulates it. The instances never know they are on shared physical hardware. This is exactly the same concept as the VPNs and WireGuard overlays from C04-L17 — the difference is that the cloud provider manages the tunnel infrastructure.

### 4.2 VPC and VNet — the isolated address space

A **Virtual Private Cloud (VPC)** (AWS, GCP) or **Virtual Network (VNet)** (Azure) is a logically isolated section of the cloud provider's network. You define its CIDR block (e.g., `10.0.0.0/16`). No traffic can enter or leave the VPC unless you explicitly configure it.

Equivalent: an IP address space — the same concept as the `10.0.0.0/16` block you would assign to an office network or a WireGuard tunnel.

**Non-overlapping address space is critical.** If you later need to connect two VPCs or connect the VPC to your office, overlapping CIDRs break peering and VPN connectivity. This is the same VLSM planning problem from C04-L05 — plan at the start, before instances are deployed.

### 4.3 Subnets

A **subnet** in a VPC is a CIDR sub-range of the VPC address space (e.g., `10.0.1.0/24` within a VPC of `10.0.0.0/16`). Each subnet is associated with one availability zone and one route table.

Equivalent: a CIDR subnet with a route table — same as the subnets in your namespace labs.

### 4.4 Public vs private subnets — it's a routing decision

A common misconception: "public" subnets are somehow inherently different from "private" subnets. They are not.

**A subnet is "public" if its route table has a default route (`0.0.0.0/0`) pointing at the internet gateway.** That is the only difference. Remove that route, and the subnet becomes "private."

**A subnet is "private" if its default route points at a NAT gateway** (for outbound-only internet access) or has no default route at all (no internet access).

The instances in a "public" subnet still need a public IP address assigned to their interface before they can receive inbound connections. Having a route to the internet gateway does not automatically expose an instance to inbound traffic — the security group still controls that.

### 4.5 Internet gateway and NAT gateway

**Internet gateway (IGW):** a managed device at the edge of the VPC that handles both inbound and outbound internet traffic. It performs static NAT: mapping an instance's elastic/public IP to its private IP. When a packet arrives from the internet addressed to `203.0.113.5` (the public IP), the IGW rewrites the destination to `10.0.1.20` (the private IP) and routes it into the VPC.

Equivalent: a router with DNAT rules — the same concept as the NAT rules in C04-L09.

**NAT gateway (NGW):** a managed device in the public subnet that performs source NAT for instances in private subnets. When `10.0.2.10` (a private instance) sends a packet to the internet, the NAT gateway rewrites the source to its own elastic IP and forwards the packet. Return traffic is rewritten back and delivered to `10.0.2.10`.

Equivalent: masquerade NAT on a Linux router — the same `nftables` rules from C04-L09.

### 4.6 Route tables

Each subnet has an **associated route table**. When an instance sends a packet, the cloud looks up the destination in the subnet's route table (longest-prefix match) and forwards accordingly.

A typical public-subnet route table:
```
Destination     Target
10.0.0.0/16     local         (stay within the VPC)
0.0.0.0/0       igw-xxxxxxxx  (internet traffic → internet gateway)
```

A typical private-subnet route table:
```
Destination     Target
10.0.0.0/16     local
0.0.0.0/0       nat-xxxxxxxx  (internet traffic → NAT gateway)
```

Equivalent: a Linux routing table with `ip route`. Same longest-prefix match, same `0.0.0.0/0` default route concept.

### 4.7 Security groups vs network ACLs

Cloud providers offer two firewall mechanisms:

**Security groups (stateful, per-interface):**
- Attached to instances (or more precisely, to network interfaces).
- Stateful: if you allow inbound port 3000, return traffic (the response) is automatically allowed, even without an explicit outbound rule.
- Rules specify port, protocol and source/destination (can be another security group ID).
- Default: allow all outbound, deny all inbound.

Equivalent: a stateful nftables policy on each interface — the same `ct state established,related accept` logic from C04-L10.

**Network ACLs (stateless, per-subnet):**
- Attached to subnets.
- Stateless: you must add rules for both inbound and outbound traffic, including ephemeral ports (1024-65535) for return traffic.
- Rules have a priority number; the first matching rule applies.
- Default: allow all traffic (AWS default network ACL).

Equivalent: stateless packet filter rules — similar to the iptables/nftables rules without connection tracking.

**Which to use?** Security groups for most use cases. Network ACLs for an extra defence-in-depth layer at the subnet boundary (e.g., block known bad IP ranges at the subnet level).

### 4.8 Cloud private DNS and flow logs

**Private DNS:** cloud providers offer private DNS zones for internal name resolution. Names like `db.brewbase.internal` resolve to private IPs within the VPC and are not visible from the internet. This is split-horizon DNS from C04-L12 at the cloud scale.

**VPC flow logs:** the cloud can log a summary of every network flow through the VPC — source IP, destination IP, port, bytes transferred, action (ACCEPT/REJECT). Flow logs do not contain packet contents (they are summaries, not captures), but they tell you:
- Which instance received the most traffic from the internet.
- Which connections were rejected by security groups.
- Whether a database is being queried from unexpected sources.

Equivalent: `nftables` logging (`log prefix "REJECT: "`) — flow logs are the cloud's automated version of this.

### 4.9 Key terms

| Term | Cloud meaning | Equivalent you know |
|------|--------------|---------------------|
| **VPC / VNet** | Isolated address space | A CIDR block with its own routing |
| **Subnet** | CIDR sub-range in one zone with one route table | A subnet with a route table |
| **Public subnet** | Subnet whose default route points at the internet gateway | Subnet behind a masquerade router |
| **Private subnet** | Subnet whose default route points at a NAT gateway | Subnet behind a masquerade NAT |
| **Internet gateway** | Handles bidirectional internet traffic with static IP NAT | Router with DNAT rules |
| **NAT gateway** | Outbound-only internet access for private instances | Linux masquerade NAT |
| **Elastic/public IP** | A static public IP bound to an instance | A manually assigned public address |
| **Security group** | Stateful per-interface firewall | nftables with `ct state` rules |
| **Network ACL** | Stateless per-subnet firewall | nftables without connection tracking |
| **Private DNS zone** | Internal DNS for VPC resources | Split-horizon BIND zone |
| **Flow logs** | Per-flow traffic summaries | nftables log rules |

## 5. Architecture and working principles

```mermaid
%% C04-D26 Generic VPC with public and private subnets across two zones
flowchart TB
    IG([Internet Gateway\npublic IP]) --- VPC

    subgraph VPC["VPC 10.0.0.0/16"]
        subgraph ZA["Zone A"]
            subgraph PUBA["Public subnet\n10.0.1.0/24"]
                NGWA([NAT Gateway A\n10.0.1.10])
                WEB1([Web server\n10.0.1.20])
            end
            subgraph PRVA["Private subnet\n10.0.2.0/24"]
                APP1([App server\n10.0.2.10])
                DB1([Database\n10.0.2.20])
            end
        end
        subgraph ZB["Zone B"]
            subgraph PUBB["Public subnet\n10.0.3.0/24"]
                NGWB([NAT Gateway B\n10.0.3.10])
                WEB2([Web server\n10.0.3.20])
            end
            subgraph PRVB["Private subnet\n10.0.4.0/24"]
                APP2([App server\n10.0.4.10])
                DB2([Database replica\n10.0.4.20])
            end
        end
    end

    IG -->|"inbound :443"| WEB1
    IG -->|"inbound :443"| WEB2
    WEB1 -->|"SG: port 3000"| APP1
    WEB2 -->|"SG: port 3000"| APP2
    APP1 -->|"SG: port 5432"| DB1
    APP2 -->|"SG: port 5432"| DB2
    APP1 -->|"outbound via NAT"| NGWA
    APP2 -->|"outbound via NAT"| NGWB
```

*Figure C04-D26: A generic VPC with public and private subnets across two availability zones. Web servers in public subnets receive inbound HTTPS from the internet gateway. App servers in private subnets can only be reached from web servers (security group rules) and reach the internet via NAT gateways for outbound-only access. Database servers are reachable only from app servers.*

**Flow explanation:**
1. An inbound HTTPS request arrives at the internet gateway. The IGW does static NAT: maps the web server's public IP to its private IP (`10.0.1.20`) and routes into the public subnet.
2. The web server's security group allows inbound port 443 from `0.0.0.0/0`. It processes the request and makes an API call to `10.0.2.10:3000`.
3. The app server's security group allows port 3000 only from the web tier's security group. The app queries the database at `10.0.2.20:5432`.
4. The database's security group allows port 5432 only from the app tier's security group.
5. When the app server needs to call an external API, the packet routes to the private subnet's NAT gateway, which masquerades the source address and forwards via the internet gateway.

## 6. Real-world engineering examples

**Scenario 1 — Brewbase on AWS:**
The orders-api runs on two EC2 instances in private subnets in different availability zones, behind an Application Load Balancer (ALB) in the public subnets. The ALB's security group allows inbound port 443 from `0.0.0.0/0`. The orders-api security group allows port 3000 only from the ALB's security group. The PostgreSQL RDS instance's security group allows port 5432 only from the orders-api security group. The orders-api can call external APIs via a NAT gateway in the public subnet; it has no direct internet exposure.

**Scenario 2 — Security group as firewall:**
An engineer accidentally opens port 5432 on the database security group to `0.0.0.0/0`. The database is in a private subnet with no public IP — but if someone from inside the VPC (another instance, another account with VPC access) tries port 5432, the security group now permits it. The defence-in-depth principle: the private subnet reduces exposure; the security group is the last line of defence.

**Scenario 3 — Flow log investigation:**
A sudden traffic spike on the orders-api's private IP. Flow logs show thousands of connections per minute from a single source IP inside the VPC. That IP belongs to a load testing tool that was left running. The DBA responsible is located by looking up the IP in the private DNS zone.

## 7. Technical demonstration

### 7.1 Namespace model of a VPC

This models the VPC from the diagram using network namespaces:

```bash
# Create namespaces (zones and subnets)
sudo ip netns add internet
sudo ip netns add igw           # internet gateway
sudo ip netns add public-a      # public subnet Zone A
sudo ip netns add private-a     # private subnet Zone A

# Create veth pairs
sudo ip link add igw-ext type veth peer name int-igw
sudo ip link add igw-pub type veth peer name pub-igw
sudo ip link add pub-priv type veth peer name priv-pub

# Assign to namespaces
sudo ip link set int-igw netns internet
sudo ip link set igw-ext netns igw
sudo ip link set igw-pub netns igw
sudo ip link set pub-igw netns public-a
sudo ip link set pub-priv netns public-a
sudo ip link set priv-pub netns private-a

# Configure addresses
sudo ip netns exec internet ip addr add 203.0.113.1/24 dev int-igw
sudo ip netns exec igw ip addr add 203.0.113.2/24 dev igw-ext
sudo ip netns exec igw ip addr add 10.0.1.1/24 dev igw-pub
sudo ip netns exec public-a ip addr add 10.0.1.20/24 dev pub-igw
sudo ip netns exec public-a ip addr add 10.0.2.1/24 dev pub-priv
sudo ip netns exec private-a ip addr add 10.0.2.10/24 dev priv-pub

# Bring up all links
for ns in internet igw public-a private-a; do
    sudo ip netns exec $ns ip link set lo up
    sudo ip netns exec $ns ip link set dev $(sudo ip netns exec $ns ip -o link | grep -v lo | awk -F': ' '{print $2}' | head -1) up 2>/dev/null
done
```

### 7.2 Enable forwarding and NAT

```bash
# Enable forwarding in igw and public-a namespaces
sudo ip netns exec igw sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec public-a sysctl -w net.ipv4.ip_forward=1

# NAT in igw (internet gateway — DNAT for inbound)
sudo ip netns exec igw nft add table ip nat
sudo ip netns exec igw nft add chain ip nat postrouting '{ type nat hook postrouting priority 100; }'
sudo ip netns exec igw nft add rule ip nat postrouting oif igw-ext masquerade

# NAT in public-a (NAT gateway for private-a outbound)
sudo ip netns exec public-a nft add table ip nat
sudo ip netns exec public-a nft add chain ip nat postrouting '{ type nat hook postrouting priority 100; }'
sudo ip netns exec public-a nft add rule ip nat postrouting oif pub-igw masquerade
```

### 7.3 Add routes

```bash
# private-a routes outbound traffic via NAT gateway in public-a
sudo ip netns exec private-a ip route add default via 10.0.2.1

# public-a routes internet traffic via IGW
sudo ip netns exec public-a ip route add default via 10.0.1.1

# igw routes internet traffic outbound
sudo ip netns exec igw ip route add default via 203.0.113.1
```

## 8. Hands-on lab

**Lab C04-LAB24 — A VPC on your laptop**

See `labs/LAB24_A_VPC_On_Your_Laptop/README.md` for the full lab guide.

**Summary of tasks:**
1. Build the namespace topology from section 7.1.
2. Add security group-equivalent nftables rules: web tier allows only port 443 inbound; app tier allows only port 3000 from web tier; database tier allows only port 5432 from app tier.
3. Verify that allowed flows work and disallowed flows are blocked.
4. Add a second zone (Zone B) with its own public and private subnets.
5. Verify that an instance in Zone A's private subnet can reach the internet via its zone's NAT gateway.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| Instance in private subnet cannot reach internet | Missing default route via NAT gateway, or IP forwarding not enabled on the NAT namespace | `ip route show` in private subnet; `sysctl net.ipv4.ip_forward` in NAT |
| Instance in public subnet has no inbound internet access | Missing public IP (elastic IP) or security group not allowing inbound | Add inbound rule to security group; assign elastic IP |
| VPC peering not working | Overlapping CIDR blocks between the two VPCs | Re-address one VPC; plan CIDRs before deployment |
| Security group allows traffic but instance still unreachable | NACL blocking at subnet level (stateless — also need return traffic rule), or OS firewall | Check NACL rules; add ephemeral port outbound rule |
| Flow logs show REJECT for expected traffic | Security group rule is too narrow (wrong port or wrong source group) | Check the exact rule; test with a temporary allow-all rule to confirm |

## 10. Best practices

1. **Plan CIDRs before you deploy anything.** Non-overlapping address spaces are impossible to fix without re-addressing.
2. **Use security groups as the primary firewall; use network ACLs for defence-in-depth.** NACL rules require explicit ephemeral-port return rules — easy to get wrong.
3. **Keep web, application and database tiers in separate security groups.** Use security group IDs as sources in rules, not IP ranges.
4. **Private subnets for all stateful tiers.** Web servers may be in public subnets (with public IPs); app servers and databases never should be.
5. **One NAT gateway per availability zone.** A single NAT gateway is a single point of failure.
6. **Enable flow logs for security investigations.** The data transfer cost is usually worth it.
7. **Use private DNS zones for all internal services.** Hard-coded IPs break when instances are replaced.
8. **Tag resources with their VPC, tier and environment.** Untagged resources are impossible to manage at scale.

## 11. Knowledge check

1. What makes a subnet "public" in a cloud VPC?
   - a) It has a public IP assigned to every instance
   - b) It was created in a public availability zone
   - c) It allows all inbound traffic by default
   - d) *Its route table has a default route pointing at the internet gateway*

2. What is the equivalent of a cloud security group in Linux networking?
   - a) A routing table
   - b) *A stateful nftables policy on a network interface with `ct state established,related accept`*
   - c) A network namespace
   - d) A VLAN tag

3. What is the difference between an internet gateway and a NAT gateway in a VPC?
   - a) Internet gateways handle HTTPS; NAT gateways handle HTTP
   - b) Internet gateways are free; NAT gateways cost money
   - c) *Internet gateways allow both inbound and outbound internet traffic; NAT gateways allow only outbound-only internet access for private instances*
   - d) They are the same thing with different names

4. A database instance is in a private subnet. Its security group allows port 5432 only from the app server's security group. Can an instance in the same VPC with a different security group connect to it on port 5432?
   - a) Yes — all instances in the same VPC can communicate freely
   - b) Yes — private subnets are accessible to all VPC instances
   - c) *No — the security group rule restricts port 5432 to the specific app server security group only*
   - d) No — private subnet instances cannot communicate with each other at all

5. What is a network ACL and when would you use it?
   - a) An access control list for IAM permissions on cloud resources
   - b) *A stateless per-subnet firewall that evaluates rules in priority order; use for defence-in-depth or to block IP ranges at the subnet level*
   - c) A replacement for security groups that is easier to configure
   - d) A list of approved IP addresses for VPC peering

6. VPC flow logs record which of the following?
   - a) The full payload of every packet
   - b) HTTP request bodies and response codes
   - c) *Per-flow summaries: source IP, destination IP, port, bytes, action (ACCEPT/REJECT)*
   - d) DNS queries and responses

7. You need to connect a Brewbase office (10.1.0.0/16) to a VPC (10.0.0.0/16) via site-to-site VPN. What must you verify first?
   - a) That both networks use the same DNS resolver
   - b) That the VPC has a NAT gateway
   - c) That both networks have internet gateways
   - d) *That the CIDR blocks do not overlap — peering and VPN connectivity breaks when address ranges overlap*

8. An app server in the private subnet needs to download a software package from the internet. What must exist in the VPC for this to work?
   - a) The app server must have a public IP address
   - b) The private subnet must have a route to the internet gateway
   - c) *A NAT gateway in the public subnet, with the private subnet's route table having a default route pointing at the NAT gateway*
   - d) An internet gateway must be attached to the private subnet

## 12. Practical assignment

**Task:** Design and document a VPC for Brewbase.

Brewbase needs a cloud environment for their production stack. Design a VPC with:
1. Address space: `10.100.0.0/16`.
2. Two availability zones (Zone A and Zone B).
3. In each zone: one public subnet and one private subnet.
4. A web tier (HTTPS load balancer) in the public subnets.
5. An application tier (orders-api) in the private subnets.
6. A database tier (PostgreSQL) in the private subnets.

Write out:
- The CIDR block for each subnet (use /24s).
- The route table entries for each subnet type.
- The security group rules for each tier (ingress rules only; egress is allow-all).
- An explanation of why the database is not in the public subnet.
- What would happen if someone created the database in a public subnet with no security group rules.

**Acceptance criteria:**
- All subnet CIDRs fit within `10.100.0.0/16` and do not overlap.
- Route tables correctly reflect public (IGW route) and private (NAT route) distinction.
- Security group rules are specific: port and source are named.
- Database placement explanation is correct.

## 13. Lesson summary

A cloud virtual network is software-defined: a VPC is an isolated IP address space, subnets are CIDR sub-ranges with associated route tables, and all the routing, NAT and firewall logic you studied earlier in this course runs as software in the hypervisor.

The "public vs private" subnet distinction is simply a routing decision: public subnets have a default route to the internet gateway; private subnets route via a NAT gateway for outbound-only access. Security groups are stateful per-interface firewalls; network ACLs are stateless per-subnet rules.

Understanding these mappings means that cloud-specific documentation makes sense immediately — you are not learning new concepts, you are learning new names for things you already know. The laptop VPC model you built in the lab runs the same kernel code as the cloud provider's virtual network, just without the managed control plane.

## 14. Further learning

- **AWS VPC documentation:** `docs.aws.amazon.com/vpc/` — the reference for AWS-specific implementation.
- **Azure Virtual Network documentation:** `docs.microsoft.com/azure/virtual-network/` — Azure's equivalent.
- **GCP VPC documentation:** `cloud.google.com/vpc/docs/` — Google Cloud's implementation.
- **Cloud networking courses C16-C19** in this curriculum — apply everything from this lesson to real cloud environments.
