# C02-L19 Knowledge check: answers

1. **c) `~asha/.ssh/authorized_keys`.** (a) is the server's own host public key; (b) is a client-side list of trusted servers; (d) is sshd's configuration.

2. It protects against a **man-in-the-middle**: a machine pretending to be the server, so that you send your password to it or trust its responses. The client stored the server's host key at first contact; a different key now means either the server really changed (reinstalled, new VM on the old address) or someone is intercepting. Stop, verify the current fingerprint through a trusted channel (the console: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`), and only if it matches an explained change remove the old entry with `ssh-keygen -R HOST` and reconnect.

3. The main file starts with `Include /etc/ssh/sshd_config.d/*.conf`, and sshd uses the **first** value it reads for a keyword. A drop-in (for example `50-cloud-init.conf` with `PasswordAuthentication yes`) was read before your line at the end, so yours is ignored. Prove it: `sudo sshd -T | grep passwordauthentication` prints `yes`; `grep -r PasswordAuthentication /etc/ssh/sshd_config.d/` finds the earlier value. Fix: put the setting in a low-numbered drop-in such as `10-hardening.conf` (or correct the other file), `sudo sshd -t`, reload, verify with `sshd -T` and a test login.

4. ```bash
   sudo sshd -t
   sudo sshd -T -C user=asha,host=x,addr=192.168.56.1 | grep -E '^(permitrootlogin|passwordauthentication) '
   sudo systemctl reload ssh      # Ubuntu 24.04
   sudo systemctl reload sshd     # Rocky Linux 9
   ```
   Keep an existing session open and test a new login afterwards.

5. The server still offers **password** authentication (the methods in brackets are those it accepts). Password logins are possible; the hardening is not effective (check `sshd -T` for `passwordauthentication`, and `kbdinteractiveauthentication`, which would appear as `keyboard-interactive`).

6. On Ubuntu 24.04, `ssh.socket` (systemd) holds the listening port and starts sshd on demand; restarting `ssh.service` does not change where the socket listens. The socket's settings are generated from `sshd_config` at `daemon-reload`. Fix: `sudo systemctl daemon-reload && sudo systemctl restart ssh.socket`, then `ss -ltn` and `systemctl cat ssh.socket`. (Allow the new port in the firewall first.)

7. ```text
   Host db1
       HostName 10.0.5.20
       User ops1
       IdentityFile ~/.ssh/id_ed25519_work
       IdentitiesOnly yes
       ProxyJump bastion
   ```
   (`bastion` must itself be reachable, as a `Host bastion` entry or a resolvable name.)

8. `prohibit-password` still lets root log in **with a key**. With `PermitRootLogin no`, administrators log in as themselves and use `sudo`, so every action is attributable to a person (logs, `sudo` records), access can be removed per person, and a stolen root key gives no direct entry. Emergencies use the console, not root over SSH.
