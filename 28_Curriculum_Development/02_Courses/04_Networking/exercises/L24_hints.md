# L24 Knowledge Check — Hints

1. Think about what a routing table needs to contain for traffic to leave the subnet toward the internet. The key word is "route table."

2. The concept is about whether the firewall tracks connection state. Recall from C04-L10 what `ct state established,related accept` does.

3. Consider directionality: can a request originate from the internet and reach a private instance through each device?

4. Security group rules specify a source. If the source is a security group ID, only instances with that specific security group can match. Having the same VPC is not enough.

5. The word "stateless" is the key. What does stateless mean for return traffic?

6. "Full packet capture" vs "summary per flow" — what do flow logs actually store?

7. What happens when you try to route packets between two networks that use the same address range?

8. The private subnet has no public IP and no direct internet route. Something else must do the NAT on its behalf.
