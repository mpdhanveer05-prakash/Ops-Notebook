# C02-L09 Practical assignment: reference solution

Open only after you have a complete answer of your own. Output values below are placeholders; your report must contain your machines' real output.

## inventory-ubu1.md (skeleton with the commands)

| # | Item | Command (Ubuntu 24.04) | Finding (example form) |
|---|---|---|---|
| 1 | OS and kernel | `. /etc/os-release; echo "$PRETTY_NAME"; uname -r` | Ubuntu 24.04.N LTS, kernel 6.8.0-NN-generic |
| 2 | Package count | `dpkg -l \| grep -c '^ii'` | NNN |
| 3 | Repositories | `apt-cache policy`; `grep -rE '^(Types\|URIs\|Suites\|Signed-By)' /etc/apt/sources.list.d/`; `ls -l /etc/apt/trusted.gpg /etc/apt/trusted.gpg.d/ 2>&1` | `archive.ubuntu.com` noble/-updates/-backports and `security.ubuntu.com` noble-security, signed by `/usr/share/keyrings/ubuntu-archive-keyring.gpg`; `pkgs.k8s.io v1.36`, signed by `/etc/apt/keyrings/kubernetes-v1.36.gpg`; no legacy keyring entries |
| 4 | Non-distribution packages | `apt policy kubectl` (origin of installed version); `apt list --installed 2>/dev/null \| grep ',local]'` | `kubectl 1.36.N-1.1` from pkgs.k8s.io; no local-only packages |
| 5 | Pending updates | `apt list --upgradable 2>/dev/null`; security only: `... \| grep -- -security` | N upgradable, of which M from `noble-security` |
| 6 | Holds | `apt-mark showhold` | `kubectl`: keeps the client at the cluster's minor; review at next cluster upgrade, end date proposed |
| 7 | Automatic updates | `cat /etc/apt/apt.conf.d/20auto-upgrades`; `systemctl list-timers 'apt-daily*'`; `ls -l /var/log/unattended-upgrades/` | Enabled ("1"/"1"); last run shown in LAST column and log date |
| 8 | Recommendations | from the above | e.g. 1) apply M pending security updates now and reboot if a kernel is among them; 2) review the kubectl hold on the date set; 3) keep the pkgs.k8s.io definition in version control |

## inventory-rocky1.md (skeleton with the commands)

| # | Item | Command (Rocky 9) | Finding (example form) |
|---|---|---|---|
| 1 | OS and kernel | `cat /etc/rocky-release; uname -r` | Rocky Linux release 9.N, kernel 5.14.0-NNN.el9 |
| 2 | Package count | `rpm -qa \| wc -l` | NNN |
| 3 | Repositories | `dnf repolist -v`; `grep -E '^\[\|baseurl\|mirrorlist\|gpgcheck\|gpgkey\|enabled' /etc/yum.repos.d/*.repo`; `rpm -qa 'gpg-pubkey*'` | baseos, appstream, extras (mirrorlist, `gpgcheck=1`, Rocky key); kubernetes (pkgs.k8s.io v1.36, `gpgcheck=1`, `gpgkey` set); flag any `gpgcheck=0` |
| 4 | Non-distribution packages | `dnf list installed \| grep -v -E '@(baseos\|appstream\|extras\|anaconda)'`; `dnf list extras` | `kubectl 1.36.0` from `@kubernetes` |
| 5 | Pending updates | `dnf check-update`; security: `dnf updateinfo list --security` | N updates, M security advisories (IDs RLSA-...) |
| 6 | Versionlocks | `dnf versionlock list` | `kubectl-0:1.36.0-...`: rolled back after the upgrade test; end date proposed |
| 7 | Automatic updates | `grep -E '^(upgrade_type\|apply_updates)' /etc/dnf/automatic.conf`; `systemctl list-timers dnf-automatic.timer`; `journalctl -u dnf-automatic -n 5` | security / yes; timer enabled; last run time |
| 8 | Recommendations | from the above | e.g. 1) remove the kubectl lock after verifying the fixed version; 2) `dnf needs-restarting -r` and plan a reboot; 3) document the kubernetes repository source and date |

## Marking notes

- Each fact needs its command, and the command must suit the distribution.
- Section 3 must include the distribution's own repositories and say how they are signed; missing them fails the criterion.
- Section 5 must separate security updates; "N updates" alone is not enough.
- Reward reports that flag real risks found (a legacy key, a forgotten hold, a pending kernel without a reboot) over long lists without conclusions.
