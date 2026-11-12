---
id: C02-L08
course: C02
module: C02-M3
title: Diagnosing "Permission denied"
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C02-L07]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 with SELinux enforcing (C02-L02)", "util-linux (namei, runuser, findmnt)", "acl (getfacl)", "e2fsprogs (lsattr, chattr)", "AppArmor 4.0 on Ubuntu 24.04 (aa-status)", "SELinux tools on Rocky 9 (getenforce, ls -Z, restorecon, semanage from policycoreutils-python-utils, ausearch from audit)", "systemd 255 (Ubuntu) / 252 (Rocky)"]
diagrams: []
labs: [C02-LAB08]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Diagnosing "Permission denied"

## 1. Lesson introduction

Monday morning, five messages arrive in the ops channel. Asha cannot read today's menu file although "it is world-readable". Ravi was added to the reports group on Friday and still cannot open the daily report. The new report-writer service has crashed 400 times overnight. On rocky1, the freshly moved Brewbase web page returns `403 Forbidden` even though `ls -l` shows the files are readable by everyone. And the deploy script fails to update a configuration file even when run with `sudo`.

All five say some version of "Permission denied" or "Operation not permitted", and all five have a different cause. A tired engineer tries `chmod 777` on each path, then `setenforce 0`, then runs the service as root. Two problems go away, three remain, and the server is now less secure than before anyone touched it.

C02-L07 taught how the kernel decides an access (diagram C02-D05). This lesson turns that decision into a **routine**: a fixed order of questions, each answered by one command, that finds the exact component that refuses the access. Then you fix that component, and only that, so the fix gives exactly the access the requirement asks for.

**The problem this lesson solves:** "Permission denied" is the most frequent error on any multi-user or multi-service Linux system, and the one most often "fixed" by making things insecure. A systematic check finds the real cause in minutes, keeps least privilege intact, and produces evidence you can write in an incident note.

## 2. Prerequisites

- You can read and set modes, ownership, special bits and ACLs, and you know how the kernel chooses owner, group or other ([C02-L07](L07_Permissions_Ownership_Special_Bits_And_ACLs.md)), including diagram C02-D05.
- You can create users and groups and know that group changes need a new login ([C02-L06](L06_Users_Groups_And_Sudo.md)).
- You can read `systemctl status` and know where a service's messages go, in outline ([C01-L09](../../01_IT_Fundamentals/lessons/L09_Applications_And_Services_How_Software_Runs.md)); C02-L11 and C02-L12 go deeper.
- ubu1 and rocky1 from C02-L02. rocky1 must have SELinux in **enforcing** mode (the default).

**Self-check:**
1. To read `/a/b/c.txt`, which permission do you need on `/a` and `/a/b`?
2. A file is `-rw-r-----` with owner `root` and group `ops`. Asha is in `ops` according to `/etc/group`. Name two reasons why her shell might still be refused.
3. What does the `+` at the end of `drwxr-x---+` tell you?

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** a systematic check (identity, path traversal, mode, ownership, ACL, MAC policy, mount options and attributes) to any access failure.
2. **Use** `namei`, `id`, `ps`, `stat`, `getfacl`, `findmnt` and `lsattr` to **locate** the exact component that denies access.
3. **Explain** SELinux and AppArmor modes, labels and profiles, **find** their denials, and **restore** a wrong SELinux label with `restorecon`.
4. **Fix** access failures without widening permissions beyond the requirement, and **verify** the fix as the affected identity.

## 4. Conceptual explanation

### 4.1 Two different errors: EACCES and EPERM

The kernel reports refused accesses with two different error numbers, and programs print their standard messages:

| Error | Message | Usually means |
|---|---|---|
| `EACCES` (13) | `Permission denied` | The permission check failed: missing `r`/`w`/`x` somewhere (mode, ACL), a security module (SELinux, AppArmor) refused, or a `noexec` mount stopped an execution |
| `EPERM` (1) | `Operation not permitted` | The operation is not allowed for this identity whatever the mode: changing ownership without root, deleting someone else's file in a sticky directory, modifying an **immutable** file (even as root), sending a signal to another user's process |
| `EROFS` (30) | `Read-only file system` | The filesystem is mounted read-only |

Reading which one you got is the first clue. "Even root gets Operation not permitted" points straight at attributes or a read-only medium, not at modes.

Applications often rewrap these. A web server shows `403 Forbidden` to the browser and writes the real `Permission denied` and path to its own error log. A Python program raises `PermissionError: [Errno 13] Permission denied: '/var/log/brewbase/orders.log'`. A systemd service shows `status=1/FAILURE` or, if it could not even execute its program, `status=203/EXEC`, and the journal holds the program's own message.

### 4.2 The systematic check

Work through these questions **in order**. Each one has a command, and each one can end the search. The order follows the kernel's own decision (C02-D05), with "who is asking" first because every later answer depends on it.

| # | Question | Command(s) | What a problem looks like |
|---|---|---|---|
| 1 | **Which identity** is the process running as, with which groups? | `id` in the same shell; `ps -o user,group,supgrp -p PID`; `grep -E '^(Uid|Gid|Groups)' /proc/PID/status`; `systemctl show SERVICE -p User -p Group` | Wrong user; group missing from the **process** although present in `/etc/group` |
| 2 | Can it **traverse every directory** on the path? | `namei -l /full/path`; `sudo runuser -u USER -- namei -l /full/path` | A directory without `x` for the class that applies |
| 3 | Do **mode and ownership** of the target allow the access? | `stat -c '%A %U:%G %n' PATH`; `ls -ld PATH` | Owner bits apply to the owner even when group/other bits are wider; wrong owner after a copy or restore |
| 4 | Does an **ACL** change the answer? | `getfacl -p PATH` (look for `#effective:` and the mask) | A `+` in `ls -l`; mask lower than the entry |
| 5 | Is the **filesystem** mounted read-only or `noexec`? Is the file **immutable** or append-only? | `findmnt -T PATH`; `lsattr PATH` | `ro` or `noexec` in the options; `i` or `a` in `lsattr` |
| 6 | Does a **security module** refuse it? | Rocky: `getenforce`, `ls -Z PATH`, `sudo ausearch -m AVC -ts recent`. Ubuntu: `sudo aa-status`, `sudo journalctl -k -g 'apparmor="DENIED"'` | An AVC or `apparmor="DENIED"` line naming the process and path |
| 7 | **Fix one thing, test as the identity, check nothing got wider** | `sudo runuser -u USER -- COMMAND`; `find PATH -perm -0002` | The access works; no new world-writable paths |

Steps 2 to 4 are the "classic" permission checks you know from L07. Steps 1, 5 and 6 are where experienced engineers find the problems that the classic checks cannot explain.

**Reproduce as the real identity.** Testing with your admin account (or with `sudo`) proves nothing about Asha or the `brewbase` service. Use `sudo runuser -u asha -- cat FILE` or `sudo -u brewbase test -w DIR && echo writable`. For a service, the definitive test is restarting it and reading its journal.

### 4.3 Identity: who is really asking

Most "but the permissions are right" puzzles end here.

- **Services do not run as you.** A unit file's `User=` decides (C02-L11); without it, the service runs as root. `systemctl show brewbase-orders -p User -p Group -p SupplementaryGroups` prints what systemd will use; `ps -o user,group,supgrp -C python3` shows what a running process actually has.
- **sudo changes the identity of one command, not of a redirection.** `sudo echo x > /etc/file` fails because the redirection `>` is done by your own shell before `sudo` runs. Use `echo x | sudo tee /etc/file` or `sudo sh -c 'echo x > /etc/file'`.
- **Group lists are fixed at login.** The kernel stores a process's supplementary groups when its session starts. `usermod -aG reports ravi` edits `/etc/group`; Ravi's existing shells, his `tmux` sessions and every service or job started from them keep the old list. Compare `id ravi` (reads the files, so shows the new group) with `id` typed in Ravi's old shell, or with the `Groups:` line of `/proc/PID/status` of his process (shows what the kernel will check).

  The fixes: log out completely and log in again (for SSH, close every session, including multiplexed ones); `newgrp reports` starts a **new shell** with that group as its primary group (useful for a quick test; exiting returns to the old shell); for a service, `systemctl restart` (systemd computes the group list again at each start).

### 4.4 Path traversal and `namei`

`namei -l PATH` splits a path into its components and prints owner, group and mode for each one, starting from `/`:

```text
f: /srv/brewbase/menu/today.txt
drwxr-xr-x root root /
drwxr-xr-x root root srv
drwx------ root root brewbase
drwxr-xr-x root root menu
-rw-r--r-- root root today.txt
```

Read it top to bottom for the identity in question: here every non-root user is stopped at `brewbase`, which has no `x` for group or other, although `today.txt` is world-readable. Run it **as the affected user** (`sudo runuser -u asha -- namei -l ...`) and `namei` prints `Permission denied` against the first component it cannot reach; the directory just above that component is the culprit.

The least-privilege fix is `x` for the class that needs it, not `r` and not `w`: `sudo chmod o+x /srv/brewbase` lets others pass through without listing it, or `755` if listing is part of the requirement.

`namei -l` follows symbolic links and shows each link and its target, which catches links pointing into private places. It does not show ACLs: a `+` is not printed, so check directories with `getfacl` when traversal looks allowed but fails.

### 4.5 SSH and its own permission rules

SSH adds a check of its own on top of the kernel's. With `StrictModes yes` (the default), the server refuses to use a user's `authorized_keys` if the home directory, `~/.ssh` or the file itself can be written by anyone other than the user (or root), because someone else could then add their key. The client symptom is just "Permission denied (publickey)", and the reason is only in the **server's** log:

```text
Authentication refused: bad ownership or modes for directory /home/asha
```

On Ubuntu that line is in `journalctl -u ssh` (and `/var/log/auth.log`); on Rocky in `journalctl -u sshd` (and `/var/log/secure`). The fix is to remove group and other write:

```bash
sudo chmod go-w /home/asha
sudo chmod 700 /home/asha/.ssh
sudo chmod 600 /home/asha/.ssh/authorized_keys
sudo chown -R asha:asha /home/asha/.ssh
```

The client is strict too: `ssh` refuses a private key file readable by others (`WARNING: UNPROTECTED PRIVATE KEY FILE!` ... `bad permissions`); `chmod 600 ~/.ssh/id_ed25519` fixes it. C02-L19 covers SSH in full; remember here that "Permission denied (publickey)" is often a mode problem on the server.

### 4.6 Mount options and file attributes

**Read-only mounts.** A filesystem can be mounted `ro` on purpose (a recovery mount, a container image layer, a snapshot) or by the kernel after it detects errors (ext4 `errors=remount-ro`, which is Ubuntu's default for the root filesystem). Every write then fails with `Read-only file system`, for root too. `findmnt -T PATH` shows which mount holds a path and its options; `dmesg` or `journalctl -k` explains an unexpected remount. Remounting read-write after an error without checking the disk (C02-L14) risks the data.

**noexec, nosuid, nodev.** `noexec` forbids running programs from that mount (`Permission denied` even with `x` bits), common on `/tmp`, `/dev/shm`, removable media and data volumes on hardened servers. `nosuid` makes the kernel ignore setuid/setgid bits there. `noexec` is a speed bump, not a wall: `bash script.sh` still works because bash only *reads* the file. The fix is to run programs from a proper location such as `/opt` or `/usr/local`, not to remove `noexec`.

**Immutable and append-only attributes.** ext4 and XFS support file **attributes**, separate from the mode and shown with `lsattr`:

| Attribute | Set with | Effect |
|---|---|---|
| `i` immutable | `sudo chattr +i FILE` | Nobody, root included, can modify, delete, rename or hard-link the file, or change its metadata |
| `a` append-only | `sudo chattr +a FILE` | Data can only be appended; no truncation, deletion or rename |

```text
----i---------e------- /etc/brewbase/orders.env
```

(`e` means the file uses extents, normal on ext4.) Administrators sometimes set `+i` to stop a configuration file being overwritten by a package or a careless script, then forget. Removing it needs root and the `CAP_LINUX_IMMUTABLE` capability: `sudo chattr -i FILE`. Treat an unexpected `i` attribute as a question ("who set this, and why?"), and record it in the incident note, because attackers also use it to make their changes hard to remove.

### 4.7 Mandatory access control: SELinux and AppArmor

The modes and ACLs from L07 are **discretionary access control (DAC)**: a file's owner decides who may access it. **Mandatory access control (MAC)** adds rules written by the system's security policy that even the owner and root cannot override. MAC confines what a *program* may do, so a compromised web server cannot read `/etc/shadow` or users' home directories even if the file modes would let it. In Linux, MAC is implemented by a **Linux Security Module (LSM)**. The kernel asks the LSM **after** the DAC check passes (C02-D05 step 7). MAC can only add refusals, never grant access.

The two families use different LSMs by default:

| | Rocky Linux 9 (RHEL family) | Ubuntu 24.04 |
|---|---|---|
| LSM | **SELinux** | **AppArmor** |
| Model | **Labels** (contexts) on every process, file and port; the policy says which process **type** may do what to which file **type** | **Profiles** per program, written in terms of **paths** the program may read, write or execute |
| Coverage | Almost every system service is confined | Selected programs have profiles; programs without one are unconfined |
| Modes | `enforcing` (deny and log), `permissive` (log only), `disabled` | Per profile: `enforce` (deny and log), `complain` (log only), unconfined |
| Status | `getenforce`, `sestatus` | `sudo aa-status` |
| Denials logged in | `/var/log/audit/audit.log` (`type=AVC`), read with `ausearch -m AVC` | Kernel log: `journalctl -k`, lines containing `apparmor="DENIED"` (or the audit log if `auditd` is installed) |

### 4.8 SELinux on rocky1

**Contexts.** Every file and process has an SELinux **context** of four fields, `user:role:type:level`. For everyday administration only the **type** (ending in `_t`) matters. `ls -Z` shows file contexts and `ps -eZ` process contexts:

```text
system_u:object_r:httpd_sys_content_t:s0 /usr/share/nginx/html
system_u:system_r:httpd_t:s0     1234 ?  00:00:00 nginx
```

The targeted policy says, roughly, "processes of type `httpd_t` (web servers, including nginx) may read files of type `httpd_sys_content_t`". A file of type `admin_home_t` (root's home) or `user_home_t` (users' homes) is off limits to `httpd_t` whatever its mode.

**Where labels come from.** A new file gets its type from the directory it is created in (by policy rules). The system also keeps a database of **default contexts by path** (`semanage fcontext -l`), e.g. `/usr/share/nginx/html(/.*)?` → `httpd_sys_content_t`. The trap: `mv` **keeps** the file's existing label, while `cp` creates a new file that gets the destination's label. So a site built in `/root/site` and moved with `mv` into the web root still carries `admin_home_t`, and nginx answers `403 Forbidden` with `Permission denied` in its error log.

**Fixing labels.**

- `restorecon -Rv PATH` resets files to the default context for their path (`-R` recursive, `-v` list what changed). This is the fix for "moved into a standard location".
- For a **non-standard** location (say `/srv/brewbase-web`), first teach the policy the new default, then restore: `sudo semanage fcontext -a -t httpd_sys_content_t '/srv/brewbase-web(/.*)?'` followed by `sudo restorecon -Rv /srv/brewbase-web`. `semanage` is in the `policycoreutils-python-utils` package.
- `chcon -t TYPE FILE` changes a label directly, but the next `restorecon` or a full relabel undoes it. Use it only to experiment.

**Finding denials.** Every SELinux refusal produces an **AVC** (access vector cache) record. `sudo ausearch -m AVC -ts recent` shows those from the last ten minutes; read `comm=` (the program), `name=` (the file), `scontext` (process type), `tcontext` (file type) and the permission in braces. If the `setroubleshoot-server` package is installed, `sudo sealert -a /var/log/audit/audit.log` adds plain-language advice; it is not installed in a minimal Rocky install.

**Booleans.** Some behaviours are switched by policy **booleans**, for example `httpd_can_network_connect` (may the web server make outgoing connections, needed for a reverse proxy). `getsebool -a | grep httpd` lists them; `sudo setsebool -P NAME on` changes one permanently.

**`setenforce 0` is a diagnostic, not a fix.** It switches the whole system to permissive until the next boot. If an access works in permissive mode and fails in enforcing mode, you have *proven* that SELinux is involved; switch back immediately with `sudo setenforce 1`, then fix the label, boolean or port. Disabling SELinux removes the protection for every service on the machine, and the course's skill validations fail any solution that does it.

### 4.9 AppArmor on ubu1

AppArmor profiles live in `/etc/apparmor.d/`, one file per program, named after its path (for example `usr.sbin.rsyslogd`). A profile lists paths with permissions such as `r`, `w`, `ix` (execute and inherit the profile). `sudo aa-status` shows how many profiles are loaded and which are in enforce or complain mode, and which running processes are confined.

When a confined program is refused, the kernel logs a line such as this (example; the fields are what matters):

```text
audit: type=1400 audit(...): apparmor="DENIED" operation="open" class="file" profile="rsyslogd" name="/srv/brewbase/logs/app.log" pid=812 comm="rsyslogd" requested_mask="wc" denied_mask="wc" fsuid=102 ouid=0
```

Read `profile=` (which profile), `name=` (which path), `denied_mask=` (`r` read, `w` write, `c` create, `x` execute). The fix is to use a location the profile already allows, or to add a **local override**: most Ubuntu profiles include `/etc/apparmor.d/local/<profile-file>`, where you add a line such as `/srv/brewbase/logs/** rw,` and reload with `sudo apparmor_parser -r /etc/apparmor.d/<profile-file>`. Editing the main profile works too but is overwritten by package updates. `aa-complain` (package `apparmor-utils`) switches one profile to complain mode for diagnosis, the AppArmor equivalent of a temporary `setenforce 0` for one program only.

### 4.10 Fix with least privilege

Once you know the component, choose the **narrowest** change that meets the requirement:

| Cause found | Narrow fix | Too wide (avoid) |
|---|---|---|
| Directory on the path lacks `x` | `chmod o+x DIR` (or `g+x` with the right group) | `chmod -R 755` of the tree; `777` |
| Service account cannot write its log directory | `chown brewbase:brewbase /var/log/brewbase; chmod 750` (or `LogsDirectory=` in the unit, C02-L11) | Run the service as root; `chmod 777` |
| New group not active | New login / `newgrp` / restart the service | Add the user to more groups; make the file world-readable |
| Wrong SELinux label | `restorecon` (plus `semanage fcontext` for new paths) | `setenforce 0`, `SELINUX=disabled` |
| AppArmor denial | Local profile override for that path | Disable AppArmor or the profile |
| Immutable file | `chattr -i`, make the change, and decide with the owner whether to set it again | Copy the file elsewhere and repoint the application |
| `noexec` mount | Run from a proper location | Remount without `noexec` |

Then **verify as the identity** and **check that nothing got wider**: `find PATH -perm -0002`, `getfacl`, and the original access test. Write the evidence (command and output) in the incident note.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| EACCES / EPERM | "Permission denied" (checks failed) / "Operation not permitted" (not allowed for this identity at all) | Each other |
| Supplementary groups | The extra groups a process carries, fixed at login | The groups listed in `/etc/group` |
| `namei -l` | Shows owner, group and mode of every component of a path | `ls -l` (shows only the last component) |
| Immutable attribute | `chattr +i`: nobody, including root, may change the file | A read-only mode (`444`), which root ignores |
| `noexec` | Mount option forbidding direct execution from that filesystem | Removing `x` bits |
| DAC / MAC | Owner-controlled permissions / policy-controlled rules even root's programs must obey | Each other |
| SELinux context / type | Security label on a file or process; the `_t` type is what policy rules use | File mode |
| AVC | An SELinux decision record; a denial in the audit log | An application error |
| `restorecon` | Resets files to the default SELinux context for their path | `chcon` (temporary manual change) |
| AppArmor profile | Path-based rules confining one program | An SELinux policy module |
| Enforcing / permissive (SELinux), enforce / complain (AppArmor) | Deny and log / log only | Enabled / disabled |

## 5. Architecture and working principles

The routine in section 4.2 is the access decision of diagram C02-D05 ([C02-L07 section 5](L07_Permissions_Ownership_Special_Bits_And_ACLs.md#5-architecture-and-working-principles)) walked by hand, with one addition at the front: establishing the identity, because the kernel's whole decision is made for one set of credentials.

| Kernel step (C02-D05) | Routine question | Evidence command | Error you see when it refuses |
|---|---|---|---|
| (input) credentials | 1 Identity | `id`, `/proc/PID/status`, `systemctl show -p User` | (none: it decides every later answer) |
| 1 path walk | 2 Traversal | `namei -l` | `Permission denied` |
| 2 filesystem and attributes | 5 Mounts and attributes | `findmnt -T`, `lsattr` | `Read-only file system`, `Operation not permitted`, `Permission denied` (noexec) |
| 3-6 owner, named user, groups, other | 3 Mode and ownership, 4 ACL | `stat`, `getfacl` | `Permission denied` |
| 7 security module | 6 MAC | `ausearch -m AVC`, `journalctl -k -g apparmor` | `Permission denied` (often shown as 403 by web servers) |

The routine checks mounts and attributes (5) after modes and ACLs (3, 4) although the kernel checks them earlier, because modes are the most frequent cause and the cheapest to read. If you got `Operation not permitted` or `Read-only file system`, jump to question 5 first.

**Where the evidence lives.** Permission problems are reported by the program that hit them, so know where each kind of program writes:

| Who was refused | Where to read the real error |
|---|---|
| Your shell command | The terminal (`Permission denied` with the path) |
| A systemd service | `systemctl status NAME` (last lines) and `journalctl -u NAME` |
| A web server | Its error log: `/var/log/nginx/error.log` on both distributions |
| sshd refusing a key | `journalctl -u ssh` (Ubuntu) or `journalctl -u sshd` (Rocky); `/var/log/auth.log` / `/var/log/secure` |
| SELinux | `/var/log/audit/audit.log` via `ausearch -m AVC` |
| AppArmor | Kernel log: `journalctl -k`, or `/var/log/audit/audit.log` if `auditd` is installed |

**One cause at a time.** Real incidents often have two layers: a directory without `x` *and* a wrong label. Fixing the first changes the error (or the AVC) rather than ending it. After each fix, repeat the original test as the original identity and go round the routine again until the access works.

## 6. Real-world engineering examples

**The release that broke the cache.** A team moved its application's cache from `/tmp` to `/srv/app/cache` after a cleanup job had been deleting it. The service started failing with `PermissionError: [Errno 13] Permission denied: '/srv/app/cache/menu.json'`. The on-call engineer checked the cache directory (`drwxr-x--- app app`), which looked right, and was about to `chmod 777` it. Running `namei -l` as the service user showed the real block: `/srv/app` had been created by a deploy script with `umask 077`, so it was `drwx------ root root`. One `chmod 755 /srv/app` fixed it; the deploy script now uses `install -d -m 755`.

**403 after a migration to a RHEL-family server.** A static site moved from an Ubuntu server to a RHEL-family one. The files were copied with `rsync` into the user's home and then `mv`'d into `/var/www/html`. Everything was `644`, nginx returned 403, and the error log said `open() ... failed (13: Permission denied)`. `ls -Z` showed `user_home_t`; `ausearch -m AVC -ts today` showed nginx (`httpd_t`) denied `read`. `restorecon -Rv /var/www/html` fixed it in one command. The team added the `restorecon` step to their deploy runbook instead of turning SELinux off, which had been the first suggestion.

**A key that worked yesterday.** After a colleague ran `chmod -R g+w /home` to "let the team share files", nobody could log in with SSH keys. Clients said only `Permission denied (publickey)`. The server's journal for `ssh.service` had one line per attempt: `Authentication refused: bad ownership or modes for directory /home/<user>`. Removing group write from the home directories restored access, and a shared directory with setgid and ACLs (C02-L07) replaced the original idea.

## 7. Technical demonstration

Run sections 7.1-7.4 on **ubu1** and 7.5 on **rocky1**, as your admin account. Clean-up commands are at the end of each part. UIDs, dates, PIDs and inode numbers differ on your machines.

### 7.1 A group that the shell does not have yet (Ubuntu 24.04)

```bash
sudo groupadd -f l08grp
sudo install -d -o root -g l08grp -m 0750 /srv/l08-secret
echo "secret recipe" | sudo tee /srv/l08-secret/note.txt >/dev/null
sudo chgrp l08grp /srv/l08-secret/note.txt && sudo chmod 640 /srv/l08-secret/note.txt
sudo usermod -aG l08grp "$USER"
id -nG "$USER" | tr ' ' '\n' | grep -x l08grp
id -nG | tr ' ' '\n' | grep -x l08grp || echo "not in this shell"
cat /srv/l08-secret/note.txt
grep Groups /proc/$$/status
```

```text
l08grp
not in this shell
cat: /srv/l08-secret/note.txt: Permission denied
Groups:	4 24 27 30 ... 1000
```

- `id -nG USER` reads `/etc/group`, so it shows the new group; `id -nG` without a name reports the **current process**, which does not have it.
- `/proc/$$/status` (`$$` is your shell's PID) lists the numeric groups the kernel will use. The new group's GID is missing. Your numbers differ.

Now get a shell that has it, test, and leave:

```bash
newgrp l08grp
cat /srv/l08-secret/note.txt
exit
```

```text
secret recipe
```

`newgrp` started a child shell with `l08grp` as its primary group; `exit` returns to the old shell, which still lacks it. A full logout and login fixes it for good. Clean up: `sudo rm -r /srv/l08-secret; sudo gpasswd -d "$USER" l08grp; sudo groupdel l08grp`.

### 7.2 Find the blocking directory with namei (Ubuntu 24.04)

```bash
sudo install -d -m 0700 /srv/l08-demo
sudo install -d -m 0755 /srv/l08-demo/menu
echo "espresso 2.40" | sudo tee /srv/l08-demo/menu/today.txt >/dev/null
sudo chmod 644 /srv/l08-demo/menu/today.txt
sudo runuser -u nobody -- cat /srv/l08-demo/menu/today.txt
namei -l /srv/l08-demo/menu/today.txt
```

```text
cat: /srv/l08-demo/menu/today.txt: Permission denied
f: /srv/l08-demo/menu/today.txt
drwxr-xr-x root root /
drwxr-xr-x root root srv
drwx------ root root l08-demo
                     menu - Permission denied
```

- `nobody` is an unprivileged account present on both distributions, handy for "does an ordinary user get through?" tests.
- Your admin account cannot pass `l08-demo` either, so `namei` reports the next component (`menu`) as refused: the directory **above** it, `l08-demo`, is the one without `x` for others. The exact spacing of that last line may differ. `sudo namei -l` shows every line.
- Least-privilege fix: `sudo chmod o+x /srv/l08-demo` (others may pass through but not list). Test again with `runuser -u nobody`.

### 7.3 Immutable: even root is refused (Ubuntu 24.04)

```bash
echo "ORDERS_PORT=8000" | sudo tee /srv/l08-demo/orders.env >/dev/null
sudo chattr +i /srv/l08-demo/orders.env
sudo lsattr /srv/l08-demo/orders.env
sudo sed -i 's/8000/3000/' /srv/l08-demo/orders.env
sudo rm /srv/l08-demo/orders.env
sudo chattr -i /srv/l08-demo/orders.env && sudo sed -i 's/8000/3000/' /srv/l08-demo/orders.env
sudo cat /srv/l08-demo/orders.env
```

```text
----i---------e------- /srv/l08-demo/orders.env
sed: cannot rename /srv/l08-demo/sedXXXXXX: Operation not permitted
rm: cannot remove '/srv/l08-demo/orders.env': Operation not permitted
ORDERS_PORT=3000
```

`sed -i` writes a temporary file (random name, shown here as `sedXXXXXX`) and renames it over the original; the rename is what the immutable attribute forbids. Note `Operation not permitted`, not `Permission denied`, although `sudo` was used. The number of dashes in `lsattr` output depends on the e2fsprogs version.

### 7.4 A noexec mount (Ubuntu 24.04)

```bash
sudo mkdir -p /mnt/l08-noexec
sudo mount -t tmpfs -o size=8M,noexec tmpfs /mnt/l08-noexec
printf '#!/bin/sh\necho hello from noexec\n' | sudo tee /mnt/l08-noexec/hi.sh >/dev/null
sudo chmod 755 /mnt/l08-noexec/hi.sh
/mnt/l08-noexec/hi.sh; echo "exit: $?"
sh /mnt/l08-noexec/hi.sh
findmnt -T /mnt/l08-noexec -o TARGET,FSTYPE,OPTIONS
```

```text
-bash: /mnt/l08-noexec/hi.sh: Permission denied
exit: 126
hello from noexec
TARGET          FSTYPE OPTIONS
/mnt/l08-noexec tmpfs  rw,noexec,relatime,size=8192k,inode64
```

The script has `x` bits and still cannot be executed; passing it to `sh` works, because `sh` only reads it. Exit 126 is "found but could not execute" (C01-L09). Clean up: `sudo umount /mnt/l08-noexec && sudo rmdir /mnt/l08-noexec && sudo rm -r /srv/l08-demo`.

### 7.5 A wrong SELinux label, found and fixed (Rocky 9, rocky1)

```bash
getenforce
sudo dnf install -y nginx policycoreutils-python-utils
sudo systemctl enable --now nginx
mkdir -p ~/l08-site && echo '<h1>Brewbase test page</h1>' > ~/l08-site/index.html
chmod 755 ~/l08-site && chmod 644 ~/l08-site/index.html
sudo mv ~/l08-site /usr/share/nginx/html/l08
sudo chown -R root:root /usr/share/nginx/html/l08
ls -Z /usr/share/nginx/html/l08/index.html
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/l08/
```

```text
Enforcing
...
unconfined_u:object_r:user_home_t:s0 /usr/share/nginx/html/l08/index.html
403
```

The mode is `644` and the owner root, so the classic checks all pass, yet nginx refuses. The label still says `user_home_t`, because `mv` kept it. Read the evidence:

```bash
sudo ausearch -m AVC -ts recent | tail -n 2
sudo tail -n 1 /var/log/nginx/error.log
```

```text
type=AVC msg=audit(...): avc:  denied  { read } for  pid=... comm="nginx" name="index.html" dev="dm-0" ino=... scontext=system_u:system_r:httpd_t:s0 tcontext=unconfined_u:object_r:user_home_t:s0 tclass=file permissive=0
... [error] ...: *1 "/usr/share/nginx/html/l08/index.html" is forbidden (13: Permission denied), client: 127.0.0.1, ...
```

The AVC names the program (`comm="nginx"`), the file, the process type `httpd_t`, the target type `user_home_t` and the refused permission. Depending on which step nginx reached first, your record may instead show `search` on the directory (`tclass=dir`) or `getattr`/`open` on the file; the cause is the same label. `permissive=0` means it was enforced. Fix the label and test again:

```bash
sudo restorecon -Rv /usr/share/nginx/html/l08
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1/l08/
```

```text
Relabeled /usr/share/nginx/html/l08 from unconfined_u:object_r:user_home_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
Relabeled /usr/share/nginx/html/l08/index.html from unconfined_u:object_r:user_home_t:s0 to unconfined_u:object_r:httpd_sys_content_t:s0
200
```

`restorecon` changed only the type, to the default for that path (`semanage fcontext -l | grep nginx` lists the rules). No mode changed and SELinux stayed enforcing. Clean up: `sudo rm -r /usr/share/nginx/html/l08`; keep nginx for the lab or remove it with `sudo dnf remove -y nginx`.

**If the web root were a new path** such as `/srv/brewbase-web`, `restorecon` alone would set its default type (`var_t`), which nginx still cannot read. Add a rule first: `sudo semanage fcontext -a -t httpd_sys_content_t '/srv/brewbase-web(/.*)?'`, then `sudo restorecon -Rv /srv/brewbase-web`.

### 7.6 AppArmor status and denials (Ubuntu 24.04, ubu1)

```bash
sudo aa-status | head -n 4
sudo journalctl -k -g 'apparmor="DENIED"' --no-pager | tail -n 3
ls /etc/apparmor.d/ | head
```

```text
apparmor module is loaded.
... profiles are loaded.
... profiles are in enforce mode.
   /usr/bin/man
-- No entries --
...
```

The counts depend on installed packages. "No entries" is the normal state: nothing has been refused. When something is, a line like the example in section 4.9 appears here, naming the profile, path and denied permission.

## 8. Hands-on lab

The full lab is in [`../labs/LAB08_Five_Ways_To_Be_Denied/README.md`](../labs/LAB08_Five_Ways_To_Be_Denied/README.md). Summary:

- **Objective:** a setup script breaks access in five ways; from five user complaints only, find each cause with the routine, fix it with least privilege, and write five short incident notes.
- **Environment and cost:** ubu1 for four faults and rocky1 for the SELinux fault (rocky1 runs all five); free; about 75 minutes; needs `sudo`.
- **Broken start:** `sudo bash setup.sh` applies the faults: a parent directory without `x`, a group membership not yet active in a running job, a service's log directory owned by root, a web page moved with the wrong SELinux label (rocky1), and an immutable configuration file.
- **Validation:** `sudo bash check.sh` fails right after setup and passes when every access works as the affected identity and no lab path is world-writable.
- **Cleanup:** `sudo bash cleanup.sh`, then `sudo bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser Linux terminal with five injected faults (without SELinux) to diagnose with the same routine.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Permission denied` on a file that is `-rw-r--r--` | A directory on the path without `x` | `namei -l` as the user; `chmod o+x` (or `g+x`) on that directory only |
| User added to a group, still refused | Session or job started before the change | Re-login, `newgrp`, restart the job or service; verify in `/proc/PID/status` |
| Works with `sudo`, fails as the service | Testing as the wrong identity | `sudo -u SERVICEUSER` / `runuser -u`; check `User=` with `systemctl show` |
| `sudo echo x > /etc/f` → `Permission denied` | The redirection runs in your unprivileged shell | `echo x \| sudo tee /etc/f` |
| `Operation not permitted` as root | Immutable or append-only attribute; or a sticky directory for non-root | `lsattr`; `chattr -i` after finding out who set it |
| `Read-only file system` | Mounted `ro`, possibly remounted after disk errors | `findmnt -T`; `journalctl -k` for I/O errors before remounting (C02-L14) |
| `Permission denied` running a script with `x` set | `noexec` mount, or no `r` for the user, or CRLF/shebang problem (C01-L09) | `findmnt -T`; run from a proper location |
| 403 from nginx, modes fine (Rocky) | Wrong SELinux type after `mv` or for a new path | `ls -Z`; `ausearch -m AVC -ts recent`; `restorecon` (+ `semanage fcontext`) |
| Works in permissive, fails in enforcing | SELinux policy denial (label, boolean or port) | Read the AVC; fix the label, boolean (`setsebool -P`) or port (`semanage port`); `setenforce 1` again |
| A confined program cannot reach a path (Ubuntu) | AppArmor profile does not allow it | `journalctl -k -g apparmor`; local override in `/etc/apparmor.d/local/` |
| SSH key refused after a `chmod` on home | `StrictModes` rejects group/world-writable home, `.ssh` or `authorized_keys` | Server journal; `chmod go-w ~`, `700 ~/.ssh`, `600 authorized_keys` |
| ACL looks right, access still refused | Mask lower than the entry, or traversal fails higher up | `getfacl` (`#effective:`), then `namei -l` |

**Debugging procedure in one line:** identity → path → mode and owner → ACL → mounts and attributes → MAC → fix one thing → test as the identity → check nothing got wider → write it down.

**Security mistakes to avoid:** `chmod 777` or `o+w` (the course's checks fail any world-writable lab path); running a service as root because it could not write its logs; `setenforce 0` or `SELINUX=disabled` left in place; disabling an AppArmor profile instead of adding a local rule; removing `noexec` from `/tmp`; adding users to `sudo`, `wheel`, `adm` or `root` groups to solve a file-access problem; removing an immutable attribute without asking who set it and why.

## 10. Best practices

- **Collect evidence before changing anything.** Write down the exact error, the identity and the output of `namei -l`, `stat`, `getfacl`, `findmnt -T`, `lsattr` and the MAC log. It makes the incident note honest and the fix reviewable.
- **Reproduce as the identity**, every time, with `runuser -u` or `sudo -u`, and test the fix the same way.
- **Prefer configuration over manual fixes** that drift: `LogsDirectory=`/`StateDirectory=` in units (C02-L11) create service directories with the right owner at every start; `install -d -m -o -g` in deploy scripts; `semanage fcontext` rules for non-standard paths.
- **Keep SELinux enforcing and AppArmor enabled.** Use permissive or complain mode only to confirm a diagnosis, for minutes, on one host.
- **Copy into SELinux-labelled locations with `cp` or `install`, or run `restorecon` after `mv`.** Make it part of every deploy.
- **Audit for drift**: world-writable files (`find / -xdev -perm -0002 -type f`), immutable files (`lsattr -R` on configuration trees), unexpected setuid files and ACLs.
- **Close the loop**: after a group change, tell the user to log out fully; after fixing a service's access, restart it and read its journal for the first successful write.

## 11. Knowledge check

1. **(Multiple choice)** Which error most strongly suggests an immutable attribute or a read-only medium rather than a mode problem?
   a) `Permission denied` for an ordinary user b) `Operation not permitted` for root c) `No such file or directory` d) `403 Forbidden`
2. **(Output interpretation)** As user `asha`, `namei -l /srv/brewbase/menu/today.txt` prints the lines for `/` and `srv`, then `brewbase` as `drwx------ root root`, then `menu - Permission denied`. Which component blocks Asha, and what is the least-privilege fix if all users should be able to read the menu?
3. **(Conceptual)** `id ravi` lists the group `reports`, but Ravi's running report job is still refused reading a file owned by group `reports` with mode `640`. Explain why, how to prove it with one file in `/proc`, and two ways to fix it.
4. **(Scenario)** On rocky1, a page moved with `mv` from `/home/admin/site` into `/usr/share/nginx/html/menu` returns 403. Modes are `755`/`644`. Which three commands give you the evidence, and which one command fixes it?
5. **(Conceptual)** Why is `setenforce 0` acceptable for one minute of diagnosis and never acceptable as the fix? What should you change instead?
6. **(Practical)** A service running as `brewbase` fails with `PermissionError: [Errno 13] Permission denied: '/var/log/brewbase/app.log'`. The directory is `drwxr-xr-x root root`. Give the commands to fix it with least privilege and to verify the fix.
7. **(Scenario)** A user's SSH key stopped working after someone ran `chmod 775 /home/meera`. The client says only `Permission denied (publickey)`. Where do you find the real reason on Ubuntu and on Rocky, and what is the fix?
8. **(Conceptual)** Compare SELinux and AppArmor in two sentences: how each decides what a program may access, and where each records denials.
9. **(Practical)** A script in `/mnt/data/tools` has mode `755` but fails with `Permission denied`; `bash /mnt/data/tools/run.sh` works. What do you check, with which command, and what is the right fix?

Answers with explanations: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 12. Practical assignment

**Write a permission-incident runbook and use it on a fresh fault.** Your team wants a one-page runbook that any on-call engineer can follow for "Permission denied".

1. Write `permission-denied-runbook.md` with: the seven questions of section 4.2 in order, for each one the exact command(s) for Ubuntu and for Rocky, what a positive finding looks like, and the least-privilege fix pattern. Add a short "never do" list.
2. Ask a colleague (or a study partner, on a snapshot of ubu1 or rocky1) to break access to one path you do not know in advance, using any cause from section 9. Use only your runbook to fix it.
3. Write the incident note for that fault: symptom (as reported), evidence (commands and the decisive output lines), cause, fix, verification (as the affected identity), prevention.

**Acceptance criteria:**

- The runbook covers identity, traversal, mode/owner, ACL, mounts and attributes, SELinux and AppArmor, each with a command for both distributions where they differ.
- The incident note's evidence contains the output line that proves the cause (for example the `namei` line, the AVC, the `lsattr` line or the `Groups:` line).
- The fix grants no more than the requirement: no world-writable path, no disabled MAC, no service switched to root, no extra group memberships.
- Verification was done as the affected identity, not as root.

Hints (open only after a real attempt): [`../exercises/L08_hints.md`](../exercises/L08_hints.md) · Reference solution (open last): [`../exercises/L08_solution.md`](../exercises/L08_solution.md)

## 13. Lesson summary

- `Permission denied` (EACCES) means a check failed; `Operation not permitted` (EPERM) means the operation is not allowed for this identity at all, even root for immutable files; `Read-only file system` (EROFS) means the mount.
- Diagnose in a fixed order: **identity**, **traversal**, **mode and owner**, **ACL**, **mounts and attributes**, **MAC**; then fix one thing and **test as the identity**.
- `namei -l` shows every component of a path; `/proc/PID/status` shows the groups a process really has; group changes need a **new login** or a **service restart**.
- `findmnt -T` reveals `ro` and `noexec`; `lsattr` reveals `i` (immutable) and `a` (append-only).
- **SELinux** (Rocky) checks labels: read AVCs with `ausearch -m AVC`, fix with `restorecon` (plus `semanage fcontext` for new paths); `setenforce 0` only proves a diagnosis.
- **AppArmor** (Ubuntu) checks per-program path profiles: `aa-status`, denials in `journalctl -k`, local overrides in `/etc/apparmor.d/local/`.
- The fix is the **narrowest** change that meets the requirement, verified as the affected identity, with nothing made world-writable.

## 14. Further learning

Optional. This lesson is complete without these.

- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Using SELinux" for RHEL 9 explains contexts, booleans, `semanage` and troubleshooting AVCs in depth, and applies to Rocky Linux 9.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the AppArmor page shows profile modes and local overrides on Ubuntu Server.
- [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) (SadServers): several free scenarios are permission and ownership faults on a real server, timed like an interview.
