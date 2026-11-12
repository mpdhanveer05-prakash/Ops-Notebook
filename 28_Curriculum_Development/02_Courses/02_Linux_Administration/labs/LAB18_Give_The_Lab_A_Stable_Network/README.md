# C02-LAB18 Give the lab a stable network

> Lesson: [C02-L18 Network configuration and inspection commands](../../lessons/L18_Network_Configuration_And_Inspection_Commands.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft

## Objective

Replace DHCP on the host-only interfaces of ubu1 and rocky1 with static addresses (`netplan try` on Ubuntu, `nmcli` on Rocky), add both hostnames to `/etc/hosts`, expose `brewbase-orders` on ubu1's host-only address, and prove reachability by name from each VM. Success: after a reboot of both VMs, `curl http://ubu1:3000/healthz` from rocky1 returns 200 and `ss` on ubu1 shows the listener on the host-only address.

## Environment and cost

ubu1 and rocky1 running together (C02-LAB02), each with a NAT interface (internet, default route) and a host-only interface. Free. Snapshot both first (`before-lab18`). **Work from each VM's console window, not over SSH to the host-only address**: you are about to change that address.

This lesson uses VirtualBox's default host-only network, `192.168.56.0/24`, with **ubu1 = 192.168.56.11** and **rocky1 = 192.168.56.12**, and interface names `enp0s3` (NAT) and `enp0s8` (host-only). Use the network, addresses and names from your own lab inventory if they differ (Hyper-V and UTM use other ranges and names); `check.sh` accepts `LAB18_NET=10.0.5.` style overrides.

**Rehearsal mode (also CI):** `bash setup.sh` builds a simulation with two network namespaces called `lab18-ubu1` and `lab18-rocky1`, joined by a virtual cable whose ends are both called `enp0s8`. You can practise every `ip`, hosts-file and `curl` step there without touching a real interface.

## Prerequisites

- C02-L18 sections 4 and 7; C02-L11 (the service and its drop-ins), C02-LAB13 or LAB11 (`brewbase-orders` installed on ubu1).
- Your lab inventory (C02-LAB02) with interface names and the host-only network.

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | netplan 1.0 (renderer systemd-networkd), systemd-resolved 255, iproute2 6.1 |
| Rocky Linux | 9 | NetworkManager with keyfiles, `nmcli` |
| curl, getent, ping, ss | preinstalled | `tracepath`: `iputils-tracepath` (Ubuntu) / `iputils` (Rocky); `dig`: `bind9-dnsutils` / `bind-utils` |

## What you will build (sketch)

```text
              host-only network 192.168.56.0/24 (no gateway)
  ubu1  enp0s8 192.168.56.11/24  ◄──────────────►  rocky1 enp0s8 192.168.56.12/24
        enp0s3 DHCP (NAT, default route, DNS)             enp0s3 DHCP (NAT, default route, DNS)
        brewbase-orders listening on 192.168.56.11:3000
  /etc/hosts on both: 192.168.56.11 ubu1 / 192.168.56.12 rocky1
```

## Steps (real lab)

### Step 1: inspect before changing (both VMs)

```bash
ip -brief link; ip -brief address; ip route; resolvectl status 2>/dev/null | head -n 20; cat /etc/resolv.conf
```

Record which interface is host-only (the one with a `192.168.56.x` address marked `dynamic`) and which carries the default route.

### Step 2: ubu1, static address with netplan try

```bash
# Ubuntu 24.04 (ubu1), on the console
ls -l /etc/netplan/
sudo cp files/60-hostonly.yaml /etc/netplan/60-hostonly.yaml      # from the LAB18 folder; edit names/addresses first
sudo chmod 600 /etc/netplan/60-hostonly.yaml
sudo netplan get ethernets.enp0s8                                  # confirm the merged result
sudo netplan try                                                   # press Enter within 120 s to keep it
ip -brief address show enp0s8
```

If the installer's `50-cloud-init.yaml` also configures `enp0s8` with `dhcp4: true`, files are merged in name order: for the same interface a later file overrides single values such as `dhcp4` and adds to lists such as `addresses`, so `60-hostonly.yaml` turns DHCP off. Check with `sudo netplan get` and `ip address` (no `dynamic` on enp0s8). Lesson section 7.3 explains how to stop cloud-init from rewriting network configuration.

### Step 3: rocky1, static address with nmcli

```bash
# Rocky Linux 9 (rocky1), on the console
nmcli connection show
sudo nmcli connection modify enp0s8 ipv4.method manual ipv4.addresses 192.168.56.12/24 \
     ipv4.gateway '' ipv4.never-default yes connection.autoconnect yes
sudo nmcli connection up enp0s8
ip -brief address show enp0s8
```

If the connection has another name (for example `Wired connection 1`), use that name, or rename it: `sudo nmcli connection modify 'Wired connection 1' connection.id enp0s8`.

### Step 4: names on both VMs

```bash
sudo hostnamectl set-hostname ubu1          # rocky1 on the other VM
printf '192.168.56.11 ubu1\n192.168.56.12 rocky1\n' | sudo tee -a /etc/hosts
getent hosts ubu1 rocky1
ping -c 2 rocky1                            # from ubu1; ping -c 2 ubu1 from rocky1
```

### Step 5: expose brewbase-orders on the host-only address (ubu1)

```bash
sudoedit /etc/brewbase/orders.env           # ORDERS_BIND=192.168.56.11
sudo systemctl restart brewbase-orders
sudo ss -ltnp 'sport = :3000'
curl -s http://ubu1:3000/healthz
```

On rocky1: `curl -v http://ubu1:3000/healthz`. If ubu1's firewall is active (`sudo ufw status`), allow the port from the host-only network only: `sudo ufw allow from 192.168.56.0/24 to any port 3000 proto tcp` (firewalls are C02-L21).

### Step 6: reboot both and prove it

```bash
sudo reboot
# after both are back, on rocky1:
curl -s -o /dev/null -w '%{http_code}\n' http://ubu1:3000/healthz
bash check.sh          # on each VM, from the LAB18 folder
```

## Steps (rehearsal mode)

```bash
bash setup.sh
sudo ip netns exec lab18-ubu1 ip -brief address          # no address on enp0s8 yet
sudo ip -n lab18-ubu1 addr add 192.168.56.11/24 dev enp0s8
sudo ip -n lab18-rocky1 addr add 192.168.56.12/24 dev enp0s8
printf '192.168.56.11 ubu1\n192.168.56.12 rocky1\n' | sudo tee -a /etc/netns/lab18-ubu1/hosts /etc/netns/lab18-rocky1/hosts
sudo ip netns exec lab18-rocky1 ping -c 2 ubu1
sudo ip netns exec lab18-rocky1 curl -v http://ubu1:3000/healthz      # refused: the stub listens on 127.0.0.1
```

Move the stub to the host-only address the way `solution.sh` step 3 does, write `/var/lib/c02-lab18/netplan/etc/netplan/60-hostonly.yaml` (mode 600), then `bash check.sh`. Each namespace has its own `/etc/hosts`, provided by `/etc/netns/NAME/hosts`; your machine's real `/etc/hosts` is never touched.

## Validation

On ubu1 (real lab):

```text
(VM mode: checking this machine, ubu1)
PASS enp0s8 has host-only address 192.168.56.11/24
PASS the address is static (not from DHCP)
PASS ubu1 resolves to 192.168.56.11
PASS rocky1 resolves to 192.168.56.12
PASS brewbase-orders listens on the host-only address
PASS curl http://ubu1:3000/healthz -> 200
All checks passed.
```

On rocky1 the same, without the listener line. In rehearsal mode the checks cover both namespaces, the listener, the health check by name and the netplan file.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `netplan try` reverted after 120 s | You did not press Enter (or lost the console) | Run it again; confirm from the console |
| `Permissions for /etc/netplan/60-hostonly.yaml are too open` | File readable by others | `sudo chmod 600 /etc/netplan/*.yaml` |
| `Error in network definition: ... expected mapping` | YAML indentation (tabs, wrong level) | Spaces only; compare with `files/60-hostonly.yaml` |
| Internet stops working on ubu1 after the change | A `routes`/gateway on enp0s8 replaced the NAT default route | No gateway on the host-only interface; `ip route` should show `default via` the NAT gateway only |
| enp0s8 still shows `dynamic` | Another netplan file or cloud-init still enables DHCP | `sudo netplan get`; adjust; see lesson 7.3 |
| `nmcli`: `Error: unknown connection 'enp0s8'` | Different connection name | `nmcli connection show` |
| `curl: (7) Failed to connect ... Connection refused` from rocky1 | Service bound to 127.0.0.1, or firewall reject | `ss -ltn` on ubu1; `ORDERS_BIND`; `ufw`/`firewalld` |
| `curl: (28) ... Timed out` | Packets dropped (firewall drop rule, wrong network) | `ping` by address; check both addresses are in the same /24 |
| `Could not resolve host: ubu1` | Hosts entry missing or typo | `getent hosts ubu1` |

## Cleanup

Keep the real configuration: later labs (C02-LAB19, LAB20) depend on it. For rehearsal mode:

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add a second static address to enp0s8 on ubu1 for a "service IP" and make `brewbase-orders` listen only there.
- Measure the path MTU between the VMs with `tracepath rocky1` and with `ping -M do -s 1472 rocky1`.
- Change ubu1's address with `netplan try` and deliberately let it time out; observe the rollback.
