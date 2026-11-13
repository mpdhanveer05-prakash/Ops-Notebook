# C16-LAB09 Emulate security groups and network ACLs with nftables

> Lesson: [C16-L09 Cloud firewalls, stateful and stateless](../../lessons/L09_Cloud_Firewalls_Stateful_And_Stateless.md) · Tier: `local-vm` · Cost: free · About 120 minutes · Status: draft

## Objective

On the LAB08 network, make the `app` namespace behave like an instance with a security group (stateful: allow web to port 3000, replies automatic) and make the router behave like a subnet network ACL (stateless: every direction needs its own rule). Watch the stateless rules drop reply traffic, then fix the rule set with the ephemeral port range. Success: only web reaches app on port 3000, nothing reaches app from the host, and `check.sh` passes.

## Environment and cost

Ubuntu 24.04 VM with `sudo`, as in LAB08. Free. `setup.sh` rebuilds the LAB08 network for you (you do not need to have LAB08 still running) and installs `iproute2`, `nftables`, `curl`, `python3` with `apt` if missing.

**Authoring note:** scripts were syntax-checked only; the namespace and nftables commands have not been executed by the authors (see `lab.yaml`).

## Prerequisites

C16-L09 read; C16-LAB08 completed (so the topology is familiar). C04-L10 (firewall basics).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS | reference platform |
| nftables | version shipped with Ubuntu 24.04 | `nft list ruleset`, `ct state` matches |
| iproute2, curl, Python 3 | as shipped | namespaces and test traffic |

## What you will build (sketch)

```text
host --[198.51.100.0/30]-- c16-rtr (STATELESS rules, table inet c16acl, chain forward, policy drop)
                              |-- c16-web 10.10.1.10  (serves 8080)
                              `-- c16-app 10.10.2.10  (STATEFUL rules, table inet c16app, serves 3000 and 3001)
```

## Steps

### Step 1: create the starting state

```bash
cd ~/c16-labs/LAB09_Emulate_Security_Groups_And_Network_ACLs_With_Nftables   # wherever the lab folder is
bash setup.sh
```

Expected last lines: `Network up. App has stateful rules; the router has stateless rules.` Run `bash check.sh`: it must report at least one `FAIL`.

### Step 2: observe the symptom

```bash
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

Expected: `curl: (28) Connection timed out after 3001 milliseconds` (it hangs for three seconds, it does not say "refused"). A timeout means packets vanish silently; a refusal means something answered with a reset. Which kind of rule produces which?

### Step 3: read the two rule sets

```bash
sudo ip netns exec c16-app nft list ruleset
sudo ip netns exec c16-rtr nft list table inet c16acl
```

In the app table, find the line `ct state established,related accept` and explain what it does for the reply to a web request (the app never needs an outbound rule for the reply). In the router table, count the rules for the web-to-app conversation. How many directions does it cover?

### Step 4: prove where the packet dies

Run a capture on both sides of the router while the curl runs in another terminal:

```bash
sudo ip netns exec c16-rtr tcpdump -ni r-app -c 6 tcp port 3000 &
sudo ip netns exec c16-rtr tcpdump -ni r-web -c 6 tcp port 3000 &
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

Expected: on `r-web` you see a SYN arrive; on `r-app` you see the SYN leave and a SYN-ACK come back from `10.10.2.10.3000`, but the SYN-ACK never appears on `r-web`. The router dropped the reply because no rule allows traffic from source port 3000 to a client port. (Install tcpdump with `sudo apt install tcpdump` if missing; output wording varies by version.)

### Step 5: fix the router rules

Add the reply rule. The reply goes from port 3000 to the client's ephemeral port; Linux clients use 32768-60999 by default (`sysctl net.ipv4.ip_local_port_range`):

```bash
sudo ip netns exec c16-rtr nft insert rule inet c16acl forward iifname '"r-app"' oifname '"r-web"' ip saddr 10.10.2.10 ip daddr 10.10.1.10 tcp sport 3000 tcp dport 32768-60999 accept
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

Expected: `{"status":"ok","service":"orders-api"}`. (`insert` puts the rule at the top of the chain; because every rule here is an accept for distinct traffic, order does not matter. In a real network ACL with both allow and deny rules, the order would.)

Why 32768-60999 and not "all ports above 1023"? Think about which is more exposed; the lesson discusses it. Whichever you choose, the range must cover the ports your clients really use.

### Step 6: check least exposure

```bash
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3001/x ; echo "exit=$?"   # blocked: only 3000 is allowed
curl -sS -m 2 http://10.10.2.10:3000/healthz ; echo "exit=$?"                         # host to app: must fail
```

Expected: both fail (`exit=28` or `exit=7`). Port 3001 has a server in the app namespace, so the failure is the firewall, not a closed port.

### Step 7: validate

```bash
bash check.sh
```

Expected: eight `PASS` lines and exit status 0.

### Step 8 (reflection, no commands)

Write three sentences for your notes: where a real cloud would let you reference "the web tier" instead of the address 10.10.1.10 (security group references, tags, service accounts), why that is better than the CIDR rule used here, and what egress rule you would add to stop a compromised app from sending data anywhere.

## Validation

`check.sh` tests: web reaches app on 3000; web cannot reach 3001; host cannot reach app; host still reaches web; app still reaches the internet service via NAT; the app rule set uses `ct state established,related`; the router rule set has no `ct state` match; and the router rule set contains the ephemeral range.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Step 2 curl works before you fix anything | you re-ran `solution.sh` or an old rule remains | `bash cleanup.sh`, then `bash setup.sh` |
| After the fix, curl still times out | rule order or typo in the interface names (`r-app`, `r-web`) | `nft list table inet c16acl`; compare with `files/rules.sh` |
| tcpdump shows nothing | wrong interface or you started it after the curl | start captures first, run curl second |
| `Error: syntax error` from nft | missing quotes around interface names | wrap them as `'"r-app"'` on the shell |

## Cleanup

```bash
bash cleanup.sh
ip netns list
```

Expected: no `c16-` namespaces.

## Stretch goals

1. Add an egress rule to the app stateful rule set that allows outbound only to the router and port 8000, and show that it breaks nothing the lab needs.
2. Add a "bastion" namespace that may reach app on port 22 and nobody else may; then replace it, in words, with an identity-aware session service.
3. Replace the stateless router rule set with a single `ct state established,related accept` rule plus the two "new connection" rules. Compare the rule counts and explain why clouds charge the cost of that convenience in connection-tracking limits.
