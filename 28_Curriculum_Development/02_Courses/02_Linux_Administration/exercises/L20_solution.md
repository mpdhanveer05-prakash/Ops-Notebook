# C02-L20 Practical assignment: reference solution

Open only after you have a complete answer of your own. Your runbook will be worded differently; the marking notes at the end say what matters.

## Runbook: "Cannot SSH to a lab server" (example)

```text
Scope: ubu1 (Ubuntu 24.04, 192.168.56.11) and rocky1 (Rocky Linux 9, 192.168.56.12). Owner: asha. Reviewed: 2026-11-12.

1. Reproduce and read the LAST line
   ssh -o ConnectTimeout=5 rocky1 true

| Client message                         | Layer               | Confirm with                                   | Usual fix |
|----------------------------------------|---------------------|------------------------------------------------|-----------|
| Could not resolve hostname             | name                | getent hosts rocky1                            | fix /etc/hosts (shared block) or DNS |
| No route to host                       | address OR firewall | getent hosts; ping -c2 ADDR; (Rocky) firewall-cmd --list-all | correct address / allow ssh in zone |
| Connection timed out                   | packets dropped     | TCP test below; ufw status / firewall-cmd      | remove drop rule; check VM powered on |
| Connection refused                     | listener            | (server) ss -tlnp; systemctl status ssh|sshd    | fix config (sshd -t), start service |
| kex_exchange_identification: ... closed| server closed early | (Ubuntu) systemctl status ssh.socket ssh       | fix config; check fail2ban/MaxStartups |
| Host key verification failed           | host identity       | console: ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | verify, then ssh-keygen -R NAME |
| Permission denied (publickey)          | authentication      | (server) journalctl -u ssh|sshd -n 30           | modes, group, key, restorecon |

2. Debugging order
   a. getent hosts rocky1                 -> address matches inventory?
   b. ip route get 192.168.56.12          -> dev = host-only interface?
   c. timeout 3 bash -c '</dev/tcp/192.168.56.12/22' && echo open
   d. ssh -v rocky1 true 2>&1 | tail -n 20
   e. On the server (second session or console):
        Ubuntu: sudo ss -tlnp; systemctl status ssh.socket ssh; sudo journalctl -u ssh -n 30; sudo ufw status verbose
        Rocky:  sudo ss -tlnp; systemctl status sshd; sudo journalctl -u sshd -n 30; sudo firewall-cmd --list-all
        Both:   sudo sshd -t; sudo sshd -T | grep -E 'passwordauth|permitroot|allowgroups'; ls -ld ~ ~/.ssh ~/.ssh/authorized_keys
        Rocky:  ls -Z ~/.ssh/authorized_keys; sudo ausearch -m avc -ts recent
   f. Change ONE thing, re-test from ubu1 (step 1), write down time + result.

3. Before you change SSH, firewall or network settings
   - Keep a second session open (or the console logged in).
   - sudo sshd -t must print nothing.
   - Reload (Ubuntu: systemctl reload ssh; Rocky: systemctl reload sshd).
   - Ubuntu port change: daemon-reload + restart ssh.socket.
   - Test a NEW login from the other VM before closing the second session.

4. Console access
   VirtualBox Manager -> select VM -> Show. Log in as asha; password in password manager item "lab console asha".

5. Prevention steps (from C02-LAB20)
   - sshd -t + second session before every sshd reload/restart.
   - Shared /etc/hosts block for lab names, copied to both VMs; check with getent hosts after edits.
   - After permission changes under /home: test a key login for one affected user.
   - Firewall changes: test a NEW connection from ubu1 before ending the change.

6. Never: PasswordAuthentication yes, chmod 777, setenforce 0, stopping the firewall, StrictHostKeyChecking no.
```

## Incident note (example: unseen fault "DenyUsers lab20ops" in Part A)

```text
Symptom   11:02 ssh -F ~/lab20/ssh_config rocky1-lab -> "lab20ops@rocky1-lab: Permission denied (publickey)."
Evidence  11:03 getent / TCP test fine (open). 11:04 sudo journalctl -u lab20-sshd -n 10 ->
          "User lab20ops from 127.0.0.1 not allowed because listed in DenyUsers".
Cause     A DenyUsers line in /etc/lab20/sshd_config.d/50-hardening.conf overrides AllowGroups.
Fix       11:06 removed the line; sudo sshd -t (clean); systemctl reload lab20-sshd. 11:07 login works.
Prevent   Review sshd drop-ins with sshd -T before reload; add "sshd -T | grep -i deny" to the runbook.
```

## Marking notes

- The table must distinguish refused/timed out/no route and mention firewalld's reject. Missing that case is the most common gap.
- Commands must be distribution-correct (`ssh` vs `sshd` unit names; `auth.log` vs `secure`).
- The incident note needs both a client message and a server-side line. "I think it was AllowGroups" without a journal line does not pass.
- Any step that weakens security fails the assignment, even if marked "temporary".
