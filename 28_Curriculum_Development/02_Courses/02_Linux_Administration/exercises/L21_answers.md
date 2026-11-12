# C02-L21 Knowledge check: answers

1. **b) `dnf-automatic` with `upgrade_type = security`.** It installs security updates automatically, closing known holes between maintenance windows. fail2ban (a) reduces brute-force noise; `AllowGroups` (c) limits who may log in (weak credentials, privilege misuse); default deny (d) reduces exposed services. None of those three fixes a vulnerable package.

2. **b) The change is saved but not active until `firewall-cmd --reload`.** `--permanent` writes the configuration for future loads only. Either reload, or run the same command once without `--permanent` to apply it at runtime too. A reboot (a) would also load it, but is unnecessary. A plain `--add-port` is enough (c). SELinux (d) does not block a firewall-allowed port in this way; at most it can stop a *service* binding to an unlabelled port, which would show as the service failing, not as a firewall timeout. (Also check that ubu1's address really falls in a source of the `internal` zone: `firewall-cmd --get-active-zones`.)

3. **Example answer:** Layer 1 is the host firewall, which admits SSH only from the host-only network. If someone mistakenly opens port 22 to everyone, layer 3 (SSH keys only, no root login, fail2ban) still means an attacker cannot log in by guessing passwords. Another valid pair: if brewbase-orders is compromised through a bug (layers 1-4 passed legitimately), layer 5 (AppArmor/SELinux plus a dedicated `brewbase` account) still stops that process from reading other users' files or `/etc/shadow`. Defence in depth means each layer protects against the failure of others, so no single mistake exposes everything.

4. **Safe order:**
   ```bash
   sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp
   sudo ufw default deny incoming
   sudo ufw default allow outgoing
   sudo ufw show added          # review
   sudo ufw enable
   ```
   Keep a **second working session** (or the console) open during `ufw enable`, and test a new SSH connection from the host-only network before closing it. The allow rule comes first so that the moment the firewall turns on, your management access is already permitted.

5. **Steps:** (1) Identify: `systemctl status <pid>` or `systemctl status redis-server` to find the unit and package (`dpkg -S $(which redis-server)`); check when it was installed (`/var/log/apt/history.log`) and ask the owner or team. (2) Decide: if nothing needs it, `sudo systemctl disable --now redis-server`, observe for a while, then `sudo apt remove redis-server` (or `purge`) and record the decision. If something does need it locally, bind it to `127.0.0.1` in its configuration and document it. (3) Re-check `ss -tulpn`. **Why not only block it:** a firewall rule hides the door but leaves an unpatched, unneeded service running with its own vulnerabilities and resource use; the next firewall mistake exposes it again. Removing it shrinks the attack surface for real; the firewall is the second layer, not the only one.

6. **For:** scanners still connect and fail repeatedly; banning them cuts log noise (so real problems are visible) and load, and protects any password-based service that is added later or any account with a mistakenly enabled password. **Against:** with keys only, guessing cannot succeed, so the security gain is small; fail2ban is another component to maintain and can ban legitimate users or whole offices (NAT) if misconfigured. A reasonable conclusion: keep it with a sensible `ignoreip` for your management range, or rely on firewall source restrictions where SSH is not internet-facing.

7. `sudo journalctl _COMM=sudo --since today` on **both** Ubuntu and Rocky (the journal works the same way). The same information is also written to **`/var/log/auth.log`** on Ubuntu and **`/var/log/secure`** on Rocky (through rsyslog), and, with the baseline, to **`/var/log/sudo.log`** (`Defaults logfile=`). In a larger setup it would also be shipped to central logging (C25).

8. **This lesson's baseline** is a short list of 15 explained items for one kind of small server, applied and checked by you. A **CIS Benchmark** is a long, version-specific, consensus-maintained catalogue (hundreds of recommendations with rationale, audit and remediation, grouped into levels) used for compliance and audits. A team moves to a benchmark when it runs many servers, must demonstrate compliance to auditors or customers, or needs a common standard across teams; at that point the settings are enforced with configuration management (C14) and exceptions are documented formally (C24). The baseline here is a sensible start, not a compliance claim.
