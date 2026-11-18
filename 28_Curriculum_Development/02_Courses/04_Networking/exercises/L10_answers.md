# C04-L10 Knowledge check: answers

1. **c) Return traffic for allowed connections is automatically permitted without extra rules.** A stateful firewall tracks connection state via conntrack. Once a connection is established through an allowed rule, all subsequent packets in that session are accepted without evaluating each rule again. Stateless firewalls require a matching rule in both directions.

2. **c) INPUT.** The INPUT hook processes packets whose destination is the local machine (a process listening on that host). FORWARD is for packets being routed through the host to another host. PREROUTING runs before the routing decision (used for DNAT). POSTROUTING runs after (used for SNAT).

3. **b) Allows return traffic for connections that were initiated through an allowed rule.** The `ct state established` matches packets in an already-established connection; `related` matches related connections (e.g. FTP data connections, ICMP errors). Together they allow all legitimate return traffic.

4. **c) Packets that do not match any rule in the chain are dropped.** `policy drop` is the chain's default action for unmatched packets. `policy accept` (the opposite) would allow everything that does not match a deny rule.

5. **b) PostgreSQL traffic is dropped — the drop rule matches first.** nftables evaluates rules in order; the first matching rule determines the action. The `drop` rule appears before the `tcp dport 5432 accept` rule, so the drop applies. Fix: add the accept rule before the drop, or delete the drop rule.

6. **b) `nft list ruleset > file`.** This dumps all tables, chains and rules in nftables syntax that can be reloaded with `nft -f file`. `iptables-save` is for the older iptables framework.

7. **a) Packets that do not match any conntrack entry and have unexpected flags.** Examples: a TCP ACK packet with no prior SYN; a RST with no matching connection. Dropping `invalid` packets prevents certain TCP-based attacks and reduces log noise from stale connections.

8. **c) Security groups are enforced at the hypervisor/network level and cannot be bypassed from inside the VM.** A host nftables rule can be changed by root; a cloud security group is enforced by the cloud control plane and is not accessible from inside the VM. Both are stateful and default-deny by default (when rules are configured).
