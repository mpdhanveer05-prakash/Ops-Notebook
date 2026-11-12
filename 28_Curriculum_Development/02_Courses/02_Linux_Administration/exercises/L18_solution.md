# C02-L18 Practical assignment: reference solution

Open only after your own attempt. Example values for VirtualBox; yours come from your machines.

## 1. Network inventory (example extract)

```text
ubu1 (Ubuntu Server 24.04)                         rocky1 (Rocky Linux 9)
enp0s3 08:00:27:3a:5c:11 NAT, DHCP 10.0.2.15/24    enp0s3 08:00:27:51:aa:03 NAT, DHCP 10.0.2.15/24
enp0s8 08:00:27:9e:01:42 host-only, static         enp0s8 08:00:27:c4:19:7e host-only, static
       192.168.56.11/24, 192.168.56.20/24                 192.168.56.12/24
default via 10.0.2.2 dev enp0s3 (DHCP)             default via 10.0.2.2 dev enp0s3 (DHCP)
DNS: resolved stub -> 10.0.2.3 on enp0s3           DNS: /etc/resolv.conf (NetworkManager) 10.0.2.3
Listeners: 22/tcp all (ssh.socket),                Listeners: 22/tcp all (sshd), 323/udp chronyd
  53 on 127.0.0.53/54 (resolved),
  3000/tcp 192.168.56.20 (brewbase-orders)
Hostname: ubu1                                     Hostname: rocky1
```

## 2. Service IP with netplan

```yaml
# /etc/netplan/60-hostonly.yaml (mode 600)
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses:
        - 192.168.56.11/24
        - 192.168.56.20/24
```

```bash
# ubu1
sudo netplan get ethernets.enp0s8
sudo netplan try                                   # Enter to accept
sudo sed -i 's/^ORDERS_BIND=.*/ORDERS_BIND=192.168.56.20/' /etc/brewbase/orders.env
sudo systemctl restart brewbase-orders
sudo ss -ltnp 'sport = :3000'                      # LISTEN ... 192.168.56.20:3000
# rocky1
echo '192.168.56.20 orders.lab' | sudo tee -a /etc/hosts
```

## 3. Proof from rocky1

```bash
curl -v http://orders.lab:3000/healthz             # ... Connected to orders.lab (192.168.56.20) ... 200 OK
curl -s -o /dev/null -w '%{http_code}\n' http://ubu1:3000/healthz   # 000, curl: (7) ... Connection refused
```

Explanation: 192.168.56.11 is still an address of ubu1, so the TCP connection request arrives, but no socket listens on `192.168.56.11:3000` any more (only on `.20`), so ubu1's kernel answers with a reset: "Connection refused". After rebooting ubu1, `ip -br a show enp0s8` lists both addresses and `ss -ltn` the single listener.

## 4. Rollback

```bash
# ubu1: remove the service IP and bind back to .11
sudo sed -i '/192.168.56.20\/24/d' /etc/netplan/60-hostonly.yaml
sudo netplan try
sudo sed -i 's/^ORDERS_BIND=.*/ORDERS_BIND=192.168.56.11/' /etc/brewbase/orders.env
sudo systemctl restart brewbase-orders
# rocky1
sudo sed -i '/orders\.lab$/d' /etc/hosts
```

## Marking notes

- Inventory entries must be backed by command output; "static" must be shown by the absence of `dynamic`.
- The change must be in netplan (persistent), not `ip addr add`.
- The refusal explanation must mention that the address exists but no socket listens on it.
