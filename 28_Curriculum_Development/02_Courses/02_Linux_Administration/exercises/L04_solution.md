# C02-L04 Practical assignment: reference solution

Open only after you have a complete answer of your own. Paths are those of a default Ubuntu Server 24.04 and Rocky Linux 9 installation; the listings are illustrative (permissions as shipped by the distributions' packages), so compare them with your own servers.

| Item | ubu1 (Ubuntu 24.04) | rocky1 (Rocky 9) | Why there (FHS) |
|---|---|---|---|
| 1. Program and package | `/usr/sbin/sshd` (reached also as `/sbin/sshd` through the `/usr` merge link); package `openssh-server` (`dpkg -S /usr/sbin/sshd`) | `/usr/sbin/sshd`; package `openssh-server` (`rpm -qf /usr/sbin/sshd`) | Administrative programs installed by the package manager live in `/usr/sbin` |
| 2. Configuration | `/etc/ssh/sshd_config` (`-rw-r--r-- root root`) and `/etc/ssh/sshd_config.d/` (`drwxr-xr-x root root`) | `/etc/ssh/sshd_config` (`-rw------- root root`) and `/etc/ssh/sshd_config.d/` (`drwx------ root root`); Rocky ships a drop-in `50-redhat.conf` | Host-specific configuration belongs in `/etc`; drop-ins let packages and admins add settings without editing the main file |
| 3. Host keys | Private keys `ssh_host_*_key` are `-rw------- root root`: root only. Public keys `*.pub` are `-rw-r--r--`: everyone | Private keys `-rw-r----- root ssh_keys`: root and the `ssh_keys` group (used by a helper program); public keys `-rw-r--r--` | Keys identify this host, so they are host configuration in `/etc/ssh` |
| 4. Login messages (text log) | `/var/log/auth.log` | `/var/log/secure` | Logs are variable data in `/var/log`; the file names are family conventions |
| 5. Runtime files | `/run/sshd/` (a directory the service needs while running; with socket activation the daemon may also show a PID file `/run/sshd.pid`) | `/run/sshd.pid` (the main daemon's process ID) | Runtime state since boot belongs in `/run`, which is RAM-backed and empty after a reboot |
| 6. Filesystems | `/etc/ssh`: `/dev/mapper/ubuntu--vg-ubuntu--lv`, ext4 (`findmnt -T /etc/ssh`); `/run/sshd`: `tmpfs` | `/etc/ssh`: `/dev/mapper/rl-root`, xfs; `/run/sshd.pid`: `tmpfs` | Configuration must survive reboots (disk); runtime files must not (RAM) |

**Differences called out:** the authentication log name; the root filesystem type and device; Rocky's stricter permissions on `sshd_config` and its `ssh_keys` group; the form of the runtime files. The service is named `ssh` on Ubuntu (`ssh.service`, `ssh.socket`) and `sshd` on Rocky (C02-L11, C02-L19).

## Marking notes

- Accept either `/usr/sbin/sshd` or `/sbin/sshd` if the learner shows the link with `ls -ld /sbin` or `readlink -f`.
- Permissions may differ slightly by package version; mark the reasoning (private keys readable only by root, or root plus a dedicated group), not the exact string.
- Item 5 must come from the running server, not from memory; any `/run` path containing `sshd` that exists is acceptable.
- Item 6 must distinguish the disk filesystem from `tmpfs`. Common error: reporting `df -h` for `/` without showing that `/run` is a different filesystem.
