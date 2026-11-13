---
id: C16-L11
course: C16
module: C16-M3
title: "Troubleshooting: orders-api cannot reach the database"
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C16-L09]
environment: local-vm
cost: "Free"
tools: ["Ubuntu 24.04 VM or machine with sudo (Linux network namespaces, nftables, iproute2)", "ip, nft, ss, tcpdump, nc and dig", "Python 3 (the lab's database and client stand-ins)"]
diagrams: []
labs: [C16-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Troubleshooting: orders-api cannot reach the database

## 1. Lesson introduction

Brewbase is live in your miniature cloud. A customer presses "Place order", the page spins, and nothing is saved. You open the `orders-api` log and find the same two lines, over and over: `connect ECONNREFUSED 10.10.3.10:5432` and, a few minutes later, `connect ETIMEDOUT`. The database is "up" according to the dashboard. The API is "up". Yet they do not talk.

This is the most common shape of a cloud networking incident: two healthy components that cannot reach each other. The temptation is to start changing things: restart the database, widen a firewall rule to "0.0.0.0/0", reboot the API host. Every one of those moves can make the system less secure or hide the real cause, and none of them tells you what was wrong.

In this lesson you learn a **layer-by-layer reachability method**. You ask the same five questions in the same order every time: does the name resolve, is there a route, does the cloud firewall allow the packet in both directions, does the host firewall allow it, and is a process listening on the address and port. Each question has one cheap command that answers it. You practise on the network you built in C16-L08 and C16-L09, with three faults injected at once, and you learn why fixing one fault often reveals the next one behind it.

**The problem this lesson solves:** a client and a server are both running, the connection fails, and you need a repeatable method that finds the broken hop in minutes without guessing or weakening security.

## 2. Prerequisites

- C16-L09 completed: you know the difference between a stateful rule set (security group style) and a stateless one (network ACL style) and why a stateless rule set needs a rule for the reply traffic and the ephemeral port range.
- C16-L08 completed: you know the miniature VPC (`c16-web`, `c16-app`, `c16-rtr`) and that a subnet is public or private because of its routes.
- Basic command-line skills from C02 and the layer vocabulary from C04 (IP address, port, TCP handshake).

**Self-check.** Try these before reading on.

1. A client in `10.10.2.10` connects to `10.10.3.10:5432`. Which two rules does a stateless firewall in the middle need? (Answer: one for the request, client to server on the service port, and one for the reply, server to client from the service port to the client's ephemeral port range.)
2. What is the difference between "Connection refused" and "Connection timed out"? (Answer: refused means a host answered with a reset, so packets arrive and nothing is listening on that address and port, or a firewall chose to reject; timed out means packets were dropped silently or never arrived.)
3. What makes a subnet "private" in a cloud network? (Answer: its route table has no route to an internet gateway, not its name.)

## 3. Learning objectives

After this lesson you will be able to:

1. Apply a layer-by-layer method (DNS, route, cloud firewall, host firewall, listening process) to a reachability fault.
2. Use packet captures and connection tests to locate the hop where traffic stops.
3. Fix three injected network faults and record each in an incident note.
4. Explain which cloud tools (flow logs, reachability analysers) give the same evidence in a real provider.

**How you will know:** you can start from "orders-api logs ECONNREFUSED and timeouts", name the first failing layer from evidence, fix it at the source, repeat the test, and finish with an incident note whose prevention section names real controls.

## 4. Conceptual explanation

### 4.1 Why a connection fails: a short model

A TCP connection from `orders-api` to the database needs six things to be true, and they are true in this order along the path of the first packet:

1. The client knows **which address** to send to (a name resolved, or an address configured).
2. The client's host has a **route** that says where to send a packet for that address.
3. Every network device in between **forwards** it: routers have routes, and the **cloud firewall** (security group or network ACL) permits it.
4. The server's host accepts it: the **host firewall** (for example `nftables` or `ufw`) permits it.
5. A **process is listening** on that address and that port.
6. The **reply** can travel back: routes in the other direction exist, and firewalls permit the reply (automatically if stateful, by an explicit rule if stateless).

A failure at any one of these produces a specific symptom. The method in this lesson is nothing more than checking them in order and reading the symptom carefully.

### 4.2 Reading the error word

The error word your client prints is the best first clue. Node.js and many other runtimes surface the operating system's error code. The table maps the words you will meet in this lesson to the layer they point at.

| Error word (Linux errno) | Typical wording | What it means | Look first at |
|---|---|---|---|
| `ENETUNREACH` | `Network is unreachable` | The client's own routing table has no route for that destination | Route table of the client's subnet |
| `EHOSTUNREACH` | `No route to host` | A router (or the local ARP step) reported the destination cannot be reached | Router routes, wrong subnet mask, host down |
| `ETIMEDOUT` | `Connection timed out` | Packets were sent; no answer ever came back | A DROP somewhere in either direction: cloud firewall, host firewall, missing reply route |
| `ECONNREFUSED` | `Connection refused` | The destination host answered with a reset | Nothing listening on that address and port, or a REJECT rule |
| `ECONNRESET` | `Connection reset by peer` | The connection existed and was torn down | The server process, a proxy or a firewall cutting idle flows |
| `ENOTFOUND` / `Name or service not known` | DNS lookup failed | The name did not resolve | DNS server, zone, search domain |

Two warnings. First, the words are not always exact across languages and drivers: a database driver may wrap the error in its own message ("could not connect to server"), so read the full message for the underlying code. Second, a **timeout is the least informative result**, because it can mean "dropped on the way there" or "dropped on the way back"; you need a capture to tell them apart (section 5.3).

### 4.3 The reachability checklist and its order

The order below goes from cheapest and most general to most specific, and it follows the path of the packet. Do not skip ahead to the layer you suspect; do the cheap checks first, because they eliminate whole families of causes in seconds.

| Step | Question | Command (Linux) | A good answer looks like |
|---|---|---|---|
| 1. DNS | Does the name resolve to the address I expect? | `dig +short db.brewbase.internal` or `getent hosts NAME` | One address, the database's address |
| 2. Route | Which interface and next hop will the packet use? | `ip route get 10.10.3.10` | `10.10.3.10 via 10.10.2.1 dev a-eth src 10.10.2.10` |
| 3. Cloud firewall | Is the request allowed in, and the reply allowed back? | provider console or CLI; in the lab `nft list ruleset` on the router | A rule for each direction (stateless) or a rule for the request (stateful) |
| 4. Host firewall | Does the server's own firewall accept the packet? | `sudo nft list ruleset`, `sudo ufw status` | Port 5432 allowed from the client's subnet |
| 5. Listening process | Is something listening on the right address and port? | `ss -ltnp` on the server | `10.10.3.10:5432` or `0.0.0.0:5432`, not `127.0.0.1:5432` |
| 6. End-to-end | Does a real connection work from the client's side? | `nc -vz 10.10.3.10 5432` | `succeeded` |

Step 6 is also your first step: you run the end-to-end test first to see the symptom, and last to prove the fix. The numbered steps in between are what you do while the test fails.

### 4.4 Faults hide each other

Real incidents often have more than one cause. If the client cannot route to the database at all, you never find out that the firewall also drops the reply, because no packet ever reaches the firewall. If the firewall drops the reply, you never find out that the database listens on the wrong address, because no handshake ever completes. This is why you **fix one thing, repeat the same test, and read the new symptom**. A change in the symptom is a progress signal: `ENETUNREACH` becoming `ETIMEDOUT` becoming `ECONNREFUSED` is a database client moving down the checklist.

The other rule: never "fix" a timeout by opening everything (`0.0.0.0/0` on all ports). It can make the symptom disappear while creating a security incident, and you will not know which rule mattered.

## 5. Architecture and working principles

### 5.1 The network under investigation

The lab network is the one from C16-L08 and C16-L09 with a data subnet added. Names are Linux network namespaces; the router namespace plays the cloud's virtual router and stateless firewall.

```text
host (198.51.100.1) -- c16-rtr  198.51.100.2/30 (uplink, NAT)
                        |-- r-web 10.10.1.1/24 -- c16-web 10.10.1.10   public subnet
                        |-- r-app 10.10.2.1/24 -- c16-app 10.10.2.10   private subnet, orders-api runs here
                        `-- r-db  10.10.3.1/24 -- c16-db  10.10.3.10   data subnet, database on port 5432
```

Rules in force when everything is healthy:

- `c16-app` has a default route via `10.10.2.1` (its router interface). The data subnet is not on-link for `c16-app`, so without a default route it cannot reach `10.10.3.0/24`.
- The router's stateless rule set allows `10.10.2.10` to `10.10.3.10` on TCP 5432, **and** the reply from `10.10.3.10` source port 5432 back to `10.10.2.10` on ports 32768-60999. Linux picks client source ports from `net.ipv4.ip_local_port_range`, which defaults to 32768-60999 (check with `sysctl net.ipv4.ip_local_port_range`).
- `c16-app` has a stateful host firewall: replies to connections it started are accepted automatically.
- The database listens on `10.10.3.10:5432` (or on `0.0.0.0`).

### 5.2 The three faults and the symptom each produces

| Fault | Layer | What the client sees | Evidence that proves it |
|---|---|---|---|
| A. The private subnet has lost its default route | Route | `ENETUNREACH` immediately (no wait) | `ip route get 10.10.3.10` prints `RTNETLINK answers: Network is unreachable`; `ip route` shows only the on-link `10.10.2.0/24` |
| B. The stateless rules lack the db-to-app reply rule | Cloud firewall | `ETIMEDOUT` after the connect timeout | `tcpdump` in the db namespace shows SYN in and a reply out (a reset while fault C is still present, a SYN-ACK once it is fixed); `tcpdump` in the app namespace shows SYN out and nothing back; the router ruleset has no rule with `tcp sport 5432` |
| C. The database listens on `127.0.0.1` only | Process | `ECONNREFUSED` immediately | `ss -ltn` in the db namespace shows `127.0.0.1:5432`; a `tcpdump` shows SYN in and RST out |

Notice that the three symptoms differ in two ways that you can feel at the keyboard: **timing** (A and C fail at once, B hangs until the timeout) and **the word**. Timing alone separates "a device said no" from "nobody said anything".

### 5.3 Where did the packet stop? Reading a capture

`tcpdump` shows packets on one interface in one namespace. Capturing at two points splits the path in half. For a TCP connection:

```text
client side (a-eth)                         server side (d-eth)
SYN         ->                              
                                            SYN       (arrives)
                                            SYN-ACK   (sent)
(nothing arrives)
```

How to read the combinations:

| Client side shows | Server side shows | Conclusion |
|---|---|---|
| SYN only, repeated | nothing | The request is dropped before it reaches the server: route, router, or request-direction firewall rule |
| SYN only, repeated | SYN, then SYN-ACK | The request arrives and the server answers; the **reply is dropped** on the way back: stateless reply rule, return route, or asymmetric routing |
| SYN, then RST | SYN, then RST | Server host answered "nobody listening": wrong bind address or port, or a REJECT rule |
| SYN, SYN-ACK, ACK, then data | the same | The network is fine; look at the application (credentials, TLS, protocol) |

This is the central diagnostic trick of the lesson: **a timeout is split into "request lost" and "reply lost" by looking at both ends.** It works the same in a real cloud if you can run `tcpdump` on both VMs.

### 5.4 Asymmetric routing and why replies get lost

If the request takes path X and the reply takes path Y, any device that tracks state (a stateful firewall, a NAT device) on path X will never see the reply and will drop it; any device on Y that has not seen the request will drop the reply as "invalid" too. Typical cloud causes are two route tables that disagree (one subnet sends traffic via a firewall appliance, the other bypasses it), a second network interface on a VM with its own default route, and VPN or peering routes that cover only one direction. The signature in a capture is "SYN arrives, SYN-ACK leaves, but the SYN-ACK is seen on a different interface or never arrives". The fix is to make both directions use the same stateful device, or to remove the stateful device from the path.

### 5.5 What a stateless rule actually matches

A stateless filter looks at each packet alone. The reply packet in our case has: source address `10.10.3.10`, source port `5432`, destination address `10.10.2.10`, destination port equal to the client's random port. The rule that allows it must therefore match **source port 5432 and a destination port range** that covers every port the client might have chosen. If the range is too small, some connections work and some time out, which is the worst kind of fault because it looks intermittent. In the lab the fault is simpler and deterministic: the reply rule is missing altogether.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named company.

**The route table that was edited for an experiment.** A team tested a new egress firewall by pointing the private subnet's default route to a test appliance, then removed the route instead of restoring it. Everything inside the subnet kept working (local routes), but every call to another subnet or to the internet failed with "network unreachable". The first clue was the immediate failure, not a wait. Prevention: route tables managed as code with review, and a post-change reachability test from each subnet.

**The ACL that nobody tested for replies.** A security engineer tightened a subnet network ACL to "only allow 5432 from the app subnet". Inbound connections to the database were allowed; the ACL on the database subnet had no outbound rule for the ephemeral range, so every handshake hung. Staging, which used a stateful security group only, never showed the fault. Prevention: the same rule model in staging and production; tests that include a real connection, not only a rule review.

**The database that listened on localhost.** A database was installed with its package default, which in many distributions listens on the loopback interface only. A VM image was promoted to production and the API in another subnet got "connection refused" while the cloud firewall allowed port 5432. The database team had always tested with a client on the same machine. Prevention: bind address as an explicit, reviewed setting, and acceptance tests that run from the client's subnet.

### 6.1 The cloud versions of your tools

In a real provider you often cannot run `tcpdump` on a managed service or on the virtual router, so the provider offers equivalents. Names and features change, so check the current documentation before relying on this table.

| Question | AWS | Azure | Google Cloud |
|---|---|---|---|
| Would a packet from A to B be allowed, and where would it stop? (static analysis of routes and rules, no traffic sent) | VPC Reachability Analyzer | Network Watcher: connection troubleshoot and IP flow verify | Network Intelligence Center: Connectivity Tests |
| What traffic was accepted or rejected, historically? | VPC Flow Logs | Virtual network flow logs (Network Watcher; older NSG flow logs are being phased out, check the announced dates) | VPC Flow Logs |
| Which rule decided? | Security group and network ACL rule evaluation; flow log action field (ACCEPT or REJECT) | Effective security rules on a network interface | Firewall rules logging and Firewall Insights |

A flow log record carries source, destination, ports, protocol, bytes and an accept or reject action. It answers "did the packet reach the filter and what did the filter decide", but it does **not** show payload and it arrives with a delay (minutes), so it is evidence for post-incident review more than for live debugging. A reachability analyser gives an answer before you send any traffic and names the first blocking component, which is very close to what you do by hand in this lesson. Both are previewed again in the provider courses (C17 to C19).

## 7. Technical demonstration

Commands are for Ubuntu 24.04 with `sudo`, run in the lab network from LAB11 (`c16-app`, `c16-rtr`, `c16-db` namespaces). `sudo ip netns exec NAME COMMAND` runs a command inside a namespace, which is how you "log in" to a subnet in this lab. The outputs below show the expected shape; exact spacing and counters will differ. They are written to match the lab design and were not captured from a real run by the course authors, so treat any difference in wording as normal and any difference in meaning as worth investigating.

### 7.1 Step 0: reproduce and name the symptom

```bash
sudo ip netns exec c16-app python3 ~/c16-lab11/files/orders_api.py
```

```text
orders-api: error: connect ENETUNREACH 10.10.3.10:5432
```

Write one sentence: "orders-api in the app subnet fails at once with a network-unreachable error when connecting to 10.10.3.10 port 5432." Instant failure plus that word says the client's own routing table is the first place to look.

### 7.2 Step 1 and 2: name, then route

The client uses an address, so DNS is not involved. (If it used a name, you would run `dig +short NAME` and compare the answer with the database's real address; an answer from a stale private zone is a classic cause.) Then the route:

```bash
sudo ip netns exec c16-app ip route get 10.10.3.10
sudo ip netns exec c16-app ip route
```

```text
RTNETLINK answers: Network is unreachable
10.10.2.0/24 dev a-eth proto kernel scope link src 10.10.2.10
```

`ip route get ADDRESS` asks the kernel what it would do with a packet for that address. The routing table has only the on-link route. There is no default route (`default via 10.10.2.1`), so nothing tells the host how to leave its own subnet. This is fault A. Fix at the source: in the lab you add it back; in a cloud you would fix the **route table** that the subnet is associated with.

```bash
sudo ip netns exec c16-app ip route add default via 10.10.2.1
sudo ip netns exec c16-app ip route get 10.10.3.10
sudo ip netns exec c16-app python3 ~/c16-lab11/files/orders_api.py
```

```text
10.10.3.10 via 10.10.2.1 dev a-eth src 10.10.2.10 uid 0
orders-api: error: connect ETIMEDOUT 10.10.3.10:5432
```

The symptom changed from instant failure to a three-second wait. That is progress: the packet now leaves the host. Do not stop; the service still fails.

### 7.3 Step 3: where does the packet stop? Capture at both ends

Open three terminals. In terminal 1, capture on the database side; in terminal 2, capture on the client side; in terminal 3, run the test.

```bash
# terminal 1
sudo ip netns exec c16-db tcpdump -ni d-eth -c 6 tcp port 5432
# terminal 2
sudo ip netns exec c16-app tcpdump -ni a-eth -c 6 tcp port 5432
# terminal 3
sudo ip netns exec c16-app python3 ~/c16-lab11/files/orders_api.py
```

Flags: `-n` shows numeric addresses (no DNS lookups that slow or confuse you), `-i` selects the interface, `-c 6` stops after six packets, and the trailing text is a capture filter.

```text
# terminal 1 (database side)
IP 10.10.2.10.41822 > 10.10.3.10.5432: Flags [S], seq 1021993856, win 64240, length 0
IP 10.10.3.10.5432 > 10.10.2.10.41822: Flags [R.], seq 0, ack 1021993857, win 0, length 0
IP 10.10.2.10.41822 > 10.10.3.10.5432: Flags [S], seq 1021993856, win 64240, length 0     (retransmission)
# terminal 2 (client side)
IP 10.10.2.10.41822 > 10.10.3.10.5432: Flags [S], seq 1021993856, win 64240, length 0
IP 10.10.2.10.41822 > 10.10.3.10.5432: Flags [S], seq 1021993856, win 64240, length 0     (retransmission)
```

Reading it with the table in 5.3: the SYN arrives at the database (terminal 1) and the database host answers (here with a reset, `Flags [R.]`, because fault C is still hiding behind this one), but the answer never appears at the client side (terminal 2). The request direction works; the **reply is lost between the data subnet and the app subnet**. Whatever the reply is (SYN-ACK or reset), a stateless filter without a reply rule drops it. The only device between them is the router with its stateless rules.

```bash
sudo ip netns exec c16-rtr nft list ruleset
```

```text
table inet c16acl {
  chain forward {
    type filter hook forward priority filter; policy drop;
    ...
    iifname "r-app" oifname "r-db" ip saddr 10.10.2.10 ip daddr 10.10.3.10 tcp dport 5432 accept
  }
}
```

The request rule exists; there is no rule for `iifname "r-db" oifname "r-app" ... tcp sport 5432 tcp dport 32768-60999`. This is fault B. The policy is `drop`, so the reply is silently discarded, which is exactly the timeout. Compare this with the lines for the web subnet, which do have reply rules; copying the pattern is the fix. In nftables you add a rule to a chain with `nft add rule inet c16acl forward ...`; the lab's `rules.sh` can also rebuild the whole set. After the fix, repeat the test.

```text
orders-api: error: connect ECONNREFUSED 10.10.3.10:5432
```

The word changed again: the SYN now reaches the database host and a reset comes back. The network path works end to end. What is left is the process layer.

### 7.4 Step 4 and 5: host firewall, then listening process

The host firewall of the database namespace is empty in this lab (nothing drops), so the check is quick:

```bash
sudo ip netns exec c16-db nft list ruleset
sudo ip netns exec c16-db ss -ltnp
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
LISTEN 0      5          127.0.0.1:5432      0.0.0.0:*     users:(("python3",pid=2417,fd=3))
```

`ss -ltnp` lists listening (`-l`) TCP (`-t`) sockets with numeric ports (`-n`) and the owning process (`-p`). The local address is `127.0.0.1`, the loopback address: only programs inside the same namespace can connect. This is fault C. The fix is a configuration change plus a restart. For a real PostgreSQL it is the `listen_addresses` setting; in the lab `dbctl.sh` plays that role:

```bash
sudo bash ~/c16-lab11/files/dbctl.sh restart --bind 10.10.3.10
sudo ip netns exec c16-db ss -ltn
sudo ip netns exec c16-app python3 ~/c16-lab11/files/orders_api.py
```

```text
LISTEN 0      5        10.10.3.10:5432      0.0.0.0:*
orders-api: wrote 5 orders to 10.10.3.10:5432
```

Choose the narrowest bind that works: the subnet address, not `0.0.0.0`, unless a firewall guarantees who can reach it. In a managed database service you cannot change the bind address; the provider's service is reachable only through the private address it gives you, and the equivalent of this fault is a security-group or private-endpoint rule.

### 7.5 What not to do

At each step above there was a faster, worse option: add `ip saddr 0.0.0.0/0 accept` to the router, run the database on `0.0.0.0` with no host firewall, or move the API into the data subnet. Each would have made `check.sh` pass for the wrong reason. The lab's check script includes a test that the app still cannot start connections to the web subnet, to catch exactly that. In production the same idea is a test that proves what must **not** be reachable.

## 8. Hands-on lab

**Lab C16-LAB11: Repair the broken Brewbase network** (about 105 minutes in total with this lesson, `full` automation, needs an Ubuntu 24.04 machine with sudo). It starts from a broken environment: `setup.sh` rebuilds the LAB08/LAB09 network with a data subnet and injects the three faults described in section 5.2.

1. Run `setup.sh` and confirm that `check.sh` fails.
2. Reproduce the symptom with `orders_api.py` and write one sentence about it.
3. Work down the checklist, fixing one fault at a time and repeating the same test after each fix.
4. Capture on both sides when you hit the timeout and say which half of the path is broken.
5. Write `incident-note.md` with the headings Symptom, Cause, Fix and Prevention.
6. Run `check.sh` until it prints only `PASS` lines, then `cleanup.sh`.

Full instructions, expected output and cleanup are in `labs/LAB11_Repair_The_Broken_Brewbase_Network/README.md`. The database and the client are small Python stand-ins so the lab needs no PostgreSQL installation; the faults are network faults and behave the same way. The namespace and nftables scripts were not executed on Linux by the authors; the Python stand-ins were run on loopback only.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Testing only from the server itself (`nc localhost 5432`) | Loopback bypasses the route, both firewalls and the bind address | Always test from the client's own subnet, with the same address the application uses |
| Fixing a timeout by opening a rule to `0.0.0.0/0` | The symptom vanishes, the exposure stays | Find the exact missing rule, scope it to the tier, and add a test that proves what stays blocked |
| Changing two things between tests | You cannot tell which change helped | One change, one repeat of the same test, one note |
| Reading "refused" as a firewall problem | A silent DROP gives a timeout; refusal means a host answered | Refused: check the listener and the bind address first (`ss -ltnp`) |
| Reading "timeout" as "the database is down" | A timeout cannot tell request loss from reply loss | Capture at both ends and use the table in 5.3 |
| Forgetting the reply direction on stateless rules | Network ACL style rules are per packet | Write the reply rule with source port and the ephemeral destination range |
| Too small an ephemeral range in a reply rule | Different clients choose ports from different ranges (Linux 32768-60999 by default; other systems differ) | Use the full range your clients use; check `sysctl net.ipv4.ip_local_port_range` |
| Checking the cloud firewall but not the host firewall | Two firewalls can both apply | Check both; the host firewall is `nft list ruleset` or `ufw status` |
| Trusting a green dashboard | A health check may test only the process, not the path from the client | Test the same path the client uses, from the client's subnet |
| Not writing the incident note | The next engineer repeats the work | Four headings, written while details are fresh |

**Quick reference: three commands that answer most questions**

```bash
ip route get ADDRESS          # which way would a packet go, and from which source address
ss -ltnp                      # who is listening, on which address and port
nc -vz ADDRESS PORT           # can a TCP connection be opened right now
```

## 10. Best practices

- **Method over intuition.** Run the six-step checklist in order. Your intuition is a hypothesis; the commands are the evidence.
- **Read the error word and the clock.** An instant failure and a three-second wait are different faults.
- **Capture at both ends** whenever you see a timeout.
- **Fix the source of truth** (route table, rule set, configuration file, template), not a hand edit on one machine that the next deployment will overwrite.
- **Prefer references over addresses** in rules (allow the app tier, not "10.10.2.10"), as in C16-L09, so a replaced instance does not break the rule.
- **Keep the same rule model in every environment.** If production uses stateless subnet rules, test them in staging.
- **Test what must stay blocked** as well as what must work.
- **Turn on flow logs for the sensitive subnets** (data, management) before you need them, and mind their cost and retention; logging all traffic everywhere can itself become a bill (see C16-L24).
- **Write the incident note** and put the prevention items in a tracker.

## 11. Knowledge check

Answers are in `exercises/L11_answers.md`.

1. **Multiple choice.** `orders-api` prints `connect ENETUNREACH 10.10.3.10:5432` immediately. Where do you look first? (a) The database's `listen_addresses`. (b) The route table of the client's subnet. (c) The database's host firewall. (d) The TLS certificate.
2. **Multiple choice.** A capture on the server shows a SYN arriving and a SYN-ACK leaving; a capture on the client shows only SYNs leaving. Which is the best conclusion? (a) The request is dropped. (b) The server is not listening. (c) The reply is dropped on the way back. (d) DNS is wrong.
3. **Conceptual.** Explain why fixing a missing default route can change the symptom from an instant error to a timeout, and why that is good news.
4. **Scenario.** A stateless subnet rule set allows TCP 5432 from the app subnet and has no outbound rule on the database subnet. Staging, which uses only security groups, works. Explain the difference and write the missing rule in words (source, destination, protocol, ports).
5. **Scenario.** `ss -ltn` on the database VM shows `127.0.0.1:5432`. The cloud firewall allows 5432 from the app subnet. What does the app see, what is the fix, and what must you also verify after the change?
6. **Practical.** Write the three commands, in order, that tell you whether a client in a private subnet has a usable path to `10.10.3.10:5432`, and what a healthy output looks like for each.
7. **Conceptual.** Name the provider tools that give the same evidence as a flow log and as a reachability analyser in AWS, Azure and Google Cloud, and say which one you can use before sending any traffic.
8. **Scenario.** Some connections from the app to the database work and some time out. The reply rule allows destination ports 49152-65535. What is happening and how do you prove it?

## 12. Practical assignment

**Assignment: write `reachcheck.sh`, a layered diagnostic script, and use it to explain a fault you did not see in the lab.**

1. Write `reachcheck.sh` (Bash) that takes a destination address and port and prints one line per layer, in order: name (optional argument), route (`ip route get`), TCP connection (`nc -vz -w 3`), and, when run on the server with a flag, the listening address (`ss -ltn`). Each line starts with `PASS` or `FAIL` and says what the result means. The script must stop at the first failing layer and print the likely next step.
2. Run it from the `c16-app` namespace on the repaired lab network (PASS everywhere) and on a network where you reintroduce one fault of your choice from section 5.2.
3. Choose a **fourth fault** that is not one of the three: for example a wrong subnet mask on the app interface, a second default route with a higher metric, or a REJECT rule instead of a DROP rule. Reproduce it, show the symptom, show which layer of your script reports it, and write an incident note.

**Acceptance criteria (testable):**

- On the healthy network the script prints `PASS` for route and connection and exits 0.
- With the route removed it prints a `FAIL` on the route line, does not run later checks and exits non-zero.
- With the listener on `127.0.0.1` the connection line reports `FAIL` with the word refused in the explanation.
- Your fourth fault has a captured symptom (command and output) and a fix; the incident note has the four headings and a Prevention section with at least two controls.
- The script uses no `0.0.0.0/0` shortcut and does not modify firewall rules.

Hints are in `exercises/L11_hints.md`; the reference solution is in `exercises/L11_solution.md`.

## 13. Lesson summary

- A reachability failure is solved by checking, in order: name, route, cloud firewall, host firewall, listening process, then an end-to-end test.
- The error word is evidence: `ENETUNREACH` points at the client's routes, `ETIMEDOUT` at a silent drop, `ECONNREFUSED` at a missing listener or a reject.
- A timeout is the least informative failure; split it by capturing at both ends and reading which packets arrive.
- Stateless filters need a reply rule with the source port and the full ephemeral range.
- A service bound to `127.0.0.1` is invisible from other hosts; use the narrowest address that works.
- Faults hide each other. Fix one, repeat the same test, read the new symptom.
- Never open everything to make a symptom vanish; prove what must stay blocked.
- Flow logs and reachability analysers are the provider equivalents of your captures and route checks; features and names change, so check current documentation.

## 14. Further learning

Optional. This lesson is complete without these.

- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): plain explanations of how connections, DNS and ports behave on the internet.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): design guidance, including network design and reliability patterns, to compare with this lab.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the operational excellence and reliability pillars discuss runbooks, testing and incident learning.
