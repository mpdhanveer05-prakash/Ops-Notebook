# C16-LAB08 Build a miniature VPC with network namespaces

> Lesson: [C16-L08 Virtual networks, subnets and routing from first principles](../../lessons/L08_Virtual_Networks_Subnets_And_Routing_From_First_Principles.md) · Tier: `local-vm` · Cost: free · About 150 minutes · Status: draft

## Objective

Build, with Linux network namespaces, the same pieces a cloud VPC gives you: a public subnet (`web`), a private subnet (`app`), a router with a route table, and NAT. Prove that web is reachable from the host, that app reaches the "internet" only through NAT, and that the host cannot reach app. Also deliver a CIDR plan for Brewbase dev, staging and production that passes the checker.

## Environment and cost

An Ubuntu 24.04 VM (Multipass, VirtualBox, Hyper-V or a physical machine) with root (`sudo`). Linux only: network namespaces do not exist on macOS or Windows, so use the VM. Free. Internet access is needed once if `iproute2`, `nftables`, `curl` or `python3` are missing (`setup.sh` installs them with `apt`).

**Authoring note:** the scripts in this lab were syntax-checked and the CIDR checker was run, but the namespace commands were written on a machine without Linux namespaces and have not been executed. If a command behaves differently on your VM, treat that as a finding and tell the course maintainers.

## Prerequisites

C16-L08 read; C04-L24 (the namespace toolkit idea) and C04-L05 (subnetting). A VM from C16-L05 is fine.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Ubuntu | 24.04 LTS | reference platform |
| iproute2 (`ip`) | the version in Ubuntu 24.04 | namespaces, veth, routes |
| nftables (`nft`) | the version in Ubuntu 24.04 | NAT and one forwarding rule |
| curl, Python 3 | any | test clients; `python3 -m http.server` is the stand-in "web", "orders-api" and "internet" |

## What you will build (sketch)

```text
host "internet" 198.51.100.1/30 --[h-up|r-up]-- c16-rtr 198.51.100.2/30
                                                 |-- r-web 10.10.1.1/24 -- c16-web 10.10.1.10  (public: routable)
                                                 `-- r-app 10.10.2.1/24 -- c16-app 10.10.2.10  (private: masqueraded)
```

198.51.100.0/24 is a documentation range (RFC 5737), safe to use as a pretend internet. 10.10.0.0/16 is the Brewbase dev block in the sample CIDR plan.

## Steps

All commands run in the VM. Run `bash setup.sh` first (installs tools, copies `netlab.sh` and `cidrcheck.py` to `~/c16-lab08`). You may type Steps 2-6 by hand (recommended, that is the lesson) or run `sudo bash ~/c16-lab08/netlab.sh up` to get the finished network and then read the commands in the script.

### Step 1: plan the addresses

Before typing anything, write down in your notes which address each interface gets and which routes each namespace needs. The sketch above is the answer; the point is to predict the routes. Which namespace needs a default route? Which one needs forwarding enabled?

### Step 2: create the namespaces

```bash
sudo ip netns add c16-web; sudo ip netns add c16-app; sudo ip netns add c16-rtr
for n in web app rtr; do sudo ip netns exec c16-$n ip link set lo up; done
ip netns list
```

Expected: three lines, each starting with `c16-`.

### Step 3: wire the router to the host, web and app

```bash
# host <-> router uplink
sudo ip link add h-up type veth peer name r-up
sudo ip link set r-up netns c16-rtr
sudo ip addr add 198.51.100.1/30 dev h-up && sudo ip link set h-up up
sudo ip netns exec c16-rtr ip addr add 198.51.100.2/30 dev r-up
sudo ip netns exec c16-rtr ip link set r-up up
# router <-> web (public subnet)
sudo ip link add r-web type veth peer name w-eth
sudo ip link set r-web netns c16-rtr; sudo ip link set w-eth netns c16-web
sudo ip netns exec c16-rtr ip addr add 10.10.1.1/24 dev r-web; sudo ip netns exec c16-rtr ip link set r-web up
sudo ip netns exec c16-web ip addr add 10.10.1.10/24 dev w-eth; sudo ip netns exec c16-web ip link set w-eth up
# router <-> app (private subnet)
sudo ip link add r-app type veth peer name a-eth
sudo ip link set r-app netns c16-rtr; sudo ip link set a-eth netns c16-app
sudo ip netns exec c16-rtr ip addr add 10.10.2.1/24 dev r-app; sudo ip netns exec c16-rtr ip link set r-app up
sudo ip netns exec c16-app ip addr add 10.10.2.10/24 dev a-eth; sudo ip netns exec c16-app ip link set a-eth up
```

Why: a veth pair is a virtual cable; one end goes into each namespace. The router namespace is the subnet's gateway, like the `.1` address the cloud reserves for you.

### Step 4: routes and forwarding

```bash
sudo ip netns exec c16-web ip route add default via 10.10.1.1
sudo ip netns exec c16-app ip route add default via 10.10.2.1
sudo ip netns exec c16-rtr sysctl -w net.ipv4.ip_forward=1
sudo ip route add 10.10.1.0/24 via 198.51.100.2        # host: "internet" route to the public subnet only
sudo ip netns exec c16-web ip route; sudo ip netns exec c16-app ip route
```

Expected for web: `default via 10.10.1.1 dev w-eth` and `10.10.1.0/24 dev w-eth proto kernel scope link src 10.10.1.10` (the automatic "local" route). Explain to yourself why the host gets no route to `10.10.2.0/24`.

### Step 5: NAT and the one firewall rule

```bash
sudo ip netns exec c16-rtr nft add table ip c16nat
sudo ip netns exec c16-rtr nft 'add chain ip c16nat post { type nat hook postrouting priority 100 ; }'
sudo ip netns exec c16-rtr nft add rule ip c16nat post oifname '"r-up"' ip saddr 10.10.2.0/24 masquerade
sudo ip netns exec c16-rtr nft add table inet c16fw
sudo ip netns exec c16-rtr nft 'add chain inet c16fw forward { type filter hook forward priority 0 ; }'
sudo ip netns exec c16-rtr nft add rule inet c16fw forward iifname '"r-up"' oifname '"r-app"' ct state new drop
```

Why: masquerade rewrites the private source address to the router's uplink address (the NAT gateway). The drop rule says the internet side may not start connections into the private subnet.

### Step 6: start three tiny services and test

```bash
mkdir -p /tmp/c16-netlab/{web,app,inet} && cd /tmp/c16-netlab
echo '<h1>Brewbase</h1>' > web/index.html; echo '{"status":"ok"}' > app/healthz; echo 'hello from the internet' > inet/hello.txt
python3 -m http.server 8000 --bind 198.51.100.1 --directory inet 2> inet.log &
sudo ip netns exec c16-web python3 -m http.server 8080 --bind 10.10.1.10 --directory web &
sudo ip netns exec c16-app python3 -m http.server 3000 --bind 10.10.2.10 --directory app &
sleep 1
curl -s http://10.10.1.10:8080/                                         # host -> web
sudo ip netns exec c16-app curl -s http://198.51.100.1:8000/hello.txt   # app -> internet (through NAT)
cat /tmp/c16-netlab/inet.log                                            # who did the "internet" see?
curl -s --max-time 2 http://10.10.2.10:3000/healthz; echo "exit=$?"     # host -> app must fail
```

Expected: `<h1>Brewbase</h1>`, then `hello from the internet`, then a log line beginning `198.51.100.2 - -` (the router's address, not `10.10.2.10`), then `exit=28` or `exit=7` (timeout or no route). Any failure of the last curl is correct.

### Step 7: write the CIDR plan

Create `~/c16-lab08/cidr-plan.csv` with columns `env,zone,role,cidr`: for each of `dev`, `staging`, `prod` one row with role `vpc` (zone `-`) and, for zones a, b, c, one `public`, `app` and `data` subnet. Rules: no overlaps, nothing inside `192.168.0.0/16` or `10.0.0.0/16` (pretend office networks), subnets no smaller than /28, at least half of each environment block left free. Test it:

```bash
python3 ~/c16-lab08/cidrcheck.py ~/c16-lab08/cidr-plan.csv
```

Expected on success: `PASS plan is valid: 3 environments, 27 subnets, no overlaps, growth space kept`. Hint: give each environment its own /16 (for example 10.10/16, 10.20/16, 10.30/16) and allocate subnets from the low end.

## Validation

```bash
bash check.sh
```

It checks ten things (host to web, web to app, web and app to the internet service, NAT address seen, no private address leaked, host cannot reach or ping app, forwarding on, masquerade rule present) plus your CIDR plan. Every line must be `PASS`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `RTNETLINK answers: File exists` | you re-ran a step | `sudo bash ~/c16-lab08/netlab.sh down`, then start again |
| host cannot reach web | no host route, or the host firewall (ufw) drops traffic on `h-up` | `ip route get 10.10.1.10`; `sudo ufw status`; allow the `h-up` interface or pause ufw for the lab |
| app cannot reach internet service | forwarding off or masquerade missing | `sudo ip netns exec c16-rtr sysctl net.ipv4.ip_forward`; `sudo ip netns exec c16-rtr nft list ruleset` |
| `Cannot open network namespace` | namespace not created or already deleted | `ip netns list` |
| `Address already in use` on a port | an old server is still running | `sudo bash netlab.sh down` stops the lab servers |

## Cleanup

```bash
bash cleanup.sh
ip netns list; ip route | grep 10.10.1.0 || echo "host route gone"
```

If you started servers by hand in Step 6: `pkill -f 'http.server'`.

## Stretch goals

1. Add a third subnet `data` (10.10.3.0/24) with no default route and no NAT. Which of web, app and the internet can reach it?
2. Replace the masquerade with a source-NAT rule to a fixed address (`snat to 198.51.100.2`) and explain when a cloud NAT gateway uses a fixed address.
3. Add an IPv6 prefix to each subnet and an egress-only rule for app.
