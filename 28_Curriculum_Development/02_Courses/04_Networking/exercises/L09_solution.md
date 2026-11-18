# C04-L09 Practical assignment: reference solution

## 1. Reading the conntrack table

```bash
sudo conntrack -L tcp 2>/dev/null | grep dport=443
# tcp      6 86391 ESTABLISHED src=10.1.0.25 dst=93.184.216.34 sport=51234 dport=443
#                               src=93.184.216.34 dst=1.2.3.4 sport=443 dport=51234 mark=0 use=1
```

Fields:
- `tcp 6`: protocol (TCP, protocol number 6)
- `86391`: remaining timeout in seconds
- `ESTABLISHED`: TCP connection state
- First tuple: original direction — the till's private IP and port as source, cloud server as destination
- Second tuple: reply direction — after SNAT, the cloud server sends back to the public IP; conntrack stores this as the expected reply so it can reverse the translation when the reply arrives

## 2. nft ruleset for masquerade + port forwarding

```nft
#!/usr/sbin/nft -f
table ip nat {
    chain PREROUTING {
        type nat hook prerouting priority -100; policy accept;
        iif "eth0" tcp dport 2222 dnat to 192.168.1.10:22
    }
    chain POSTROUTING {
        type nat hook postrouting priority 100; policy accept;
        oif "eth0" masquerade
    }
}
```

Expected `nft list ruleset` output:
```
table ip nat {
    chain PREROUTING {
        type nat hook prerouting priority dstnat; policy accept;
        iif "eth0" tcp dport 2222 dnat to 192.168.1.10:22
    }
    chain POSTROUTING {
        type nat hook postrouting priority srcnat; policy accept;
        oif "eth0" masquerade
    }
}
```

## 3. Why inbound connections need port forwarding

When an unsolicited TCP SYN arrives at the router's public IP:

1. The kernel checks conntrack: no match (this is the initial packet, not part of an existing flow).
2. The kernel applies PREROUTING rules. If there is no DNAT rule matching the destination port, the packet reaches the routing decision with the router's public IP as the destination.
3. The router delivers it to a local process listening on that port — or drops it (ICMP port unreachable) if nothing is listening.
4. The internal host at 10.x.x.x never receives the packet.

A DNAT rule in PREROUTING intercepts the SYN before the routing decision and rewrites the destination to the internal host's IP. The router then routes the packet to the internal host, which sees an ordinary connection from the external client.

## Marking notes

- conntrack output must identify both the original and reply tuples and explain the SNAT reversal.
- nft ruleset must have PREROUTING for DNAT and POSTROUTING for masquerade; hooks and priorities must be correct.
- Inbound explanation must include conntrack lookup (no match), the absence of a DNAT rule, and what happens as a result.
