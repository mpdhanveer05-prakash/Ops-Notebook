# C04-L10 Practical assignment: hints

<details><summary>Hint 1: applying the firewall safely</summary>

Always add the SSH allow rule before setting the chain policy to drop. The safe order is: (1) create table and chain WITHOUT a policy yet, (2) add all allow rules including SSH, (3) THEN set the policy to drop. If you are working over SSH, test on a local console or VM with a serial/out-of-band console.
</details>

<details><summary>Hint 2: testing a blocked port</summary>

From within the same host, `curl http://localhost:80` will succeed even with an INPUT drop rule because loopback traffic hits the loopback rule before the drop policy. Test from a different host, a network namespace, or use `nmap -p 80 <host-IP>` from outside. Alternatively, temporarily remove the `iif lo accept` rule.
</details>

<details><summary>Hint 3: Brewbase API server policy in nftables</summary>

```nft
table inet filter {
    chain input {
        type filter hook input priority 0; policy drop;
        iif lo accept
        ct state established,related accept
        ct state invalid drop
        tcp dport 443 accept                          # HTTPS from anywhere
        ip saddr 10.99.0.0/24 tcp dport 22 accept     # SSH from management only
        log prefix "INPUT-DROP: " drop
    }
}
```

PostgreSQL (5432) is blocked by the default `policy drop` — you do not need an explicit deny rule; just not having an accept rule is sufficient.
</details>
