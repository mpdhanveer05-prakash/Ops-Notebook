# C02-L21 Practical assignment: reference solution

Open only after you have a complete answer of your own. Outputs are examples in the formats of Ubuntu 24.04 and Rocky Linux 9; your numbers and Lynis test IDs will differ.

## Baseline report (excerpt)

| # | Item | Threat | ubu1 evidence | rocky1 evidence |
|---|---|---|---|---|
| 1 | Patched | Unpatched software | `apt-get -s upgrade \| grep -c '^Inst .*-security'` → `0` | `dnf updateinfo list --security --available` → (empty) |
| 2 | Auto security updates | Unpatched software | `apt-config shell v APT::Periodic::Unattended-Upgrade` → `v='1'` | `systemctl is-enabled dnf-automatic.timer` → `enabled`; `grep ^upgrade_type /etc/dnf/automatic.conf` → `upgrade_type = security` |
| 3 | Restart checker | Old code still running | `needrestart -r l` → `No services need to be restarted.` | `dnf needs-restarting -r` → `Reboot should not be necessary.` |
| 4 | Unused service removed | Exposed services | `systemctl is-enabled lab21-legacy-ftp` → `not-found`... | same |
| 5-8 | Firewall | Exposed services | `ufw status verbose` → `Default: deny (incoming)`, two `ALLOW IN 192.168.56.0/24` rules | `firewall-cmd --get-active-zones` → `internal sources: 192.168.56.0/24`; internal `services: ssh`, `ports: 3000/tcp`; public `services: dhcpv6-client` |
| 9 | SSH | Weak credentials | `sshd -T` → `permitrootlogin no`, `passwordauthentication no`, `kbdinteractiveauthentication no` | same |
| 10 | fail2ban | Brute force | `fail2ban-client status sshd` → `Status for the jail: sshd` | same |
| 11 | MAC | Impact of compromise | `aa-status` → `apparmor module is loaded.` | `getenforce` → `Enforcing`; config `SELINUX=enforcing` |
| 12 | sudo log | Privilege misuse unnoticed | `tail -n1 /var/log/sudo.log` → `... asha : TTY=pts/0 ; PWD=/home/asha ; USER=root ; COMMAND=/usr/bin/true` | same |
| 13 | pwquality | Weak credentials | `grep pam_pwquality /etc/pam.d/common-password`; `minlen = 12` in `/etc/security/pwquality.conf.d/50-baseline.conf` | `grep pam_pwquality /etc/pam.d/system-auth`; same drop-in |
| 14 | Listeners | Exposed services | `ss -tlnH` outside loopback → only `:22` and `:3000` | same (plus nothing else) |
| 15 | Lynis | Gaps | before 61 → after 70 | before 63 → after 72 |

**Outside-in tests (from rocky1 to ubu1):** 22 `open`, 3000 `open` and `/healthz` → `{"status": "ok"}`, 2121 `closed` (timed out: ufw drops). **From ubu1 to rocky1:** 22 and 3000 `open`, 2121 `closed`.

**Three highest-impact Lynis changes (example):**

1. *Firewall test* now finds active filtering rules (before: no rules loaded on ubu1). Threat: exposed services. Change: ufw default deny with source-restricted allows.
2. *SSH tests* no longer suggest disabling root login and password authentication (Lynis reads the effective sshd settings). Threat: weak credentials. Change: `10-baseline.conf` drop-in.
3. *Authentication test* now finds a password-strength PAM module on ubu1. Threat: weak credentials at the console and for sudo. Change: `libpam-pwquality` with `minlen = 12`.

**Accepted exceptions (example):**

- *Separate partitions for /tmp, /var, /home:* reduces the impact of a full disk and allows restrictive mount options. Accepted on 25 GB lab VMs because repartitioning adds no learning value here; review before P01's servers leave the host-only network.
- *GRUB password:* stops someone at the console from editing boot parameters. Accepted because C02-L23 deliberately uses console boot editing; review if the VMs are ever shared.

**Fleet-scale paragraph (example):** At ten or a hundred servers, the same items would come from the CIS Benchmark for each OS version, chosen per level with documented exceptions, applied and re-checked continuously by configuration management (C14) rather than by hand, with results collected centrally (C24). This lesson's baseline maps to a subset of CIS Level 1 controls.

## Marking notes

- Evidence must be real command output; "configured" or "done" is not evidence.
- Outside-in tests must come from another machine.
- The three Lynis changes must be linked to threats, not just listed.
