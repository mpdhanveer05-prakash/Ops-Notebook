# C02-L18 Knowledge check: answers

1. **b) `ss -tulpn`.** Same idea and similar flags: TCP and UDP (`-t -u`), listening (`-l`), process (`-p`), numeric (`-n`). `ip -s link` (a) shows interface statistics; `ip route` (c) the routing table; `nmcli device status` (d) NetworkManager devices.

2. Interface `enp0s8` has the IPv4 address 192.168.56.104 in a /24 network (broadcast 192.168.56.255), with route metric 100. `dynamic` and a finite `valid_lft` (538 seconds) mean it was obtained from **DHCP** and the lease must be renewed; it may change. A static address shows no `dynamic` and `valid_lft forever`.

3. **b) Edit netplan and `netplan try`, ideally from the console.** `netplan try` rolls back automatically after 120 seconds unless confirmed, so a mistake that cuts your SSH session undoes itself; the console means you never depend on the interface you are changing. (a) has no safety net; (c) is not persistent and cuts the session immediately; (d) applies an untested change and still may lock you out.

4. ```bash
   sudo nmcli connection modify hostonly ipv4.method manual ipv4.addresses 192.168.56.12/24 \
        ipv4.gateway '' ipv4.never-default yes connection.autoconnect yes
   sudo nmcli connection up hostonly
   ip -brief address show enp0s8          # or the device the profile is bound to
   ```
   `ipv4.never-default yes` ensures the connection never installs a default route; `up` applies the stored profile.

5. `127.0.0.53` is systemd-resolved's local **stub resolver**. Programs send queries there; resolved forwards them to the real DNS servers it learned per interface (from DHCP or netplan `nameservers`) and caches the answers. See the real servers with `resolvectl status` (per link: `Current DNS Server`, `DNS Servers`); `resolvectl query NAME` shows which link answered.

6. `curl` uses the system resolver through nsswitch, like `getent`, so it connects to **10.1.2.3**. `getent` consults `/etc/hosts` before DNS (`hosts: files ... dns`), while `dig` asks DNS only. The difference usually means an `/etc/hosts` entry overrides DNS on this machine (perhaps left over from a migration), or, on Ubuntu, resolved answering from cache or a different link. Check `grep db1 /etc/hosts` and decide which is correct.

7. Most likely the service listens only on **127.0.0.1**, so connections to 192.168.56.11 are refused. Confirm on ubu1 with `sudo ss -ltnp 'sport = :3000'` (it shows `127.0.0.1:3000`). Fix: set the bind address to the host-only address (`ORDERS_BIND=192.168.56.11` in `/etc/brewbase/orders.env`), restart the service, verify with `ss` and with `curl` from rocky1. (A firewall `REJECT` rule would also give "refused"; `ss` distinguishes the two.)

8. ```yaml
   # /etc/netplan/60-storage.yaml
   network:
     version: 2
     ethernets:
       enp0s8:
         dhcp4: false
         addresses:
           - 10.20.0.5/24
   ```
   ```bash
   sudo chmod 600 /etc/netplan/60-storage.yaml
   sudo netplan generate                 # syntax check
   sudo netplan get ethernets.enp0s8     # merged result
   sudo netplan try                      # press Enter to keep; otherwise it reverts after 120 s
   ip -4 addr show dev enp0s8
   ```
