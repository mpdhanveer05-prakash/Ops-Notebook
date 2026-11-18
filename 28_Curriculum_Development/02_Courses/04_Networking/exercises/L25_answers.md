# L25 Knowledge Check — Answers

1. **c** — VPC peering is non-transitive. VPC-A cannot reach VPC-C through VPC-B. A direct peering between VPC-A and VPC-C, or a transit gateway, is required.

2. **c** — Spoke A → Hub → Spoke B. Spoke A's route table sends Spoke B's CIDR via the Hub peering; the Hub's route table forwards it via the Spoke B peering. There is no direct peering between spokes.

3. **c** — A private endpoint exposes a managed cloud service via a private IP inside the VPC, keeping traffic off the public internet.

4. **c** — Conditional forwarding: a rule telling the on-premises resolver to forward queries ending in `.brewbase.internal` to the cloud private DNS resolver's IP address.

5. **c** — Dedicated interconnects bypass the public internet, providing predictable latency, higher bandwidth and better performance for latency-sensitive or high-bandwidth workloads.

6. **c** — 6. The formula for full-mesh peering connections is N×(N-1)/2 = 4×3/2 = 6.

7. **c** — The most likely cause is a missing route table entry: either Spoke A is not routing Spoke B's CIDR via the hub peering, or the hub is not routing Spoke B's CIDR via the Spoke B peering. DNS works, so the resolution is correct; the problem is in the data path.

8. **d** — A VPC endpoint (Interface Endpoint or Gateway Endpoint) for S3 allows private subnet instances to reach S3 without internet routing.
