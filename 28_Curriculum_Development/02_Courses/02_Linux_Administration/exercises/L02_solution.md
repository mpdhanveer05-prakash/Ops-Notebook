# C02-L02 Practical assignment: reference solution

Open only after you have a complete answer of your own. The YAML below was validated against cloud-init's published JSON schema on the authoring machine; the install and the outputs shown are illustrative (no hypervisor was available there).

**`ubu2-autoinstall.yaml`** (VirtualBox interface names; use `eth0`/`eth1` on Hyper-V):

```yaml
#cloud-config
autoinstall:
  version: 1
  keyboard:
    layout: us
  network:
    version: 2
    ethernets:
      enp0s3:
        dhcp4: true
      enp0s8:
        dhcp4: false
        addresses: [192.168.56.13/24]
  storage:
    layout:
      name: lvm
  ssh:
    install-server: true
    allow-pw: true
  packages: [tree, jq, nginx]
  user-data:
    hostname: ubu2
    users:
      - name: deploy
        gecos: Brewbase deploy
        groups: [sudo]
        shell: /bin/bash
        lock_passwd: false
        passwd: $6$...your hash from openssl passwd -6...
        ssh_authorized_keys:
          - ssh-ed25519 AAAA...your public key... c02-lab
    runcmd:
      - [sh, -c, 'date -u +%Y-%m-%dT%H:%M:%SZ > /etc/ubu2-built']
  shutdown: poweroff
```

**`ubu2-meta-data`**

```text
instance-id: ubu2-01
local-hostname: ubu2
```

**Build and verify (on ubu1, then the host, then ubu2):**

```bash
# ubu1: validate and package
cloud-init schema --config-file ubu2-autoinstall.yaml       # Valid schema ubu2-autoinstall.yaml
cloud-localds ubu2-seed.iso ubu2-autoinstall.yaml ubu2-meta-data
# host: scp learner@192.168.56.11:c02-lab02/ubu2-seed.iso .   then create VM ubu2 (2 vCPU, 1.5-2 GB, 25 GB,
#       NAT + host-only), attach the Server ISO and ubu2-seed.iso, boot, answer "yes", detach both ISOs, start.
# ubu2:
hostname; id deploy; ip -br address show enp0s8; systemctl is-active nginx; cat /etc/ubu2-built
# ubu1:
ping -c 2 192.168.56.13
curl -s http://192.168.56.13/ | head -n 4
```

```text
ubu2
uid=1000(deploy) gid=1000(deploy) groups=1000(deploy),27(sudo)
enp0s8           UP             192.168.56.13/24 fe80::a00:27ff:fe31:7c2e/64
active
2026-11-12T14:05:31Z
...
<!DOCTYPE html>
<html>
<head>
<title>Welcome to nginx!</title>
```

**Inventory row (example):** ubu2 · Brewbase app server (practice) · Ubuntu 24.04.5 LTS · 2 vCPU / 1.5 GB / 25 GB · NAT DHCP + 192.168.56.13/24 · user `deploy` (sudo), key `c02_lab`, password in password manager entry "C02 lab ubu2" · built from `ubu2-autoinstall.yaml` on 2026-11-12, rebuilt 2026-11-12 · no snapshots.

## Marking notes

- The file must start with `#cloud-config`, pass `cloud-init schema`, and contain a `$6$` (or `$y$`) hash, never a plain password.
- Using Multipass with plain user-data is acceptable; then there is no `network` section, `- default` must stay in `users`, and the address comes from `multipass list` instead of 192.168.56.13.
- Accept `runcmd` written as a plain string (`- date -u ... > /etc/ubu2-built`) as long as the marker file appears.
- The second rebuild is proven by matching command outputs before and after, with only the marker time and host key different. Common error: forgetting `ssh-keygen -R 192.168.56.13` and reporting the host-key warning as a failure.
- Common error: a gateway on `enp0s8`, which breaks the package installation during autoinstall.
