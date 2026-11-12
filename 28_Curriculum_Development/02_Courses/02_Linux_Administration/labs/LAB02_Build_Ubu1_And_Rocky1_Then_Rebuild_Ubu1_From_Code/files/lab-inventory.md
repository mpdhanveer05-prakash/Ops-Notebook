# C02 lab inventory

Keep this file on your host (for example in Documents/c02-lab/). Update it whenever a server changes.
Never write passwords or private keys in it: record where they are kept instead.

## Host

| Item | Value |
|---|---|
| Host OS and RAM | (for example Windows 11 Pro, 16 GB) |
| Hypervisor and version | (for example VirtualBox 7.2.x) |
| Host-only network | (for example "VirtualBox Host-Only Ethernet Adapter", host 192.168.56.1/24, DHCP .100-.254) |
| NAT network | (for example VirtualBox NAT, guest gets 10.0.2.15) |

## Servers

| Item | ubu1 | rocky1 |
|---|---|---|
| Purpose | Primary lab server | RHEL-family lab server |
| ISO file and checksum verified | | |
| Release (PRETTY_NAME) | | |
| Kernel (uname -r) | | |
| Support ends | May 2029 (standard) | 31 May 2032 |
| vCPU / RAM / disk | 2 / 2 GB / 25 GB | 2 / 2 GB / 25 GB |
| NIC 1 (NAT): name, address | | |
| NIC 2 (host-only): name, address | 192.168.56.11/24 | 192.168.56.12/24 |
| Admin user and group | learner, sudo | learner, wheel |
| Root account | locked | locked |
| SSH login | password now; key c02_lab | password now |
| Baseline packages | tree bash-completion vim jq tldr | tree bash-completion vim-enhanced jq man-pages |
| Snapshots (name, date, state) | | |
| Built from code? | (date, file, method: autoinstall or Multipass) | no (manual install) |

## Credentials handling

| Secret | Where it is kept | Who can read it |
|---|---|---|
| learner password (both servers) | (for example password manager entry "C02 lab") | me |
| SSH private key ~/.ssh/c02_lab | host only, passphrase protected | me |
| ubu1-autoinstall.yaml / ubu1-user-data.yaml | (contains a password hash: keep private, never in a public repository) | me |

## Change log

| Date | Server | Change | Why |
|---|---|---|---|
