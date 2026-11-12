# C02-L02 Knowledge check: answers

1. **b) The NAT adapter.** Only the NAT network has a router to the internet (in VirtualBox, `10.0.2.2`). The host-only network has no gateway, so a default route there would send internet traffic to your host, where it would be dropped. (d) is wrong: the hypervisor translates NAT traffic, but the guest's route still points at its NAT adapter.

2. **c) about 29 GiB.** A 60 GiB disk leaves about 58 GiB for the volume group after the 2 GiB `/boot` partition; between 20 and 200 GiB the installer gives the root logical volume **half** of the volume group. The other half stays free in `ubuntu-vg` for growth (C02-L15). (b) applies to volume groups between 10 and 20 GiB, (d) to those of 200 GiB or more.

3. **Model answer.** With **NAT only**, each VM sits behind its own private translator (in VirtualBox both get `10.0.2.15`), so the VMs cannot reach each other and the host can reach them only through port-forwarding rules. With **host-only only**, the VMs and host can talk, but nothing can reach the internet, so there are no updates or packages. Two adapters give both: internet through NAT, and a private, stable-address network for administration and server-to-server traffic.

4. *Connect automatically* was not ticked for the second adapter in Anaconda's **Network & Host Name** spoke, so NetworkManager does not activate it at boot. Bring it up now with `sudo nmcli connection up enp0s8` (the connection name may differ: `nmcli connection show` lists them), and make it permanent with `sudo nmcli connection modify enp0s8 connection.autoconnect yes`.

5. **user-data** is configuration for **cloud-init**, which applies it at a machine's first boot (users, keys, packages, files, commands). **Autoinstall** is the Ubuntu Server installer's unattended mode: answers to the installer's questions (keyboard, network, storage, SSH, packages). On Ubuntu 24.04 the autoinstall answers are delivered *inside* cloud-init user-data under the `autoinstall:` key; the course file also contains a nested `user-data:` section, which the installer passes to the installed system so that cloud-init creates `learner` and runs `runcmd` at its first boot.

6. A SHA-512 crypt hash cannot be reversed, but anyone can download it and try password guesses offline at high speed, without the server noticing; a weak or reused password will fall. The file also reveals the user name and the network layout. They should **change the password** (and anywhere it is reused), remove the file from the repository *and its history* (deleting it in a new commit is not enough; C09 shows how), and keep such files private from now on.

7. The rebuilt ubu1 generated **new SSH host keys**, so the fingerprint no longer matches the one stored in the host's `~/.ssh/known_hosts`, and SSH refuses to connect in case someone is impersonating the server. Because you rebuilt it yourself, remove the stale entry with `ssh-keygen -R 192.168.56.11` and connect again. It is a real alarm when **nothing** has been reinstalled or rekeyed: then stop and investigate before typing a password (possible interception or a different machine using that address).

8. Any three: WSL2 has no boot process of its own (no GRUB, initramfs or rescue mode for C02-L23); no real virtual disks to partition or put LVM on (C02-L14, L15); no host-only network shared with a second server (C02-L18 to L20); no SELinux and no Rocky Linux (C02-L08 and every Rocky step); it starts and stops with your Windows session, unlike a server.

9. **c) `wheel`.** The RHEL family's sudoers file grants `%wheel ALL=(ALL) ALL`; Anaconda's administrator tick box adds the user to `wheel`. Ubuntu uses the `sudo` group for the same purpose. `admin` was used by very old Ubuntu releases.
