# C04-LAB10 Default-deny firewall with nftables

> Lesson: [C04-L10 Firewalls and packet filtering](../../lessons/L10_Firewalls_And_Packet_Filtering.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft

## Objective

Apply a default-deny nftables firewall to the course VM. Verify that SSH and HTTPS are allowed, HTTP is blocked. Add a rule to allow HTTP and confirm the order matters. Remove the firewall cleanly.

## Safety note

Work in a VM with a local console (not only over SSH). If you lock yourself out, use the console to delete the nftables table: `sudo nft delete table inet filter`.

## Steps

### Step 1: check current state

```bash
sudo nft list ruleset
# Should show no tables (or the system default UFW rules)
```

### Step 2: apply the firewall (safe order)

```bash
# 1. Create table and chain (no policy yet — still accepts everything)
sudo nft add table inet filter
sudo nft add chain inet filter input '{ type filter hook input priority 0; }'
sudo nft add chain inet filter forward '{ type filter hook forward priority 0; }'
sudo nft add chain inet filter output '{ type filter hook output priority 0; }'

# 2. Add allow rules FIRST
sudo nft add rule inet filter input iif lo accept
sudo nft add rule inet filter input ct state established,related accept
sudo nft add rule inet filter input ct state invalid drop
sudo nft add rule inet filter input tcp dport 22 accept     # SSH
sudo nft add rule inet filter input tcp dport 443 accept    # HTTPS

# 3. Add log-and-drop LAST
sudo nft add rule inet filter input log prefix '"INPUT-DROP: "' drop

# 4. NOW set default-deny policy
sudo nft chain inet filter input '{ policy drop; }'
```

### Step 3: verify SSH still works

Open a second terminal and SSH to the VM. If it works, the firewall is correctly configured.

### Step 4: test that HTTP is blocked

```bash
# Start a listener on port 80
python3 -m http.server 80 &

# From a second namespace:
sudo ip netns add test
sudo ip link add vtest type veth peer name vtest-host
sudo ip link set vtest netns test
sudo ip addr add 10.99.1.1/24 dev vtest-host
sudo ip netns exec test ip addr add 10.99.1.2/24 dev vtest
sudo ip link set vtest-host up
sudo ip netns exec test ip link set vtest up

sudo ip netns exec test curl -m 3 http://10.99.1.1:80
# Expected: timeout or connection refused — firewall blocks port 80
```

Check the firewall log:
```bash
sudo journalctl -k | grep "INPUT-DROP" | tail -5
```

### Step 5: add rule to allow HTTP (but in wrong position)

```bash
sudo nft add rule inet filter input tcp dport 80 accept
sudo nft list chain inet filter input -a
# Notice: port 80 accept is AFTER the log-drop rule — it will never match
sudo ip netns exec test curl -m 3 http://10.99.1.1:80
# Still blocked!
```

### Step 6: add rule in the correct position

```bash
# Find the handle of the log-drop rule
sudo nft list chain inet filter input -a
# ... handle 8: log prefix "INPUT-DROP: " drop

# Insert BEFORE the log-drop rule
sudo nft insert rule inet filter input handle 8 tcp dport 80 accept

sudo ip netns exec test curl -m 3 http://10.99.1.1:80
# Now succeeds
```

### Step 7: clean up

```bash
sudo ip netns del test
sudo ip link del vtest-host 2>/dev/null
sudo nft delete table inet filter
python3 -m http.server 80 &  # stop the background process
kill %1 2>/dev/null
```

## Validation

1. SSH works throughout the lab (never locked out).
2. `curl http://10.99.1.1:80` times out before adding the HTTP rule in the correct position.
3. `curl http://10.99.1.1:80` succeeds after inserting the rule before the log-drop rule.
4. `journalctl -k | grep INPUT-DROP` shows the blocked connection attempts.
