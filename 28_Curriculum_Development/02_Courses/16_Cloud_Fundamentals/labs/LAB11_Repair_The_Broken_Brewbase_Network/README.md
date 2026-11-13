# C16-LAB11 Repair the broken Brewbase network

> Lesson: [C16-L11 Troubleshooting: orders-api cannot reach the database](../../lessons/L11_Troubleshooting_Orders_Api_Cannot_Reach_The_Database.md) · Tier: `local-vm` · Cost: free · About 105 minutes · Status: draft · Starts from a broken environment

## Objective

The miniature Brewbase network from LAB08 and LAB09 now has a data subnet. `orders-api` (in the `c16-app` namespace) cannot write to the database (in `c16-db`). Starting only from the symptom, find and fix three injected faults, one layer at a time, and record the work in an incident note.

## Environment and cost

Free. Needs an Ubuntu 24.04 VM (or machine) where you have `sudo`: Linux network namespaces, `nftables`, `iproute2`, Python 3, `tcpdump` and `dig`. `setup.sh` installs the missing packages with `apt` once. Nothing touches a cloud account. Use a throwaway VM: the lab creates namespaces `c16-*`, veth links and a host route, and `cleanup.sh` removes them.

> Authoring note: the namespace and nftables parts of this lab were written on a machine without Linux namespaces and have not been executed yet. If a step misbehaves, compare with the expected output below and report it.

## Prerequisites

C16-L08 and C16-L09 (you know the topology and the stateful/stateless rules), C16-L11 read.

## What you will build

```text
host (198.51.100.1) -- c16-rtr (stateless ACL rules, NAT)
                         |-- c16-web 10.10.1.10   public subnet
                         |-- c16-app 10.10.2.10   private subnet  (orders-api runs here)
                         `-- c16-db  10.10.3.10   data subnet      (database stand-in on port 5432)
```

`files/db_stub.py` plays PostgreSQL and `files/orders_api.py` plays the database client. They speak a one-line protocol, so the faults are purely network faults.

## Steps

### Step 1: create the broken environment

```bash
cd ~/c16-labs/LAB11_Repair_The_Broken_Brewbase_Network      # wherever the lab folder lives
bash setup.sh
bash check.sh                                              # must FAIL now
```

Expected: the last lines of `setup.sh` say `Symptom: orders-api logs ECONNREFUSED and timeouts ...`, and `check.sh` prints several `FAIL` lines.

### Step 2: reproduce the symptom and write it down

```bash
sudo ip netns exec c16-app python3 ~/c16-lab11/files/orders_api.py
```

Expected (first run):

```text
orders-api: error: connect ENETUNREACH 10.10.3.10:5432
```

Before touching anything, write one sentence: what you saw, from where, and which layer the error word points at.

### Step 3: work down the checklist (DNS, route, cloud firewall, host firewall, process)

Use the commands from the lesson. The name is not the issue here (the client uses an address), so move to the route: `sudo ip netns exec c16-app ip route get 10.10.3.10`. Fix what you find, then rerun the same test and read the new error. Do the same for each of the next two faults. Expect the error word to change twice.

Evidence you should gather, at least once each:

```bash
sudo ip netns exec c16-app ip route
sudo ip netns exec c16-rtr nft list ruleset
sudo ip netns exec c16-db ss -ltnp
sudo ip netns exec c16-db tcpdump -ni d-eth -c 6 tcp port 5432      # in a second terminal while the test runs
sudo ip netns exec c16-app tcpdump -ni a-eth -c 6 tcp port 5432     # a third terminal
```

### Step 4: fix the faults

Fix the source of each fault, not a workaround. Hints for the mechanism (not the answer): a missing route is added with `ip route add`; stateless rules need a rule per direction; a service restart with a new listen address is done with `sudo bash ~/c16-lab11/files/dbctl.sh restart --bind ADDRESS`. Rule changes in the router namespace are made with `sudo ip netns exec c16-rtr nft ...` (inspect `~/c16-lab11/files/rules.sh` and the generated `/tmp/c16-netlab/acl.nft`).

### Step 5: write the incident note

Create `~/c16-lab11/incident-note.md` with four second-level headings: `## Symptom`, `## Cause`, `## Fix`, `## Prevention`. The cause section must mention all three faults. The prevention section needs at least two controls.

### Step 6: validate

```bash
bash check.sh
```

Expected when everything is fixed:

```text
PASS orders-api wrote 5 orders (orders-api: wrote 5 orders to 10.10.3.10:5432)
PASS 5 new rows in the database log
PASS app subnet has its default route
PASS database listens on its subnet address
PASS app still cannot reach web (least exposure kept)
PASS incident note has a 'Symptom' section
PASS incident note has a 'Cause' section
PASS incident note has a 'Fix' section
PASS incident note has a 'Prevention' section
```

## Validation

`check.sh` runs `orders-api` for real through the network, counts the rows that arrived, and checks that your fixes did not open the network wider than needed (the app must still be unable to start connections to web). It exits non-zero on any `FAIL`.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `setup.sh`: `Cannot open network namespace` or `Operation not permitted` | not running with sudo, or inside a container without `NET_ADMIN` |
| `RTNETLINK answers: File exists` | an earlier run left objects; run `bash cleanup.sh` and retry |
| You cannot see the fault when you restart the lab | `setup.sh` rebuilds everything from scratch; faults come back every time |
| After a fix the error does not change | you may have fixed the wrong namespace; `ip netns exec NAME ...` runs the command inside that namespace |

## Cleanup

```bash
bash cleanup.sh
ip netns list        # no c16-* entries
ip link show h-up    # Device "h-up" does not exist
```

## Stretch goals

- Add a flow-log-like counter: `nft add rule ... counter log prefix "c16acl-drop "` on the router drop path and read it with `journalctl -k` or `dmesg`.
- Write a 20-line `reachcheck.sh` that tests every layer in order and names the first failing one. You will reuse the idea in the assignment.
