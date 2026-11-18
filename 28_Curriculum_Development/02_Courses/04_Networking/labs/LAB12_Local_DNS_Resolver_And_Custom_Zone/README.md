# C04-LAB12 Local DNS resolver and custom zone

> Lesson: [C04-L12 DNS from resolver to authoritative server](../../lessons/L12_DNS_From_Resolver_To_Authoritative_Server.md) · Tier: `local` · Cost: free · About 25 minutes · Status: draft

## Objective

Install dnsmasq, configure it to serve a custom `brewbase.test` zone, and use `dig` to query it. Run `dig +trace` on a real external domain to observe the full resolution chain. Confirm negative caching (NXDOMAIN) for non-existent names.

## Prerequisites

- C04-L12 sections 4.1–4.5.
- Internet access (for `dig +trace` on external domains).

## Steps

### Step 1: install tools

```bash
sudo apt-get update -q
sudo apt-get install -y dnsmasq dnsutils
```

If `systemd-resolved` is running, temporarily redirect it:
```bash
sudo systemctl disable --now systemd-resolved
sudo rm /etc/resolv.conf
echo "nameserver 8.8.8.8" | sudo tee /etc/resolv.conf
```

### Step 2: configure dnsmasq

```bash
# Backup original config
sudo cp /etc/dnsmasq.conf /etc/dnsmasq.conf.bak

# Write Brewbase zone config
sudo tee /etc/dnsmasq.d/brewbase.conf <<'EOF'
# Do not forward .test names to the internet
local=/brewbase.test/

# A records
address=/api.brewbase.test/203.0.113.10
address=/orders-api.brewbase.test/203.0.113.10
address=/db.brewbase.test/10.10.3.5
address=/redis.brewbase.test/10.10.3.6

# TTL for local answers
local-ttl=300
EOF

sudo systemctl restart dnsmasq
```

### Step 3: query the local zone

```bash
# Query local dnsmasq
dig @127.0.0.1 api.brewbase.test A
dig @127.0.0.1 db.brewbase.test A

# Non-existent name (should return NXDOMAIN)
dig @127.0.0.1 missing.brewbase.test A
# status: NXDOMAIN

# External name still resolves via upstream
dig @127.0.0.1 example.com A
```

### Step 4: trace a real external query

```bash
dig +trace google.com A 2>&1 | head -60
```

Document: how many referrals before the final A record? Which server gave the authoritative answer?

### Step 5: observe TTL countdown

```bash
# Query twice, 5 seconds apart
dig @127.0.0.1 api.brewbase.test A | grep "ANSWER SECTION" -A 1
sleep 5
dig @127.0.0.1 api.brewbase.test A | grep "ANSWER SECTION" -A 1
# TTL counts down
```

### Step 6: check record types

```bash
dig @127.0.0.1 brewbase.test NS  # What NS records does dnsmasq return?
dig @8.8.8.8 google.com MX       # MX records for a real domain
dig @8.8.8.8 -x 8.8.8.8          # Reverse DNS PTR
```

### Step 7: clean up

```bash
sudo systemctl stop dnsmasq
sudo rm /etc/dnsmasq.d/brewbase.conf
sudo cp /etc/dnsmasq.conf.bak /etc/dnsmasq.conf
# Restore systemd-resolved if disabled:
# sudo systemctl enable --now systemd-resolved
# sudo ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
```

## Validation

1. `dig @127.0.0.1 api.brewbase.test A` returns `203.0.113.10` with TTL 300.
2. `dig @127.0.0.1 missing.brewbase.test A` returns `NXDOMAIN`.
3. `dig @127.0.0.1 example.com A` returns a valid IP (forwarded to upstream).
4. `dig +trace google.com A` shows root → .com TLD → google.com NS chain.
