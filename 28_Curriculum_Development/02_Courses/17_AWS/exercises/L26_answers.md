# L26 Knowledge Check — Answers

**C17-L26 — VPN and Direct Connect**

---

**Q1.** The two tunnels terminate on different AWS VPN endpoints in different AZs, providing redundancy. If one AZ's endpoint fails, the other tunnel takes over. Without two tunnels on the CGW, the VPN is not highly available.

**Q2.** BGP route propagation tells VPC route tables to automatically learn routes advertised by the VGW from the on-premises BGP peer. Without it, traffic for on-premises subnets has no route in the VPC route tables and is dropped.

**Q3.** (1) Private VIF — connects to a VGW, routing to private VPC IPs. (2) Public VIF — connects to AWS public IP ranges (S3, DynamoDB, etc.) without the internet. (3) Transit VIF — connects to a Transit Gateway, enabling multi-VPC connectivity.

**Q4.** Choose DX when: latency is strict (predictable 1–5 ms), bulk data transfer is needed (DX $0.02/GB vs. VPN $0.09/GB), regulatory requirements mandate a dedicated circuit, or bandwidth exceeds 1.25 Gbps. For 500 GB/day, DX pays for itself within 1 month.

**Q5.** A DX Gateway allows one Direct Connect connection to reach multiple VPCs across multiple regions and accounts. Without it, you would need a separate DX connection (or VIF) for each VPC.

**Q6.** DX is not encrypted by default. Options: (1) MACsec — Layer 2 encryption on 10G/100G dedicated connections; (2) IPSec VPN over DX — adds encryption but reduces bandwidth; (3) application-layer TLS (HTTPS, TLS for database connections).

**Q7.** Each VPN tunnel is limited to 1.25 Gbps. To exceed this, use AWS Transit Gateway with ECMP routing — multiple VPN connections load-balanced across the same TGW multiply throughput. Alternatively, use Direct Connect (up to 100 Gbps).

**Q8.** (1) Port hour — $0.30/hr for 1G dedicated port (~$216/month), billed 24/7 regardless of usage. (2) Data transfer out — $0.02–$0.03/GB over DX vs. $0.09/GB internet egress. No data transfer in charge.
