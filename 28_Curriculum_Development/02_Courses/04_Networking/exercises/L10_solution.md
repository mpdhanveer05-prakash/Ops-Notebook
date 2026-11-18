# C04-L10 Practical assignment: reference solution

## 1. Annotated ruleset

```nft
table inet filter {                              # 'inet' applies to both IPv4 and IPv6
    chain input {
        type filter hook input priority 0;       # attach to INPUT hook, priority 0
        policy drop;                             # default-deny: unmatched packets are dropped

        iif lo accept                            # loopback: allow all traffic on lo (127.0.0.1)
        ct state established,related accept      # stateful: allow return traffic for existing connections
        ct state invalid drop                    # drop malformed/unexpected packets (no conntrack match)
        ip saddr 10.99.0.0/24 tcp dport 22 accept  # SSH: only from management subnet
        tcp dport 443 accept                     # HTTPS: allow from anywhere
        log prefix "INPUT-DROP: " drop           # log and drop everything else
    }
    chain forward {
        type filter hook forward priority 0;
        policy drop;                             # this host does not route; block all forwarded traffic
    }
    chain output {
        type filter hook output priority 0;
        policy accept;                           # outbound unrestricted (adjust if needed)
    }
}
```

## 2. Testing port 80 block and adding allow

```bash
# Start HTTP server
python3 -m http.server 80 &

# From another namespace (outside) — blocked:
sudo ip netns exec test curl -m 2 http://10.1.0.25:80
# curl: (28) Connection timed out

# Check firewall logs
sudo journalctl -k | grep "INPUT-DROP"
# kernel: INPUT-DROP: IN=eth0 OUT= SRC=10.1.0.100 DST=10.1.0.25 PROTO=TCP DPT=80

# Add rule to allow port 80
sudo nft add rule inet filter input tcp dport 80 accept

# WRONG — the new rule is added AFTER the log-and-drop rule, so it never matches.
# Check with: sudo nft list chain inet filter input -a

# CORRECT — insert before the log rule (use handle):
sudo nft list chain inet filter input -a
# ... handle 7: log prefix "INPUT-DROP: " drop
sudo nft insert rule inet filter input handle 7 tcp dport 80 accept

# Now retry:
sudo ip netns exec test curl -m 2 http://10.1.0.25:80
# Returns the directory listing
```

## 3. Brewbase API server policy

```nft
table inet filter {
    chain input {
        type filter hook input priority 0; policy drop;
        iif lo accept
        ct state established,related accept
        ct state invalid drop
        tcp dport 443 accept
        ip saddr 10.99.0.0/24 tcp dport 22 accept
        log prefix "BREWBASE-API-DROP: " drop
    }
    chain forward { type filter hook forward priority 0; policy drop; }
    chain output  { type filter hook output priority 0; policy accept; }
}
```

PostgreSQL (5432) is blocked by the default `policy drop`. No explicit deny rule needed — the absence of an allow rule is sufficient. This is the correct interpretation of default-deny.

## Marking notes

- Annotations must correctly identify loopback, stateful, SSH-restricted and HTTPS rules.
- Port-80 test must demonstrate that the initial rule is blocked AND that the corrected fix uses rule ordering (insert before drop, not add after).
- Brewbase policy must have HTTPS open, SSH restricted by source IP, and no explicit allow for 5432.
