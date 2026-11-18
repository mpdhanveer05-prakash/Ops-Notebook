# C04-L09 Practical assignment: hints

<details><summary>Hint 1: reading conntrack output</summary>

Each line of `conntrack -L` shows: protocol, timeout, state, then two tuples. The first tuple (`src=... dst=... sport=... dport=...`) is the original direction (what the internal host sent). The second tuple is the reply direction (what the external server sends back — this is the reversed, translated tuple). Look for lines containing `dport=443` for HTTPS connections.
</details>

<details><summary>Hint 2: writing the nft ruleset</summary>

```
table ip nat {
    chain PREROUTING {
        type nat hook prerouting priority -100;
        iif "eth0" tcp dport 2222 dnat to 192.168.1.10:22
    }
    chain POSTROUTING {
        type nat hook postrouting priority 100;
        oif "eth0" masquerade
    }
}
```
Add each line with `sudo nft add ...` or write the full ruleset to a file and load with `sudo nft -f file.nft`.
</details>

<details><summary>Hint 3: why inbound connections need port forwarding</summary>

Think about what the NAT router does with an unsolicited inbound packet. It arrives with the router's public IP as destination. The router looks up conntrack: is there a matching flow? No. Without a DNAT rule and no conntrack match, the kernel treats it as destined for the router itself (or drops it if no local service is listening). There is no way for the kernel to know which internal host should receive it — that mapping must be pre-configured as a DNAT rule.
</details>
