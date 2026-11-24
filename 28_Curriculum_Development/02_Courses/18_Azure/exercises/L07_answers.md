# C18-L07 Knowledge Check Answers

1. **b) Non-transitive; spoke-to-spoke requires routing through the hub** — VNet peering is not transitive; a UDR through the hub is required for spoke-to-spoke.
2. **b) Deterministic outbound public IPs for a subnet** — NAT Gateway provides stable, fixed public IPs for outbound connections.
3. **b) Route all outbound traffic through the firewall** — A default route UDR to a firewall IP forces all egress through inspection.
4. **b) Hub VNet** — The hub hosts shared infrastructure used by multiple spoke VNets.
