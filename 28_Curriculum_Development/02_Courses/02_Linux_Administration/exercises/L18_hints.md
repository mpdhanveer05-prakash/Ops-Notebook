# C02-L18 Practical assignment: hints

<details><summary>Hint 1: evidence for the inventory</summary>

`ip -br link`, `ip -br addr`, `ip route`, `ip -4 addr show` (for `dynamic`), `resolvectl status` (Ubuntu) or `nmcli -g ipv4.dns connection show NAME` (Rocky), `sudo ss -tulpn`, `hostnamectl`. Copy the lines that support each entry.
</details>

<details><summary>Hint 2: two addresses in netplan</summary>

`addresses` is a list: add `- 192.168.56.20/24` under the existing entry in your `60-hostonly.yaml`. Then `sudo netplan get ethernets.enp0s8` and `sudo netplan try`.
</details>

<details><summary>Hint 3: listening only on the service IP</summary>

Set `ORDERS_BIND=192.168.56.20` and restart. `ss -ltn 'sport = :3000'` should show exactly one line with that address.
</details>

<details><summary>Hint 4: explaining the refusal</summary>

The packets to 192.168.56.11 still reach ubu1 (the address exists), but no socket listens on 192.168.56.11:3000, so the kernel answers with a TCP reset, which curl reports as "Connection refused".
</details>
