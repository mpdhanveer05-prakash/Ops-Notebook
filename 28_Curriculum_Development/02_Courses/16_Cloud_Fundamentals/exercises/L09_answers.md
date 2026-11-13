# C16-L09 Cloud firewalls, stateful and stateless: knowledge check answers

1. **(b) It is allowed automatically because the connection is tracked.** The stateful filter recorded the connection when it allowed the request, so packets of that connection in the other direction pass without an outbound rule. (a) describes a stateless filter.

2. **(c) They are stateless and evaluate numbered rules in order.** Network ACLs apply to subnets (not instances), judge each packet alone, check rules from the lowest number and stop at the first match, and can both allow and deny. (a), (b) and (d) are wrong.

3. **Why a range.** The reply goes from the server's port to the client's *ephemeral* port, which the client's operating system picks at random from a range for each connection, so a rule for a single destination port would match almost none of the replies. A default Linux client uses 32768-60999; find it with `sysctl net.ipv4.ip_local_port_range` or `cat /proc/sys/net/ipv4/ip_local_port_range`. Windows and many other systems use 49152-65535.

4. **Group reference versus CIDR.** (1) It survives change: instances can move or be replaced with new addresses and the rule still applies to exactly the members of the group. (2) It is narrower: a CIDR rule admits everything in the subnet (a test VM, a compromised neighbour), while the group admits only instances that were deliberately given that role. (Also valid: it documents intent and can be reviewed as "web may call orders-api".)

5. **web to orders-api hangs.** First the **security group** (or equivalent stateful rule) on `orders-api` for inbound 3000 from `web`; then the **subnet ACL** in both directions (inbound 3000, outbound ephemeral reply) and, if it is not the cloud, the host firewall. "Hangs" means packets are dropped silently, which is what filters and missing routes do; "refused" would mean a host answered with a reset (nothing listening, or a reject rule), pointing at the service or host instead.

6. **HTTPS timeouts.** The ACL is stateless: the outbound 443 request leaves, but the reply comes back as an *inbound* packet from port 443 to an ephemeral port, and the inbound rules allow only 22 from the office, so the reply is dropped. Narrowest fix: an inbound rule allowing tcp from source port 443 of the API's address range to the ephemeral range (for example 1024-65535 or 32768-60999, depending on clients) rather than all ports from anywhere; or, better, rely on a stateful security group and leave the ACL at default allow.

7. **Stateful rule.**
   ```text
   table inet c16app {
     chain input {
       type filter hook input priority 0; policy drop;
       iifname "lo" accept
       ct state established,related accept
       ip saddr 10.10.1.10 tcp dport 3000 accept
     }
   }
   ```
   `policy drop` gives default deny; `ct state established,related accept` lets replies through automatically; the last rule is the only new-connection allow. (In a cloud, the equivalent is one inbound security group rule: tcp 3000 from the `web` group.)

8. **Egress control.** Three reasons (any three): after a compromise, outbound access lets the attacker download tools and send data out (exfiltration); it lets malware reach command-and-control servers; it lets the instance reach the metadata service or internal systems it does not need; it hides which external services the application really depends on; and compliance often requires it. First step: turn on flow logs or outbound logging, see which destinations each tier really uses for a week, then replace allow-all egress with that list.
