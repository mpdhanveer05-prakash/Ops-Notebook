# C17-L08 — Security groups and VPC Flow Logs: Knowledge Check Hints

**Q1 hint:** The rule uses a security group ID as the source, not an IP address. Does the rule care what IP address the new ALB gets assigned?

**Q2 hint:** Flow Logs record what actually happened to the packet: was it forwarded (ACCEPT) or dropped (REJECT)? A security group deny results in which outcome?

**Q3 hint:** "Stateful" means the firewall remembers the original connection direction. If an inbound connection is allowed, what does stateful tracking automatically permit for the return packets?

**Q4 hint:** Flow Logs use a "capture window" before aggregating records. What is the typical capture window length, and what additional delay occurs before the records appear in the destination?

**Q5 hint:** Think about which side initiated the connection. The app connects to the database on port 5432 (inbound to the database). What does stateful tracking do with the response packets going back?

**Q6 hint:** Use `--filters` to narrow by IP permission CIDR. The filter name for inbound rules that allow a specific CIDR is `ip-permission.cidr`. What does the `--query` clause need to show useful output?

**Q7 hint:** Flow Logs record REJECT for denials from both security groups AND NACLs. If the security group allows the connection but Flow Logs still show REJECT, which other layer could be responsible?

**Q8 hint:** The data subnet has no route to `0.0.0.0/0` by design. Even if the security group outbound rule allows port 443 to the internet, what must also be in place for the packet to actually reach the external API?
