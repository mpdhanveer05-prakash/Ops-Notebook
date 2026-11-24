# L26 Knowledge Check — Hints

**C17-L26 — VPN and Direct Connect**

---

**Q1.** A VPN connection has two tunnels to two different AZs. What happens if only one is configured and that AZ goes down?

**Q2.** After creating the VPN, check the route table. Is `10.0.0.0/8` (on-premises CIDR) in it? What AWS feature adds it automatically when the VGW learns the route via BGP?

**Q3.** A VIF is a BGP session. Private = VPC private IPs. Public = AWS public endpoints (S3, etc.). Transit = Transit Gateway. Which one would you use to access S3 without traversing the internet?

**Q4.** The two key factors: latency sensitivity (internet = variable, DX = predictable) and data transfer cost ($0.09 vs. $0.02–$0.03 per GB). At what monthly data volume does DX become cheaper than VPN?

**Q5.** One DX connection. Multiple VPCs in multiple regions. Without a DX Gateway, how many VIFs or connections would you need?

**Q6.** The physical circuit is dedicated, not encrypted. Compare this to VPN (always IPSec encrypted). What Layer does MACsec encrypt at? What is the alternative if MACsec is unavailable on your hardware?

**Q7.** One VPN tunnel = 1.25 Gbps max. ECMP with Transit Gateway allows multiple tunnels to be treated as a single path with load balancing. What is the theoretical max with 4 VPN connections and ECMP?

**Q8.** Two components: the port at the DX facility (hourly, always-on) and data transfer out (per GB). Which one is fixed regardless of usage? Which one scales with traffic?
