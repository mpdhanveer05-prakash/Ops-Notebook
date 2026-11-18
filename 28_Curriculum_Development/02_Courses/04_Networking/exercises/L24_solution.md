# L24 Practical Assignment — Reference Solution

## Brewbase VPC Design

**VPC address space:** `10.100.0.0/16`

### Subnet CIDR blocks

| Zone | Type | CIDR | Purpose |
|------|------|------|---------|
| Zone A | Public | `10.100.1.0/24` | ALB, NAT Gateway A |
| Zone A | Private | `10.100.2.0/24` | orders-api instances, PostgreSQL primary |
| Zone B | Public | `10.100.3.0/24` | ALB, NAT Gateway B |
| Zone B | Private | `10.100.4.0/24` | orders-api instances, PostgreSQL replica |

All four subnets fit within `10.100.0.0/16` and do not overlap.

### Route tables

**Public subnet route table (applied to both Zone A and Zone B public subnets):**
```
Destination     Target
10.100.0.0/16   local
0.0.0.0/0       igw-xxxxxxxx
```

**Private subnet route table — Zone A:**
```
Destination     Target
10.100.0.0/16   local
0.0.0.0/0       nat-xxxxxxxx-zone-a
```

**Private subnet route table — Zone B:**
```
Destination     Target
10.100.0.0/16   local
0.0.0.0/0       nat-xxxxxxxx-zone-b
```

### Security group rules (ingress only)

**ALB security group:**
| Port | Protocol | Source | Reason |
|------|----------|--------|--------|
| 443 | TCP | 0.0.0.0/0 | HTTPS from internet |
| 80 | TCP | 0.0.0.0/0 | HTTP (redirect to HTTPS) |

**orders-api security group:**
| Port | Protocol | Source | Reason |
|------|----------|--------|--------|
| 3000 | TCP | ALB security group | API requests from load balancer only |

**PostgreSQL security group:**
| Port | Protocol | Source | Reason |
|------|----------|--------|--------|
| 5432 | TCP | orders-api security group | DB queries from app tier only |

### Why is the database not in the public subnet?

The database should not be in the public subnet for two reasons:

1. **No inbound internet route needed:** The database never receives connections from the internet. Only the orders-api (in the private subnet) needs to reach it. Placing it in the public subnet gives it a path to the internet gateway — a path it should never use and that expands the attack surface.

2. **Defence-in-depth:** Even with a strict security group, a misconfiguration (e.g., a temporary "test" rule opening port 5432 to `0.0.0.0/0`) would immediately expose the database to the internet if it had a public IP. In the private subnet, that mistake has less impact because there is no public IP and no inbound internet route.

### What would happen if the database were in the public subnet with no security group rules?

Cloud providers' default security group allows all outbound traffic and denies all inbound traffic. So "no security group rules" typically means the ingress default-deny applies. However:

- If someone applied the default-allow security group, port 5432 would be open to the internet on the database's public IP.
- PostgreSQL would be directly reachable from anywhere. An attacker could attempt authentication against the database directly.
- Without a WAF or rate limiting, brute-force authentication attacks would be trivial.
- The database would also be able to make outbound connections to the internet (not just to internal services), which increases the blast radius of a compromise.

The correct placement is private subnet + security group restricting port 5432 to the orders-api security group only. The private subnet reduces exposure; the security group eliminates it.
