---
id: C16-L09
course: C16
module: C16-M3
title: Cloud firewalls, stateful and stateless
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C16-L08]
environment: local-vm
cost: "Free (an Ubuntu 24.04 VM with network namespaces and nftables; no cloud account needed)"
tools: ["Ubuntu 24.04 VM with sudo (iproute2, nftables, curl, tcpdump optional, Python 3)", "Python 3.10+ for the toy model (any OS)", "Bash"]
diagrams: [C16-D08]
labs: [C16-LAB09]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Cloud firewalls, stateful and stateless

## 1. Lesson introduction

Brewbase now has a network with a public web tier, a private API tier and a private database. Routes decide *whether a path exists*. They do not decide *who may use it*. Right now, anything inside the network can talk to anything else on any port, and the API can send data to any server on the internet. One compromised web server would have a free run.

Cloud firewalls decide who may use a path. They come in two kinds that behave very differently: **stateful** filters at the instance (called security groups on AWS, network security groups on Azure, VPC firewall rules on Google Cloud), and **stateless** filters at the subnet (network ACLs). The classic "mystery outage" in cloud networking is a stateless rule that allows a request but not its reply, so the client simply times out. In this lesson you will learn how each kind decides, write rules that name tiers instead of addresses, break a network on purpose with the ephemeral-port problem and fix it, and choose how administrators reach machines without leaving doors open.

**The problem this lesson solves:** firewall rules written as "allow everything, we will tighten later" never get tightened, and rules written without understanding state and return traffic cause timeouts that nobody can explain. You will learn the mechanism well enough to predict a rule's effect before you apply it.

## 2. Prerequisites

- [C16-L08](L08_Virtual_Networks_Subnets_And_Routing_From_First_Principles.md): subnets, route tables, the miniature VPC. The lab reuses the LAB08 network.
- C04-L10 (firewall basics) and C04-L24 (network namespaces).
- TCP basics: a connection has a source address and port and a destination address and port; the client picks a temporary source port.

**Self-check:**

1. What does a TCP client use as its source port? (A temporary, high-numbered "ephemeral" port chosen by the operating system.)
2. Which port does a web server listen on for HTTPS? (443.)
3. What does "default deny" mean? (Traffic that no rule allows is blocked.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare stateful instance-level firewalls (security groups) with stateless subnet-level rules (network ACLs).
2. Write least-exposure rules that reference other tiers instead of IP ranges.
3. Demonstrate the ephemeral-port problem of stateless rules and fix it.
4. Choose between a bastion host and identity-based session access for administration.

## 4. Conceptual explanation

### 4.1 Default deny, allow lists and rule evaluation

A good firewall starts from **default deny**: nothing is allowed until a rule says so. You then write an **allow list**: the smallest set of rules that lets the application work. Each rule is a tuple: direction (inbound or outbound), protocol, port range, and the other end (a source or destination). Everything else is blocked.

How rules combine differs by product, and the difference matters. A summary of the common pattern (check each provider's current documentation, because defaults and limits change):

| Product | Stateful? | Rule types | How rules combine | Default behaviour |
|---|---|---|---|---|
| AWS security group | Yes | Allow only | All rules are evaluated together; if any allows, the traffic passes | Inbound denied; outbound allowed |
| AWS network ACL | **No** | Allow and deny | Numbered rules checked from the lowest number up; the first match wins | The default ACL allows all; a new custom ACL denies all |
| Azure network security group | Yes | Allow and deny | Priority numbers; the lowest number is evaluated first; first match wins | Built-in default rules allow traffic inside the virtual network and outbound to the internet and deny other inbound |
| Google Cloud VPC firewall rule | Yes | Allow and deny | Priority numbers; the lowest number wins | Implied rules: deny all ingress, allow all egress |

Two consequences. First, with **allow-only, all-rules-evaluated** products (security groups) the order of rules does not matter, which is easy to reason about. Second, with **numbered first-match** products (ACLs, NSGs) the order matters: a deny placed above an allow wins, so you should leave gaps in the numbers (100, 110, 120) to insert rules later.

### 4.2 Stateful versus stateless filtering

A **stateful** filter tracks connections. When it allows the first packet of a connection (say, a SYN to port 3000), it records the connection in a **connection-tracking table**. The reply packets of that same connection are then allowed automatically, in the other direction, without any rule. You write one rule for the direction that starts the conversation.

A **stateless** filter has no memory. It judges every packet alone, against the rules, in its own direction. A reply is just another packet, from a different source and port to a different destination, and needs a rule of its own.

```text
Request:  web 10.30.0.10:41022  ->  orders-api 10.30.16.10:3000
Reply:    orders-api 10.30.16.10:3000  ->  web 10.30.0.10:41022
```

The reply's *source* port is the server's well-known port (3000), and its *destination* port is the client's **ephemeral port** (41022 here). The client chooses the ephemeral port at random from a range, so a stateless rule for the reply has to allow a **range** of destination ports, not one number.

Stateful filtering is easier to write and is what you want on instances. It has costs: the table has a size limit per instance and per provider, and every tracked connection uses memory; very high connection counts (a busy load balancer, a scanning attack) can hit limits, and some providers allow certain rule shapes to bypass tracking (check the documentation for "untracked connections"). Stateless filtering is cheap and predictable and is useful as a coarse outer layer (a subnet ACL that blocks a known-bad range for every instance), but every rule must account for both directions.

### 4.3 Ephemeral ports and return traffic

The ephemeral range depends on the client's operating system: Linux clients use 32768 to 60999 by default (see `net.ipv4.ip_local_port_range`), Windows and many other systems use 49152 to 65535 (the range IANA suggests), and older systems used 1024 to 5000. A load balancer or NAT device may choose from yet another range. The practical rule: a stateless rule for the reply path must cover every range your clients can use. Many ACL examples simply allow destination ports 1024 to 65535 for return traffic. A narrower range is a smaller opening but breaks clients that use ports outside it, and the failure looks like random timeouts, because only the connections whose ephemeral port falls outside the allowed range fail. When you tighten, test with the clients you really have.

Common stateless pairs:

| Conversation | Request rule (where the request enters) | Reply rule (where the reply leaves) |
|---|---|---|
| web to orders-api on 3000 | Inbound: tcp 3000 from the web subnet | Outbound: tcp ephemeral range to the web subnet |
| Customer to web on 443 | Inbound: tcp 443 from the internet | Outbound: tcp ephemeral range to the internet |
| orders-api to a payment API on 443 | Outbound: tcp 443 to the internet | Inbound: tcp ephemeral range from the internet |

The third row is a classic trap: allowing the outbound 443 and forgetting the inbound reply range makes every outbound call time out, and widening that inbound reply range lets anyone on the internet send packets to those ports. A stateful filter on the instance is the better place to do per-connection control.

### 4.4 Tier-to-tier references instead of CIDR rules

You could write "allow tcp 3000 from 10.30.0.0/24". It works, but it breaks when the web tier moves to a new subnet, and it allows *anything* in that subnet, including an unrelated test VM. Cloud firewalls let you name **the other end by identity** instead:

- **Security group references** (AWS): "allow tcp 3000 from the security group `web`." Whatever instances are members of `web` may connect; instance addresses can change freely.
- **Tags and service accounts** (Google Cloud): a firewall rule can target and select by network tag or by the service account of the instance; the service-account form is stronger because only people with permission on the account can attach it.
- **Application security groups** (Azure): group NICs by role and write NSG rules that name the groups.

A least-exposure rule set for Brewbase production:

| Tier | Inbound allowed | Outbound allowed |
|---|---|---|
| Load balancer | tcp 443 from the internet | tcp 8080 to `web` |
| `web` | tcp 8080 from the load balancer | tcp 3000 to `orders-api` |
| `orders-api` | tcp 3000 from `web` | tcp 5432 to `postgres`; tcp 443 to the payment API addresses; tcp 443 to the package mirror through NAT |
| `postgres` | tcp 5432 from `orders-api` | none (or only to a backup target) |

Every row says who may call whom, in terms of tiers. A compromised `web` instance can reach `orders-api` on 3000 and nothing else.

### 4.5 Egress control and data exfiltration

Providers default to **allow all outbound** because it keeps things working. That default matters for security: once an attacker has code running on an instance, outbound access is how they download tools and send data out (**exfiltration**), and how a compromised instance reaches the instance metadata service or other internal systems. Restricting egress turns "the attacker has a shell" into "the attacker has a shell that cannot phone home".

Practical egress control, from cheap to strict: remove the default allow-all outbound rule and allow only the ports each tier needs (as in the table above); send outbound traffic through a NAT gateway or proxy that logs and filters by domain name (managed firewall products do this); use private endpoints to managed services so the traffic never touches the internet (L10); and block link-local metadata addresses where a workload does not need them (L05). Start by *logging* what leaves, so that the allow list comes from evidence.

### 4.6 Bastion hosts versus identity-aware access

Administrators need a shell on private instances. Three patterns:

| Pattern | How it works | Weaknesses |
|---|---|---|
| **Bastion host** (jump box) | A hardened VM in the public subnet with port 22 open to your office address; you SSH to it, then on to private instances | A permanently exposed machine to patch and monitor; shared keys; weak audit |
| **Identity-aware proxy** | A provider service accepts your cloud identity (with MFA and policy) and forwards a TCP session to the private instance; no instance port is exposed to the internet (examples: Google Cloud Identity-Aware Proxy TCP forwarding, Azure Bastion) | Provider-specific; needs the right roles and some cost |
| **Agent-based session** | An agent on the instance opens an outbound connection to the provider's session service and you connect through it with your identity (example: AWS Systems Manager Session Manager) | Needs the agent and permissions; instance needs an outbound path |

For anything beyond a lab, prefer the second or third: access follows a person, is logged against that person and can be revoked centrally, and there is no inbound port 22 at all. If you do use a bastion, restrict its inbound rule to known addresses, use per-person keys or certificates, log sessions and treat it as a high-risk system.

### 4.7 Web application firewalls (concept)

Security groups and ACLs work on addresses and ports (layers 3 and 4). A **web application firewall (WAF)** works on HTTP (layer 7): it inspects requests and blocks patterns such as SQL injection attempts, known bad bots and floods from one address. It typically sits at the edge, attached to a CDN or an application load balancer, in front of the web tier. It complements, and does not replace, network rules: a WAF cannot help if the database port is open to the world, and a security group cannot see a malicious URL. Managed rule sets reduce the work, but they need tuning to avoid blocking real customers; start in a logging-only mode.

## 5. Architecture and working principles

### 5.1 One request and its reply through two filters

Diagram C16-D08 follows a request and reply through a stateless subnet ACL and a stateful security group.

```mermaid
%% C16-D08 Stateful versus stateless filtering of a request and reply
%% Used in: C16-L09. Alt text: A request from web (client port 41022) to orders-api port 3000 passes a stateless subnet ACL on the way in because a rule allows port 3000, and a stateful security group on orders-api. The reply from port 3000 back to port 41022 is allowed automatically by the stateful group, but the stateless ACL accepts it only if a separate rule allows the ephemeral port range.
sequenceDiagram
    autonumber
    participant W as web 10.30.0.10 (client port 41022)
    participant N as Stateless subnet ACL (each direction judged alone)
    participant G as Stateful security group on orders-api
    participant A as orders-api 10.30.16.10:3000
    W->>N: SYN to 10.30.16.10:3000
    N->>N: Inbound rule: allow tcp 3000 from 10.30.0.0/24 (match)
    N->>G: SYN passes
    G->>G: Rule: allow tcp 3000 from the web group; remember this connection
    G->>A: SYN delivered
    A-->>G: SYN-ACK from port 3000 to port 41022
    G->>G: Remembered connection, reply allowed with no outbound rule
    G-->>N: SYN-ACK leaves the instance
    N->>N: Outbound rule needed: tcp ports 1024-65535 to 10.30.0.0/24
    alt rule for the ephemeral range exists
        N-->>W: SYN-ACK delivered, connection opens
    else rule missing
        N--xW: Reply silently dropped, the client sees a timeout
    end
```

*Figure 8. Stateful versus stateless filtering of a request and reply (C16-D08). The same reply is allowed for free by the stateful group and needs its own rule in the stateless ACL.*

How to read it:

1. `web` (client port 41022) sends a SYN to `orders-api` port 3000.
2. The stateless ACL checks the packet against its inbound rules: a rule allows tcp 3000 from the web subnet, so it passes.
3. The stateful security group checks its rules, finds the allow for tcp 3000 from `web`, and **records the connection**.
4. The packet reaches `orders-api`, which answers with a SYN-ACK from port 3000 to port 41022.
5. The security group sees a reply of a remembered connection and lets it leave with no outbound rule.
6. The ACL judges the reply as a new, separate packet: it needs an outbound rule that allows the ephemeral range to the web subnet.
7. If that rule exists, `web` receives the reply and the connection opens; if it is missing, the reply is silently dropped and `web` sees only a timeout.

*Alt text: a request from web to orders-api on port 3000 passes both filters; the stateful group lets the reply back automatically, while the stateless ACL passes it only if a separate rule allows the ephemeral port range.*

### 5.2 Why a missing rule looks like a timeout, not an error

A firewall that **drops** a packet says nothing; the sender waits and retransmits, and the application reports a timeout after its limit. A firewall that **rejects** a packet sends back an error (a TCP reset or an ICMP message) and the sender fails immediately with "connection refused". Cloud security groups and ACLs drop silently. This is why "it hangs" points to a filter or a route, while "refused" points to a host that answered with a reset (no service listening, or a reject rule). The lab's symptom is a hang of three seconds followed by `curl: (28) Connection timed out`.

### 5.3 Where to filter

Use both kinds, for different jobs:

| Layer | Strength | Use it for |
|---|---|---|
| Subnet ACL (stateless) | Coarse, cheap, applies to every instance in the subnet, can **deny** | Blocking known-bad ranges, forcing a hard boundary (for example the data subnet accepts only from the app subnet), a last line if a security group is mis-set |
| Security group (stateful) | Fine-grained per instance or per role, references other tiers | The real policy: who may call whom on which port |
| Host firewall (`nftables`, `ufw`) | Last line, survives mis-configured cloud rules | Defence in depth; also what you emulate in the lab |
| WAF | Understands HTTP | Edge protection for the web tier |

The recommended default: security groups carry the policy, ACLs stay simple (often left at default allow, with deny rules only for specific blocks), and every hole you open is justified by a row in the tier table. Keep the rule sets in code (C16-L16 and C13 return to this) so they are reviewed like software.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The invisible reply.** A team adds a subnet ACL to the data subnet "for safety": inbound 5432 from the app subnet. Orders stop. The app subnet's own ACL had no inbound rule for the database's replies. They fix it with the ephemeral range, and add an automated test that opens a database connection from the app tier after every network change.
- **The wide-open bastion.** A bastion host has port 22 open to `0.0.0.0/0` "temporarily" for a vendor. Within days the logs show thousands of login attempts. The team replaces it with an identity-aware session service and no inbound port 22.
- **The sandbox that exfiltrated.** A tester's container in a private subnet has a vulnerable library. The attacker cannot reach it from the internet, but the instance can send anywhere, so it downloads a tool and uploads customer data. After the incident, the team restricts egress to named destinations and logs the rest.
- **The /16 rule.** A security group allows port 5432 from `10.30.0.0/16`, "the whole network". A test VM someone started in the web subnet can read the production database. Rewriting the rule to reference the `orders-api` security group closes it.

## 7. Technical demonstration

Commands marked **any** run anywhere with Python 3. Commands marked **VM** need an Ubuntu 24.04 VM with `sudo`. Outputs marked *recorded* were produced on the author's machine (Windows Git Bash, CPython 3.13). The namespace and `nftables` steps were **not executed** by the authors (no Linux machine was available), so their outputs are *illustrative* and unverified.

### 7.1 A toy model of both filters (any)

This script models one request and its reply against a stateful group and a stateless ACL with and without the reply rule.

```python
from dataclasses import dataclass

@dataclass
class Pkt:
    src: str; sport: int; dst: str; dport: int

def acl_allows(p, ephemeral_rule):                 # stateless: each packet judged alone
    if p.dst == "10.30.16.10" and p.dport == 3000:                                # inbound rule
        return True
    if ephemeral_rule and p.src == "10.30.16.10" and 1024 <= p.dport <= 65535:    # reply rule
        return True
    return False

class SecurityGroup:                               # stateful: remembers connections
    def __init__(self): self.seen = set()
    def allows(self, p):
        if p.dst == "10.30.16.10" and p.dport == 3000 and p.src.startswith("10.30.0."):
            self.seen.add((p.src, p.sport, p.dst, p.dport)); return True
        return (p.dst, p.dport, p.src, p.sport) in self.seen

req = Pkt("10.30.0.10", 41022, "10.30.16.10", 3000)
rep = Pkt("10.30.16.10", 3000, "10.30.0.10", 41022)
sg = SecurityGroup()
print("security group : request", sg.allows(req), " reply", sg.allows(rep))
print("ACL, no reply rule: request", acl_allows(req, False), " reply", acl_allows(rep, False))
print("ACL, ephemeral rule: request", acl_allows(req, True), " reply", acl_allows(rep, True))
```

Output *recorded*:

```text
security group : request True  reply True
ACL, no reply rule: request True  reply False
ACL, ephemeral rule: request True  reply True
```

The middle line is the outage: the request passes, the reply is dropped. The last line is the fix. The model is a teaching toy, not a real firewall; it ignores ports other than the ones in the rules and does not expire connections.

### 7.2 Read the two rule sets (VM, illustrative)

The lab builds the LAB08 network and puts two kinds of rules on it. The app namespace is stateful, like a security group:

```bash
sudo ip netns exec c16-app nft list ruleset
```

```text
table inet c16app {
  chain input {
    type filter hook input priority filter; policy drop;
    iifname "lo" accept
    ct state established,related accept
    ip saddr 10.10.1.10 tcp dport 3000 accept
  }
}
```

`policy drop` is default deny. `ct state established,related accept` is the connection-tracking rule: replies to connections the host has already accepted pass without another rule. The last line is the allow-list entry (web may reach port 3000). The router is stateless, like an ACL, and has **no** `ct state` match: every direction has its own rule and the lab starts without the reply rule.

### 7.3 Watch the reply disappear (VM, illustrative)

```bash
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

```text
curl: (28) Connection timed out after 3001 milliseconds
```

A capture on both sides of the router shows the SYN on both interfaces and the SYN-ACK only on the app side:

```bash
sudo ip netns exec c16-rtr tcpdump -ni r-app -c 6 tcp port 3000 &
sudo ip netns exec c16-rtr tcpdump -ni r-web -c 6 tcp port 3000 &
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

The SYN-ACK from `10.10.2.10.3000` is seen on `r-app` but never on `r-web`: the router dropped it. (Install `tcpdump` with `sudo apt install tcpdump` if needed; its output wording varies by version.)

### 7.4 Fix it with the ephemeral range (VM, illustrative)

```bash
sudo ip netns exec c16-rtr nft insert rule inet c16acl forward \
  iifname '"r-app"' oifname '"r-web"' ip saddr 10.10.2.10 ip daddr 10.10.1.10 \
  tcp sport 3000 tcp dport 32768-60999 accept
sudo ip netns exec c16-web curl -sS -m 3 http://10.10.2.10:3000/healthz
```

```text
{"status":"ok","service":"orders-api"}
```

`tcp sport 3000` limits the rule to replies from the API's port, and `tcp dport 32768-60999` is Linux's default ephemeral range, found with `sysctl net.ipv4.ip_local_port_range`. A tighter rule, with source and destination addresses, is better than "allow all ports above 1023 from anywhere". Then prove that port 3001 (which has a server) and the host are still blocked, which shows the failure comes from the firewall, not a closed port.

## 8. Hands-on lab

**Lab C16-LAB09: Emulate security groups and network ACLs with nftables** (about 120 minutes, `full` automation on Ubuntu 24.04 with `sudo`). Cost: free; no cloud account.

You will:

1. Run `setup.sh`: it rebuilds the LAB08 network and installs a stateful rule set on `app` and a stateless rule set (missing the reply rule) on the router.
2. Observe the timeout from web to app on port 3000.
3. Read both rule sets and count the rules the stateless conversation needs.
4. Capture traffic on both sides of the router and prove where the reply dies.
5. Add the reply rule with the ephemeral port range and test again.
6. Prove least exposure: port 3001 and the host stay blocked.
7. Run `bash check.sh` (eight PASS lines) and `bash cleanup.sh`; write three reflection sentences on tier references and egress control.

Full steps, expected output, troubleshooting and cleanup are in `labs/LAB09_Emulate_Security_Groups_And_Network_ACLs_With_Nftables/README.md`.

**Optional browser practice:** the course site has a cloud firewall simulation (`SIM-CLOUD`) where you compare stateful and stateless rules on simulated traffic; it is not required for the lab.

**Authoring note:** the scripts were syntax-checked only. The namespace and `nftables` commands have not been executed by the authors; if something differs on your VM, treat it as a finding and report it.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Request allowed, then timeouts | A stateless rule set has no rule for the reply | Add the reply rule for the ephemeral range, in the correct direction |
| Reply rule allows 1024-65535 from anywhere | It was the example in a tutorial | Narrow it: source port, source and destination addresses |
| Narrow ephemeral range, random failures | Some clients use ports outside the range | Cover the real client ranges; test with every client type |
| Rules written as CIDR blocks for tiers | It is the first thing that works | Reference the other tier's group, tag or service account |
| Allowing `0.0.0.0/0` to port 22 or 3389 | Convenience | Use an identity-aware session or restrict to a named address, never "anywhere" |
| Leaving the default allow-all egress | It is the default | Allow only the destinations each tier needs; log the rest first |
| Numbered rules with no gaps | The author filled 1, 2, 3 | Number 100, 110, 120 so rules can be inserted |
| A deny rule placed below the allow it should override | First match wins in ACLs and NSGs | Give the deny a lower number than the allow |
| Debugging with `ping` only | ICMP may be blocked while TCP works, or the opposite | Test the exact protocol and port: `nc -vz host port` or `curl -v` |
| "The firewall is open, so the service must be down" | A silent drop and a closed port look alike from far away | Check both layers: filter, then `ss -ltn` on the host |
| Exceeding the connection-tracking limit | Many short connections or a flood | Watch the provider's limit and metrics; consider untracked rules only with documentation |

**Lab troubleshooting**

| Symptom | Cause | Fix |
|---|---|---|
| Step 2 curl works before you fix anything | You re-ran `solution.sh`, or an old rule remains | `bash cleanup.sh`, then `bash setup.sh` |
| After the fix, curl still times out | Interface-name typo or wrong rule order | `nft list table inet c16acl`; compare with `files/rules.sh` |
| tcpdump shows nothing | Wrong interface, or it started after the curl | Start the captures first, then run curl |
| `Error: syntax error` from nft | Missing quotes around interface names | Wrap them as `'"r-app"'` on the shell |

## 10. Best practices

- **Start from default deny** and add the smallest set of allow rules.
- **Write rules for tiers, not addresses**: security group references, tags or service accounts.
- **Treat reply traffic explicitly** wherever a filter is stateless.
- **Use security groups for policy and ACLs sparingly**, for coarse boundaries and explicit denies.
- **Control egress**: restrict and log outbound traffic, use private endpoints, block unnecessary metadata access.
- **No inbound administration ports from the internet**; use identity-aware or agent-based sessions, or a hardened, restricted bastion.
- **Number rules with gaps**, and document why each rule exists in its description.
- **Keep rules in code and review them**; automate a test that checks the real paths (and the paths that must be blocked) after every change.
- **Layer defences**: cloud firewall, host firewall, WAF at the edge, least-privilege identity.
- **Log denied traffic** where the provider offers it (flow logs, C16-L19) and read it when something fails.

## 11. Knowledge check

Answers are in `exercises/L09_answers.md`.

1. **(Multiple choice)** A stateful firewall allows an inbound request. What happens to the reply? (a) It needs an outbound rule (b) It is allowed automatically because the connection is tracked (c) It is dropped (d) It is only allowed for UDP
2. **(Multiple choice)** Which statement about network ACLs is correct? (a) They are stateful (b) They are attached to instances (c) They are stateless and evaluate numbered rules in order (d) They allow only; they cannot deny
3. **(Conceptual)** Why does a stateless rule for a reply need a *range* of ports? What range does a default Linux client use, and how would you find it?
4. **(Conceptual)** Give two reasons to write a rule as "allow from the `web` group" instead of "allow from 10.30.0.0/24".
5. **(Scenario)** After a security change, `web` can no longer reach `orders-api`; `curl` hangs for 30 seconds. Which two firewall layers do you inspect first, and how does "hangs" rather than "refused" guide you?
6. **(Scenario)** The subnet ACL allows outbound tcp 443 to `0.0.0.0/0` and has no inbound rule other than 22 from the office. An instance's HTTPS calls to an API time out. Explain why and give the narrowest fix.
7. **(Practical)** Write the `nft` rule (or describe the cloud rule) that allows only web (10.10.1.10) to reach app on port 3000 using stateful matching on the app namespace, with replies allowed automatically.
8. **(Scenario)** A manager asks "why not leave outbound open, nothing can get in anyway?" Give three reasons egress control matters and one practical first step.

## 12. Practical assignment

**Assignment: write and test the Brewbase firewall policy.**

Using the LAB08/LAB09 network and the tier table in section 4.4:

1. Add a `db` namespace (`10.10.3.10/24`, router address `10.10.3.1/24`; the lab's `netlab.sh` supports `WITH_DB=1`) and write the stateful rule set for it: it accepts only tcp 5432 from `app` (10.10.2.10), plus established and related traffic, and drops everything else.
2. Extend the router's stateless rule set with the two rules needed for app to database traffic (request and reply), and demonstrate the symptom of leaving out the reply rule.
3. Write a test script `test_policy.sh` that prints PASS or FAIL for six checks: web to app 3000 (allowed), app to db 5432 (allowed), web to db 5432 (blocked), host to app (blocked), web to app 3001 (blocked), app to the "internet" 8000 (allowed).
4. In `policy-notes.md` explain, in six sentences, how each rule maps to a tier-to-tier row in the policy table and which egress rule you would add for `app`.

**Acceptance criteria (testable):**

- `test_policy.sh` exits 0 and prints six PASS lines after your rules are applied, and prints at least one FAIL when the reply rule for app to db is removed.
- The db namespace rule set has policy drop, an established/related rule and exactly one allow rule.
- The router rule set has no `ct state` match.
- No rule allows `0.0.0.0/0` to a database port.
- `policy-notes.md` names the tier-to-tier rows and one concrete egress restriction.

Hints are in `exercises/L09_hints.md`; the reference solution is in `exercises/L09_solution.md`.

## 13. Lesson summary

- Routes decide whether a path exists; firewalls decide who may use it. Start from default deny and an allow list.
- Stateful filters track connections and allow replies automatically; stateless filters judge each packet alone and need an explicit rule for each direction.
- Stateless reply rules must allow the ephemeral port range, which depends on the client operating system; a missing reply rule shows up as a silent timeout.
- Rule evaluation differs: allow-only unordered (security groups) versus numbered first-match (ACLs, NSGs, Google Cloud firewall rules).
- Reference tiers by group, tag or service account instead of CIDR blocks to get least exposure that survives change.
- Default allow-all egress helps attackers exfiltrate data; restrict and log outbound traffic and use private endpoints.
- Prefer identity-aware or agent-based sessions to bastion hosts; a WAF adds layer 7 protection at the edge but does not replace network rules.
- The model can be built and tested with Linux namespaces and `nftables`.

## 14. Further learning

Optional. This lesson is complete without these.

- [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill, learn.cantrill.io): free background on TCP, ports and firewalls.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the security pillar covers network protection and defence in depth.
- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): plain-language articles on firewalls, WAF and TCP.
