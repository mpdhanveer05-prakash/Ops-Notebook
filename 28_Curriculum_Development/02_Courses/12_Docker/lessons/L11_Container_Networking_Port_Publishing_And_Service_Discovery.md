---
id: C12-L11
course: C12
module: C12-M4
title: Container networking, port publishing and service discovery
level: intermediate
type: mixed
estimated_minutes: 135
prerequisites: [C12-L06, C04-L09]
environment: local-containers
cost: "Free. Docker Engine, public images and a Linux machine or VM; no accounts."
tools: ["Ubuntu Server 24.04 LTS (VM, WSL2 or native)", "Docker Engine with the Compose v2 plugin", "curl", "nicolaka/netshoot (public image)"]
diagrams: [C12-D09]
labs: [C12-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Container networking, port publishing and service discovery

## 1. Lesson introduction

The Brewbase `orders-api` starts cleanly in its container, writes a log line saying it is listening, and then answers every readiness probe with an error: it cannot reach its cache. The same two containers worked on a developer's laptop yesterday. On the staging VM the developer started them with two separate `docker run` commands, and now three different things could be wrong. The containers might not share a network. The name `cache` might not resolve. Or the cache might be running but only listening on an address that other containers cannot reach.

A second, quieter problem sits next to it. To let a tester open the API in a browser, someone typed `-p 3000:3000`. That one flag made the API reachable from every machine that can reach the VM, and the host firewall, which the team believed was blocking everything but SSH, did not stop it.

Both problems come from the same gap: people use container networking without knowing what Docker builds underneath. This lesson opens the box. You will see that a container network is ordinary Linux networking (a network namespace, a virtual cable, a bridge, a few packet-filter rules and a small DNS server) and that once you know the parts, a failing connection becomes a short checklist instead of a mystery.

**The problem this lesson solves:** containers that cannot find or reach each other, ports that are exposed to more of the world than intended, and the lack of a method to tell those cases apart.

## 2. Prerequisites

- [C12-L06](L06_Diagnosing_Containers_That_Crash_Exit_Or_Hang.md): reading `docker logs`, `docker inspect` and exit states.
- [C04-L09](../../04_Networking/lessons/): what NAT and port forwarding do, and how a packet-filter rule matches and rewrites a packet.
- A Linux machine with Docker Engine (Ubuntu Server 24.04 in a VM, WSL2 or native) and the ability to run `docker` commands.

**Self-check:**

1. What does a DNAT rule change in a packet, and what does a MASQUERADE rule change? (DNAT rewrites the destination address and port, usually on the way in; MASQUERADE rewrites the source address to the outgoing interface's address, on the way out.)
2. What do the addresses `127.0.0.1` and `0.0.0.0` mean for a server socket? (Listening on `127.0.0.1` accepts only connections from the same machine; `0.0.0.0` accepts connections arriving on any IPv4 address of the machine.)
3. In a Linux system, which object gives a process its own set of network interfaces, routes and ports? (A network namespace.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain how the default bridge, user-defined bridges, the host network and the none network work at the Linux level.
2. Configure a user-defined network so that containers resolve each other by name through Docker's embedded DNS.
3. Trace a published port from the host interface through NAT rules to the container, and restrict it to localhost.
4. Diagnose connectivity failures between containers using netshoot, `docker inspect` and the host's packet-filter rules.

## 4. Conceptual explanation

### 4.1 What a container network is made of

A container does not get a virtual machine's network card. It gets a **network namespace**, a private copy of the kernel's network stack: its own interfaces, its own routing table, its own list of listening ports. Inside that namespace there is a loopback interface (`lo`, address `127.0.0.1`) and, if the container is attached to a network, an `eth0`.

That `eth0` is one end of a **veth pair**, a virtual Ethernet cable with two ends. One end sits inside the container's namespace and is called `eth0`. The other end stays in the host's namespace with a name like `vethab12cd3`, and is plugged into a **Linux bridge**, a virtual switch implemented by the kernel. Every container on that network is plugged into the same bridge, so frames flow between them exactly as they would between machines on one switch. The bridge itself has an address on the host (the gateway of the network) and the kernel routes between it and the rest of the world.

Three pieces turn this plumbing into something usable:

- **Addresses.** Docker assigns each network a subnet and each container an address from it. The addresses in this lesson (such as `172.18.0.2`) are typical of a fresh Docker install but are illustrative: read yours with `docker network inspect`.
- **NAT.** Container addresses are private. Outbound traffic is source-NATed (masqueraded) to the host's address; inbound traffic reaches a container only when you publish a port, which adds a destination-NAT rule.
- **Name resolution.** On user-defined networks Docker runs an embedded DNS server that answers for container names.

One idea explains most surprises: **`127.0.0.1` inside a container is the container itself.** A server inside container A that listens only on its own loopback cannot be reached by container B, because B's packets arrive on A's `eth0`, not on A's loopback. Likewise, "localhost" in the API's configuration means the API's own namespace, never the cache and never the host.

### 4.2 The network drivers

Docker implements networks through **drivers**. You choose one with `docker network create --driver <name>` or by the flag `--network` on `docker run`.

| Driver | What it does | Typical use |
|---|---|---|
| `bridge` | A Linux bridge on one host; containers on it can talk to each other; NAT to the outside | Default for single-host work; every Compose project network |
| `host` | No separate namespace: the container uses the host's network stack directly | Special cases such as a monitoring agent that needs the host's interfaces; no port publishing needed or possible, and no isolation |
| `none` | Only a loopback interface | Batch jobs that must not touch the network; building a network by hand |
| `macvlan` | Gives the container its own MAC address on a physical network so it looks like a separate machine on the LAN | Legacy applications that must appear as real hosts; needs switch and driver support |
| `ipvlan` | Like macvlan but containers share the parent interface's MAC address | Environments that limit MAC addresses per port |
| `overlay` | A virtual network spanning several Docker hosts (used by Swarm) | Multi-host clusters; mentioned only for orientation, orchestration is C15 |

This course uses `bridge` almost exclusively. The others you should recognise by name and purpose.

### 4.3 The default bridge and user-defined bridges

When you run a container without `--network`, it joins the **default bridge** network, named `bridge`, whose Linux bridge is called `docker0`. It is convenient and limited:

- Containers on it can reach each other by IP address, but **there is no name resolution between them**. The old `--link` flag existed to work around this; it is deprecated and you should not use it.
- All containers that use it share one network, so unrelated applications can reach each other's ports.
- Its settings are global and changing them means restarting the Docker daemon.

A **user-defined bridge**, created with `docker network create`, fixes those points:

- **Automatic DNS.** Containers resolve each other by container name and by **network alias**, through Docker's embedded DNS server, which every container on the network reaches at `127.0.0.11`.
- **Better isolation.** Only containers attached to the network can talk to each other; you build one network per application or per tier.
- **Hot attach and detach.** `docker network connect` and `docker network disconnect` add or remove a running container.
- **Per-network options**, such as the subnet, or IPv6.

Compose (the next lesson) always creates a user-defined bridge for a project, which is why services reach each other by service name without further setup.

A container can be attached to several networks at once. It then has one interface per network and can talk to the members of each; the web tier of Brewbase will sit on a front network, the data tier on a back network, and the API on both.

### 4.4 Service discovery with the embedded DNS server

On a user-defined network every container's `/etc/resolv.conf` points at `127.0.0.11`. That address is not a real machine: Docker intercepts traffic sent to it inside the container's namespace and answers from its own records. For a query it follows three rules:

1. If the name matches a container (its `--name`), a service name (in Compose), or a network alias on **a network that the asking container is also attached to**, the answer is that container's address on that network.
2. If several containers share an alias on the same network, the answer lists all their addresses, in rotating order (a simple form of DNS round robin).
3. Anything else (for example `example.com`) is forwarded to the DNS servers configured for the host or the daemon.

Two consequences matter in practice. First, name resolution is **per network**: a name that works for a container on network A does not exist for a container that is only on network B. Second, on the default bridge there is no such server, so `getent hosts cache` fails there even though the container is running.

An **alias** gives a container an additional name on one network. In the lab, the cache container is called `c12l11-cache`, but the API asks for `cache`. Adding `--network-alias cache` when attaching it makes that name resolve without renaming anything. Aliases are how the same container can be `cache` in the Brewbase network and `valkey` in another application's network.

### 4.5 Publishing ports

Containers on a bridge are private. To let something outside reach one, you **publish** a port with `-p` (or `ports:` in Compose). The forms to know:

| Flag | Meaning |
|---|---|
| `-p 8080:80` | Host port 8080 on **every** host IPv4 address forwards to container port 80. (Recent Docker versions also add the IPv6 equivalent; check with `docker port`.) |
| `-p 127.0.0.1:8080:80` | Only connections to the host's loopback address are forwarded. Other machines cannot connect. |
| `-p 192.168.10.5:8080:80` | Only connections to that one host address are forwarded. |
| `-p 80` | Container port 80 is published on a random free host port; `docker port` shows which. |
| `-P` | Every port the image declared with `EXPOSE` is published on a random host port. |
| `-p 5353:53/udp` | Publish a UDP port (the default protocol is TCP). |

`EXPOSE` in a Dockerfile only documents which port the application is expected to use. It opens nothing by itself. Containers on the same user-defined network can reach each other's ports whether or not they are exposed or published; publishing is only about traffic arriving from outside the network.

A published port is implemented in two layers. The kernel's packet filter has a **DNAT** rule: a packet arriving at the host on port 8080 has its destination rewritten to the container's address and port 80 and is forwarded across the bridge. Docker also normally starts a small helper process, `docker-proxy`, to serve connections that originate on the host itself to `localhost:8080`, a case where kernel NAT does not apply in the same way. You can see both: `docker port <container>` lists the mappings, `sudo iptables -t nat -S DOCKER` (or `sudo nft list ruleset`, depending on your Docker version and firewall backend) shows the DNAT rules, and `ss -ltnp` shows the listening sockets.

You cannot change the publishing of a running container. To change `-p`, you recreate the container.

### 4.6 Published ports and host firewalls

Here is the quiet problem from the introduction. Tools such as `ufw` and `firewalld` manage rules in the packet filter, but Docker also writes rules, and it writes them in chains that traffic reaches **before** the firewall tool's own rules. For forwarded traffic (which is what a published port becomes after DNAT), packets are matched by Docker's rules and accepted before `ufw` ever sees them. The result is that a port can be open to the network even though `ufw status` shows a policy of deny.

The risk is highest when someone publishes with a bare `-p 5432:5432` for a quick test and forgets it. Mitigations, from simplest to most involved:

1. **Do not publish what you do not need to.** Containers on the same network need no published ports to talk to each other. A database used only by the API needs none.
2. **Bind to the loopback address** (`-p 127.0.0.1:5432:5432`) when you need access from the host only, for example to connect with a local client.
3. **Put the public entry point behind a reverse proxy** and publish only that, on the interface you intend (C04 and C11 cover proxies and TLS).
4. **Add rules to the `DOCKER-USER` chain**, a chain Docker leaves for administrators and evaluates before its own rules, to restrict forwarded traffic (for example by source address). Docker documents this chain and promises not to overwrite it.
5. Disabling Docker's rule handling altogether (`"iptables": false` in the daemon configuration) is possible but breaks outbound NAT and name-based setups unless you write all rules yourself; it is not a beginner's fix.

Docker's behaviour here has been tightened in recent releases (for example, how unpublished container ports are exposed to other hosts, and an optional nftables backend), so state your Docker version when you diagnose a firewall question and read the networking pages of the documentation for that version. The principle does not change: **publishing is an explicit decision to expose a port, and the host firewall is not the control that reviews it.**

### 4.7 Reaching the host from a container

Sometimes a container must call a service on the host, for instance a database you run natively during development. `localhost` will not work: it is the container's own loopback. Options:

- On **Docker Desktop** the name `host.docker.internal` resolves to the host and works out of the box.
- On **Docker Engine for Linux** the name is not defined, but you can define it. The special value `host-gateway` stands for the host's gateway address on the bridge: `docker run --add-host=host.docker.internal:host-gateway ...`, or `extra_hosts: ["host.docker.internal:host-gateway"]` in Compose.
- The service on the host must listen on an address the bridge can reach (not only on `127.0.0.1`), and the host firewall must allow the connection from the container network.
- Alternatively `--network host` removes the separation entirely. Use it only when you understand that the container then shares the host's ports and interfaces.

### 4.8 IPv6 on user-defined networks

Docker networks are IPv4-only unless you enable IPv6 on the network. With a recent Docker Engine you create a dual-stack user-defined bridge by giving it an IPv6 subnet:

```bash
docker network create --ipv6 --subnet 172.30.0.0/24 --subnet fd00:d0c:1::/64 c12-dual
```

`fd00::/8` is the range for unique local addresses (private IPv6, the counterpart of the `10.x.x.x` ranges); the prefix above is an example, not a recommendation. Containers on this network then receive both an IPv4 and an IPv6 address, and the embedded DNS can return both kinds of record. Older Docker versions needed the daemon setting `"ipv6": true` and `"ip6tables": true` first; check the documentation for your version. IPv6 containers are not NATed in the same way as IPv4 ones, which makes the firewall question of section 4.6 matter even more.

### 4.9 The tools: netshoot, inspect and the packet filter

Most application images are small and contain no network tools: no `ping`, no `dig`, often no `curl`. Installing tools into a production image to debug it is the wrong fix. Instead run a **debugging container** that shares the target's network namespace:

```bash
docker run --rm -it --network container:orders-api nicolaka/netshoot
```

`nicolaka/netshoot` is a public image packed with `dig`, `curl`, `ss`, `tcpdump`, `nc`, `ip`, `traceroute` and similar tools. With `--network container:<name>` it sees exactly the interfaces, routes and DNS settings that the target sees, so "does the name resolve from the API's point of view?" has a direct answer. You may also attach it to a network by name (`--network brewbase`) to test from a neutral position.

The other two tools are on the host: `docker inspect` (what Docker believes about the container's networks, addresses, aliases and published ports) and the packet filter (what the kernel will actually do with a packet). When they disagree, the kernel wins.

## 5. Architecture and working principles

### 5.1 The picture

```mermaid
%% C12-D09 Bridge network with veth pairs, NAT and embedded DNS
%% Used in: C12-L11. Alt text: A host with one physical interface and a Linux bridge for a user-defined network; two containers connect to the bridge through veth pairs, a NAT table forwards published port 8080 to the API container, and each container asks Docker's embedded DNS at 127.0.0.11 to resolve the other container by name.
flowchart LR
    client["Client on the LAN or on localhost"] -->|"TCP to host port 8080"| eth0
    subgraph host["Linux host (network namespace of the host)"]
        eth0["eth0 (host interface)"]
        nat["NAT table: DNAT host:8080 to api:3000, MASQUERADE for outbound traffic"]
        br["Linux bridge br-xxxx (the gateway, illustrative 172.18.0.1)"]
        dockerd["dockerd embedded DNS server"]
        eth0 --> nat --> br
        subgraph apins["Container api (own network namespace)"]
            apiif["eth0 (illustrative 172.18.0.2)"]
            apires["resolver 127.0.0.11"]
        end
        subgraph cachens["Container cache (own network namespace)"]
            cacheif["eth0 (illustrative 172.18.0.3)"]
        end
        br ---|"veth pair"| apiif
        br ---|"veth pair"| cacheif
        apires -.->|"query: cache?"| dockerd
        dockerd -.->|"answer: 172.18.0.3"| apires
        apiif -->|"TCP to cache:6379 through the bridge"| cacheif
    end
    br -->|"outbound via MASQUERADE"| internet["Internet"]
    classDef ns fill:#e0f2fe,stroke:#075985,color:#1c1917
    classDef kernel fill:#fef3c7,stroke:#92400e,color:#1c1917
    class apins,cachens ns
    class nat,br kernel
```

*Figure C12-D09. One user-defined bridge network on one host. The addresses are illustrative.*

How to read it:

1. A client connects to the host on port 8080. The packet arrives on the host interface.
2. The NAT table rewrites its destination to the API container's address and port (DNAT). This is the published port.
3. The kernel routes the packet to the bridge, which forwards it through the veth pair into the API container's namespace, where the process listening on port 3000 receives it.
4. The API wants the cache. Its resolver is `127.0.0.11`; the query goes to Docker's embedded DNS, which answers with the cache container's address on this network.
5. The API connects to that address. The frame crosses the bridge and arrives through the second veth pair at the cache container. No NAT is involved between containers on the same network, and no published port is needed.
6. Outbound traffic from a container to the internet is routed to the bridge's address and source-NATed (masqueraded) to the host's address on the way out.

*Alt text: A host with one physical interface and a Linux bridge for a user-defined network; two containers connect to the bridge through veth pairs, a NAT table forwards published port 8080 to the API container, and each container asks Docker's embedded DNS at 127.0.0.11 to resolve the other container by name.*

### 5.2 What you can see on the host

The plumbing is visible with ordinary Linux tools. These commands are read-only.

```bash
ip -br addr                  # docker0 and one br-... interface per user-defined network, plus vethXXXX interfaces
ip -br link show type bridge # the bridges
bridge link                  # which veth interfaces are plugged into which bridge
ip route                     # one route per Docker network, via its bridge
sudo iptables -t nat -S DOCKER        # DNAT rules for published ports (or: sudo nft list ruleset)
sudo iptables -t nat -S POSTROUTING   # MASQUERADE rules for outbound traffic
```

The matching view from inside a container (through netshoot or `docker exec` when `ip` exists in the image):

```bash
ip addr show eth0            # the container end of the veth pair, with its address
ip route                     # default route via the bridge's address
cat /etc/resolv.conf         # nameserver 127.0.0.11 on user-defined networks
ss -ltn                      # which ports are listening, and on which address
```

### 5.3 Name resolution, step by step

When the API container resolves `cache`:

1. The C library reads `/etc/resolv.conf` and sends the query to `127.0.0.11:53`.
2. Docker's DNS code, running in the daemon but answering inside the container's namespace, looks up `cache` among the names and aliases of the networks that this container is attached to.
3. A match returns the address on the shared network. No match for a name without a dot forwards the query to the external resolvers, which normally answer "not found", and the application reports "Name or service not known" or "Temporary failure in name resolution".

Because the lookup is limited to the asker's own networks, "the container exists and is healthy" and "the name resolves" are separate facts. Always check name and network together.

### 5.4 The three questions behind every connectivity failure

For a failure of the form "A cannot reach B", ask in this order. The order matters because each answer narrows the next.

1. **Name.** Does the name A uses resolve from inside A's namespace? (`getent hosts cache`, or `dig cache` in netshoot.) If not: wrong name, no alias, or A and B share no user-defined network.
2. **Route.** Given B's address, can A open a connection? (`nc -zv <address> 6379`, `curl`.) If the packet does not arrive: different networks, a firewall rule, or a wrong address.
3. **Listener.** Is B's process listening on an address that A's traffic arrives on? (`ss -ltn` inside B's namespace.) If B listens only on `127.0.0.1`, A gets "connection refused" even though the name and route are fine.

A failed name gives "not found"; a missing route gives a timeout; a missing listener gives an immediate "connection refused". Those three symptoms point at the three questions, and they are the most useful clue before you run any tool.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named companies.

**The cache that was only "localhost".** A team starts Valkey in a container for local development with the configuration copied from a native install, where `bind 127.0.0.1` was a sensible safety default. On a native host that setting protects the service. In a container it makes the service unreachable from any other container: the process listens only on its own loopback. The fix is to listen on the container's own address (or all addresses) and rely on the network, not the bind address, to decide who may connect, while never publishing the port beyond the host.

**The database open to the office.** A developer publishes PostgreSQL as `-p 5432:5432` to use a graphical client and leaves it running on a shared test VM. The VM has a firewall policy of "deny incoming", but the published port is reachable from the whole office network, protected only by a weak password. The corrections are the loopback binding (`127.0.0.1:5432:5432`), an SSH tunnel for remote access, or no publishing at all with the client run inside the network.

**Two applications, one default bridge.** Two unrelated services run on the default bridge of a build server. One has a debugging endpoint that is not meant to leave its own stack; the other, being on the same network, can call it. Separate user-defined networks per application remove the path, and also give each the DNS names its configuration expects.

**The staging name that resolved to production.** A configuration used the name `db` for the database. In staging, a container with the alias `db` existed on the network, but a developer's laptop on the same VPN also had a DNS entry called `db` in the office resolver, and a container on the default bridge (without embedded DNS) resolved the office name instead. The lesson is to keep application names inside user-defined networks, where the embedded DNS answers first, and to name things unambiguously.

## 7. Technical demonstration

Everything below is for **Linux with Docker Engine** (Ubuntu Server 24.04 in a VM, WSL2 or native). The command outputs are **illustrative**: they show the shape of what you will see, and addresses, interface names and identifiers will differ on your machine. They were not captured from a run during authoring (the authoring machine had no Docker), so treat any difference in wording between versions as normal and read the explanation, not the exact text.

### 7.1 The default bridge has no names

```bash
docker run -d --name cache1 valkey/valkey:8
docker run --rm valkey/valkey:8 valkey-cli -h cache1 ping
```

```text
Could not connect to Valkey at cache1:6379: Name or service not known
```

Both containers are on the default bridge, and nothing there resolves `cache1`. By address it works:

```bash
IP=$(docker inspect -f '{{.NetworkSettings.IPAddress}}' cache1)
docker run --rm valkey/valkey:8 valkey-cli -h "$IP" ping
```

```text
PONG
```

(`.NetworkSettings.IPAddress` is the address on the default bridge; for user-defined networks use `.NetworkSettings.Networks.<name>.IPAddress`.) Remove the test container with `docker rm -f cache1`.

### 7.2 A user-defined network gives names

```bash
docker network create brewbase-net
docker run -d --name cache --network brewbase-net valkey/valkey:8
docker run --rm --network brewbase-net valkey/valkey:8 valkey-cli -h cache ping
```

```text
PONG
```

Now inspect what Docker built:

```bash
docker network inspect brewbase-net --format '{{range .Containers}}{{.Name}} {{.IPv4Address}}{{"\n"}}{{end}}'
docker network inspect brewbase-net --format '{{(index .IPAM.Config 0).Subnet}} gateway {{(index .IPAM.Config 0).Gateway}}'
```

```text
cache 172.18.0.2/16
172.18.0.0/16 gateway 172.18.0.1
```

On the host, the bridge and the cable:

```bash
ip -br addr | grep -E 'br-|veth'
bridge link
```

```text
br-3f9c1a2b7d10  UP   172.18.0.1/16
veth5c1e2a7@if2  UP
5: veth5c1e2a7@if2: <BROADCAST,MULTICAST,UP,LOWER_UP> ... master br-3f9c1a2b7d10 ...
```

The `master br-...` text tells you the veth is plugged into that bridge. (`@if2` names the interface index at the other end, inside the container.)

### 7.3 Aliases and a second network

```bash
docker network create brewbase-back
docker network connect --alias valkey brewbase-back cache
docker run --rm --network brewbase-back valkey/valkey:8 valkey-cli -h valkey ping
docker run --rm --network brewbase-net  valkey/valkey:8 valkey-cli -h valkey ping
```

```text
PONG
Could not connect to Valkey at valkey:6379: Name or service not known
```

The alias `valkey` exists only on `brewbase-back`. A container that is only on `brewbase-net` does not see it, which is the "name resolution is per network" rule at work. `docker inspect cache` now lists two networks; the container has two interfaces.

### 7.4 Resolving from the asker's point of view

```bash
docker run -d --name api --network brewbase-net python:3.12-slim sleep 3600
docker run --rm -it --network container:api nicolaka/netshoot
```

Inside the netshoot shell (it sees the API container's namespace):

```bash
cat /etc/resolv.conf
getent hosts cache
dig +short cache
ip addr show eth0
ip route
ss -ltn
```

```text
nameserver 127.0.0.11
options ndots:0
172.18.0.2      cache
172.18.0.2
...
default via 172.18.0.1 dev eth0
172.18.0.0/16 dev eth0 proto kernel scope link src 172.18.0.3
```

Type `exit` to leave. The point is the method: one extra container, no change to the application image, and the DNS and route information you need.

### 7.5 The three failure symptoms

Reproduce each of the three questions of section 5.4 with the Valkey cache:

```bash
# 1. Name: wrong network (the asker is on the default bridge)
docker run --rm valkey/valkey:8 valkey-cli -h cache ping
# 2. Route: right address, no path (different user-defined network)
docker run --rm --network brewbase-back valkey/valkey:8 valkey-cli -h 172.18.0.2 ping
# 3. Listener: reachable but bound to loopback only
docker run -d --name cache-local --network brewbase-net valkey/valkey:8 valkey-server --bind 127.0.0.1
docker run --rm --network brewbase-net valkey/valkey:8 valkey-cli -h cache-local ping
```

```text
Could not connect to Valkey at cache:6379: Name or service not known
Could not connect to Valkey at 172.18.0.2:6379: Connection timed out
Could not connect to Valkey at cache-local:6379: Connection refused
```

"Not known", "timed out" and "refused" correspond to name, route and listener. The second command is the case where the target is on a different bridge: Docker isolates user-defined networks from each other, and the packet is dropped, so the client waits (press Ctrl+C rather than waiting for the operating system's own timeout). (The wording and the length of the wait vary; if your Compose or Docker version reports "No route to host" the meaning is the same.) Run `docker rm -f cache-local` afterwards.

### 7.6 Publishing and restricting a port

```bash
docker run -d --name web1 -p 8080:80 nginx:1.27-alpine
docker run -d --name web2 -p 127.0.0.1:8081:80 nginx:1.27-alpine
docker port web1
docker port web2
ss -ltn | grep -E ':808[01]'
```

```text
80/tcp -> 0.0.0.0:8080
80/tcp -> [::]:8080
80/tcp -> 127.0.0.1:8081
LISTEN 0 4096   0.0.0.0:8080 ...
LISTEN 0 4096 127.0.0.1:8081 ...
```

`web1` is reachable on every host address; `web2` only on loopback. From another machine on the network, `curl http://<host-ip>:8080` succeeds and `curl http://<host-ip>:8081` fails. Now the NAT rules:

```bash
sudo iptables -t nat -S DOCKER | grep -E '808[01]'
```

```text
-A DOCKER ! -i docker0 -p tcp -m tcp --dport 8080 -j DNAT --to-destination 172.17.0.2:80
-A DOCKER -d 127.0.0.1/32 ! -i docker0 -p tcp -m tcp --dport 8081 -j DNAT --to-destination 172.17.0.3:80
```

The second rule has `-d 127.0.0.1/32`: the restriction is a match on the destination address. (On systems whose Docker uses the nftables backend, look at `sudo nft list ruleset` instead; the structure is the same: a destination match and a DNAT target.) Remove the test containers with `docker rm -f web1 web2`.

### 7.7 A published port and the host firewall

On a host where `ufw` is active with the default policy of deny incoming:

```bash
sudo ufw status verbose | head -3
docker run -d --name web3 -p 8082:80 nginx:1.27-alpine
# from another machine:  curl -m 3 http://<host-ip>:8082
```

```text
Status: active
Default: deny (incoming), allow (outgoing), disabled (routed)
```

Run from another machine, the `curl` is likely to return the nginx welcome page, even though no `ufw allow 8082` rule exists, because the forwarded packet is accepted by Docker's rules first. If it does not on your host, your Docker version or firewall backend handles it differently. That is itself the lesson: **check from outside, do not assume the firewall policy applies.** Remove `web3`, and republish with `-p 127.0.0.1:8082:80` whenever the exposure is not intended.

### 7.8 Reaching a service on the host

```bash
python3 -m http.server 9000 --bind 0.0.0.0 &
docker run --rm --add-host=host.docker.internal:host-gateway curlimages/curl:8.10.1 -s -o /dev/null -w '%{http_code}\n' http://host.docker.internal:9000/
kill %1
```

```text
200
```

On Docker Desktop the `--add-host` flag is not needed. If you had started the Python server with `--bind 127.0.0.1`, the container's request would be refused, for the listener reason of section 5.4.

### 7.9 A dual-stack network

```bash
docker network create --ipv6 --subnet 172.30.0.0/24 --subnet fd00:d0c:1::/64 c12-dual
docker run --rm --network c12-dual alpine ip -br addr show eth0
```

```text
eth0@if12  UP  172.30.0.2/24 fd00:d0c:1::2/64
```

Clean up everything from this section with `docker rm -f cache api; docker network rm brewbase-net brewbase-back c12-dual` (remove containers first, because a network with attached containers cannot be removed).

**Common errors in this section.**

- `Error response from daemon: network brewbase-net not found`: you removed it earlier or mistyped it; `docker network ls` lists what exists.
- `Error response from daemon: Conflict. The container name "/cache" is already in use`: remove or rename the old container.
- `docker: Error response from daemon: driver failed programming external connectivity ... Bind for 0.0.0.0:8080 failed: port is already allocated`: another program or container uses that host port; find it with `ss -ltnp` or `docker ps`.
- `network ... has active endpoints`: a container is still attached; `docker network inspect` lists it.
- In netshoot, `dig: command not found` means you are in a different image: check that you started `nicolaka/netshoot` (the tools are part of that image).

## 8. Hands-on lab

**C12-LAB11: Break the machine: the API cannot reach its cache** (tier: local-containers, free, about 45 to 60 minutes, broken start). Full instructions: `labs/LAB11_Break_The_Machine_The_API_Cannot_Reach_Its_Cache/README.md`.

Summary: a script starts a stand-in `orders-api` and a Valkey cache with three seeded faults: the containers are on different networks, the hostname the API uses exists only if a network alias is set, and Valkey listens only on `127.0.0.1` inside its container. You find each one with `docker logs`, `docker inspect`, `docker network inspect` and netshoot, restore `/readyz` to HTTP 200, and then republish the API port as `127.0.0.1` only. `check.sh` confirms the 200, the loopback-only binding, and (where the machine has a non-loopback address) that the port does not answer on it.

Quick start (Linux with Docker):

```bash
cd labs/LAB11_Break_The_Machine_The_API_Cannot_Reach_Its_Cache
bash setup.sh        # starts the broken system; /readyz returns 503
bash check.sh        # FAIL lines until you have repaired it
```

`bash solution.sh` shows one reference repair; use it after your own attempt. `bash cleanup.sh` removes everything the lab created.

**Honest status.** The lab scripts were written and syntax-checked (`bash -n`) on a machine without Docker; the stand-in `api.py` was tested against a fake cache. The `docker` commands in the lab have not been executed yet. Expect to fix small details (for example, an image tag) if your first run reveals any, and report them.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to check and fix |
|---|---|---|
| `Name or service not known` for another container | Asker and target share no user-defined network, or the name is neither a container name nor an alias | `docker inspect -f '{{json .NetworkSettings.Networks}}'` on both; `docker network connect --alias <name> <net> <container>` |
| Works by IP, not by name, on the default bridge | The default bridge has no embedded DNS | Use a user-defined network (always, in Compose) |
| Connection **timed out** between containers | Different networks, or a firewall/NAT rule drops it | Attach both to one network; check `docker network inspect` membership |
| Connection **refused** though name and route work | Server listens on `127.0.0.1` inside its own container, or the process is not running | `ss -ltn` in the target's namespace; set the listen address to all interfaces (`0.0.0.0`) |
| App works from the host with `localhost:8080` but not from other machines (or the reverse) | Port bound to `127.0.0.1` on the host (or published on all interfaces) | `docker port <c>`, `ss -ltn` on the host |
| Container cannot reach `localhost:5432` that is a database on the host | `localhost` is the container itself | Use `host.docker.internal` (with `host-gateway` on Linux) and make the host service listen on a reachable address |
| Port is exposed to the office network despite `ufw` | Published ports bypass host firewall tools | Bind to `127.0.0.1`, publish less, or add `DOCKER-USER` rules; test from another machine |
| `port is already allocated` | The host port is in use | `ss -ltnp`; choose another host port |
| Changed `-p` but nothing changed | Published ports cannot be edited on a running container | Recreate the container with the new flag |
| Containers on two Compose projects cannot see each other | Each project has its own network | Attach them to a shared external network, deliberately |
| A name resolves to an unexpected address | Another container holds the same alias, or the name was resolved from the other side of a second network | `docker network inspect` for aliases; use `dig` in netshoot to see all answers |
| Name resolution is slow or fails intermittently | External resolver unreachable from the container | Test `dig example.com` in netshoot; check the daemon's DNS settings |

**Debugging order:** symptom (not known / timed out / refused) -> name -> route -> listener -> published port -> host firewall. Write down what you saw at each step; you will need it for the incident notes in lesson C12-L15.

## 10. Best practices

- One user-defined network per application; separate front and back networks when a tier should not be reachable from outside (a database does not need to see the web server).
- Refer to services by name and let the embedded DNS answer; never hard-code container IP addresses, which change when containers are recreated.
- Publish only what the outside world needs, and bind to `127.0.0.1` whenever the audience is the host itself. Review every `-p` and `ports:` line like a firewall rule, because it is one.
- Do not depend on the host firewall to protect published ports; test exposure from another machine.
- Make servers listen on all interfaces **inside** the container (`0.0.0.0`) and control access with networks and publishing instead.
- Keep production images small and free of network tools; debug with a netshoot container attached to the target's namespace.
- Avoid `--network host` unless you can name the reason; avoid `--link`, which is deprecated.
- For a cache or database used by one application, publish nothing at all.
- Record the addresses you rely on as variables or names in configuration, not as literals in code.

## 11. Knowledge check

Answers are in `exercises/L11_answers.md`.

1. **(Multiple choice)** Two containers run on the default `bridge` network. From the first, `getent hosts second` fails, but `ping <address of second>` works. What is the cause?
   a) the second container is unhealthy  b) the default bridge has no embedded DNS for container names  c) the first container needs `-p`  d) the bridge's MTU is too small

2. **(Multiple choice)** What does `docker run -p 127.0.0.1:8080:80 nginx:1.27-alpine` do?
   a) publishes container port 80 on host port 8080 for every host address  b) publishes it only on the host's loopback address  c) publishes host port 80 on container port 8080  d) opens port 8080 in the host firewall for the office network

3. **(Conceptual)** Describe, using the words namespace, veth pair and bridge, how two containers on one user-defined network exchange a packet. Does the packet pass through NAT? Why or why not?

4. **(Scenario)** The API reports (a) `Name or service not known`, (b) `Connection timed out`, (c) `Connection refused`, when it connects to the cache in three different incidents. For each, say which of the three questions (name, route, listener) is answered "no" and name the first command you would run.

5. **(Predict the output)** Given:
   ```bash
   docker network create n1 && docker network create n2
   docker run -d --name db --network n1 valkey/valkey:8
   docker network connect --alias store n2 db
   docker run --rm --network n2 valkey/valkey:8 valkey-cli -h store ping
   docker run --rm --network n2 valkey/valkey:8 valkey-cli -h db ping
   docker run --rm --network n1 valkey/valkey:8 valkey-cli -h store ping
   ```
   What does each of the last three commands print (or fail with), and why?

6. **(Scenario)** A server runs `ufw` with the policy "deny incoming". A developer starts PostgreSQL with `-p 5432:5432`. A colleague on the office network connects to it. Explain how this is possible and give three different ways to remove the exposure, from the simplest.

7. **(Practical)** The container `c12l11-cache` runs on the network `c12l11-back`, but the API asks for the host name `cache`. Write the commands that make the name resolve **without** renaming or recreating the container. (Hint: the container is attached to the network already.)

8. **(Multiple choice)** Which network setting fits a batch container that must have no network access at all?
   a) `--network bridge`  b) `--network host`  c) `--network none`  d) `--network macvlan`

9. **(Conceptual)** On Docker Engine for Linux, a container must call a service running natively on the host. Why does `localhost` not work, what do you configure instead, and what must be true of the host service?

10. **(Predict the output)** You run `docker port web` and see `80/tcp -> 0.0.0.0:8080`. You then run `curl http://127.0.0.1:8080` on the host and from a second machine `curl http://<host-ip>:8080`. Which succeed, and which command would you use to restrict the published port to the first case? Can you change it on the running container?

## 12. Practical assignment

**Scenario.** Brewbase's on-call engineer has handed over the `orders-api` and its cache on a staging VM. The API is unready, and a security reviewer has also noticed that its port can be reached from the whole office network. Complete **C12-LAB11** and write up what you found.

**Requirements.**

1. `curl -i http://127.0.0.1:18080/readyz` returns HTTP 200 with the JSON body showing the cache answers `PONG`.
2. The API and the cache share the user-defined network `c12l11-back`, and the name `cache` resolves from the API container (show the output of `getent hosts cache` run in a netshoot container that shares the API's namespace).
3. Valkey is reachable on the container network and has not been made reachable from outside the host.
4. `docker port c12l11-api` shows the mapping on `127.0.0.1` only, and the DNAT rule (iptables or nftables) for that port contains the loopback address; paste the rule line in `notes.md`.
5. `~/c12-lab11/notes.md` names the three original faults, the evidence for each (the exact command and the line of output that revealed it), and the order in which you fixed them; it explains in one paragraph why a host firewall such as `ufw` would not have blocked the original publication.
6. `bash check.sh` prints PASS for every check.

Acceptance: all `check.sh` checks pass, the notes give a command and an output line for each fault, and the firewall paragraph states the mechanism (Docker's own rules are evaluated before the firewall tool's rules for forwarded traffic) and one mitigation. Hints: `exercises/L11_hints.md`. Reference solution: `exercises/L11_solution.md`.

## 13. Lesson summary

- A container's network is a namespace; its `eth0` is one end of a veth pair whose other end is plugged into a Linux bridge. Containers on one bridge talk without NAT; the outside world is reached through masquerading.
- The default bridge has no name resolution; user-defined bridges have Docker's embedded DNS at `127.0.0.11`, which answers for container names and aliases on the networks the asker belongs to.
- `127.0.0.1` inside a container is the container. A server must listen on `0.0.0.0` (inside its container) to be reachable from other containers.
- `-p` creates a DNAT rule (and usually a proxy). `-p 127.0.0.1:h:c` restricts it to loopback. Published ports are reachable even when a host firewall tool says "deny": check from another machine and bind or publish deliberately.
- Failure symptoms map to questions: "not known" is the name, "timed out" is the route, "refused" is the listener.
- Debug with `docker inspect`, `docker network inspect`, a netshoot container sharing the target's namespace, and the host's NAT rules; do not install tools into production images.
- `host.docker.internal` (with `host-gateway` on Linux) reaches the host; IPv6 is enabled per user-defined network.

**Next:** C12-L12 keeps the data that these containers produce: volumes, bind mounts and tmpfs, with PostgreSQL as the example.

## 14. Further learning

All optional.

- **Docker documentation** (Docker Inc.): the networking and "published ports and firewalls" pages describe the behaviour of your Docker version precisely; read them for the version you run. https://docs.docker.com/
- **iximiuz Labs** (Ivan Velichko): hands-on playgrounds and articles on container networking, including how bridges, veth pairs and NAT fit together (freemium). https://labs.iximiuz.com/
