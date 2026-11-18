# L24 Knowledge Check — Answers

1. **d** — Its route table has a default route pointing at the internet gateway. That is the only distinction between a "public" and "private" subnet.

2. **b** — A stateful nftables policy with `ct state established,related accept` is the equivalent. Security groups track connection state automatically.

3. **c** — Internet gateways handle both inbound and outbound traffic with static IP NAT. NAT gateways handle outbound-only traffic from private instances, masquerading the source address.

4. **c** — No. The database's security group allows port 5432 only from the app server's specific security group. Any instance with a different security group is denied, regardless of being in the same VPC.

5. **b** — A network ACL is a stateless per-subnet firewall. Use it for defence-in-depth or to block IP ranges at the subnet level, remembering to add explicit rules for both directions including ephemeral ports.

6. **c** — Flow logs record per-flow summaries: source IP, destination IP, port, bytes, and action (ACCEPT/REJECT). They do not contain packet payloads.

7. **d** — Non-overlapping CIDR blocks must be verified first. VPN connectivity and peering break when address ranges overlap, and there is no way to fix this without re-addressing one network.

8. **c** — A NAT gateway in the public subnet, with the private subnet's route table having a default route pointing at the NAT gateway. The app server must not have a public IP — that is what the NAT gateway is for.
