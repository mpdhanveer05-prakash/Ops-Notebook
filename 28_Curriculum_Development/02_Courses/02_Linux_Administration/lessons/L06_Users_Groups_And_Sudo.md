---
id: C02-L06
course: C02
module: C02-M3
title: Users, groups and sudo
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C02-L05]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1: Rocky Linux 9 (C02-L02)", "shadow-utils / passwd tools: useradd, usermod, userdel, groupadd, gpasswd, passwd, chage, chpasswd", "adduser 3.137 (Ubuntu only)", "sudo 1.9.15 (Ubuntu 24.04), 1.9.5 (Rocky 9); visudo", "getent, id, groups, who, w, last, lastlog, runuser"]
diagrams: []
labs: [C02-LAB06]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Users, groups and sudo

## 1. Lesson introduction

Brewbase is hiring. On Monday two operations engineers and two developers start, and the head of engineering sends a short request: accounts for all four, the ops engineers allowed to restart the Brewbase services and nothing more, an account for the applications themselves, and, because people also leave, the removal of an engineer who resigned last week. The easy answers are dangerous: share one `admin` login, give everyone full `sudo`, run the application as root. Each of them has caused real breaches, and each makes it impossible to tell afterwards *who did what*.

Linux answers the request with accounts, groups and **sudo** rules. Every person gets an account of their own; groups collect people who need the same access; sudo grants exactly the administrative commands a role needs, records every use, and asks for the person's own password. Applications run as **service accounts** that cannot log in at all. This lesson teaches the files behind accounts, the commands that manage them on both families, and how to write a sudo rule that grants one task without granting the whole machine.

**The problem this lesson solves:** identity is the foundation of least privilege. Without named accounts, sensible groups and narrow sudo rules, every later control (file permissions, SSH keys, audit logs) protects nothing, because everyone is effectively root.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain users, permissions and the kernel's security boundary in outline | [C01-L03](../../01_IT_Fundamentals/lessons/L03_Operating_Systems_The_Software_In_Charge.md), section 4.7 |
| Read and edit files safely (`less`, `nano`, `cp -a` before editing), use pipes and `grep` | [C02-L05](L05_Working_With_Files_Text_And_Archives.md) |
| Read `ls -l` output, including owner and group | [C02-L04](L04_The_Filesystem_Hierarchy_And_Navigation.md), section 4.5 |
| Use `sudo` for single commands on ubu1 and rocky1 | [C02-L02](L02_Build_A_Reproducible_Linux_Lab_Ubuntu_Server_And_Rocky_Linux.md), section 4.5 |

**Self-check:**
1. In `-rw-r----- 1 syslog adm ... /var/log/syslog`, who owns the file and which group may read it?
2. Why did C02-L02 lock the root account on both servers?
3. What does `sudo !!` do?

Answers: (1) user `syslog` owns it; group `adm` may read it. (2) So that administrators work as themselves and every privileged action is tied to a named person. (3) Re-runs the previous command with sudo (C02-L03).

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the fields of `/etc/passwd`, `/etc/shadow` and `/etc/group`, and the UID and GID ranges for root, system accounts and people.
2. **Create, modify, lock and remove** users and groups on Ubuntu and Rocky Linux, including forcing a password change at first login.
3. **Grant** limited administrative rights with a command-limited rule in `/etc/sudoers.d`, validated with `visudo`, and **verify** it with `sudo -l`.
4. **Create** a non-login service account for an application.
5. **Investigate** who is logged in and who logged in recently with `who`, `w`, `last` and `lastlog`.

## 4. Conceptual explanation

### 4.1 Users, UIDs and the three account files

To the kernel, a user is a number: the **UID** (user ID). Every process runs with a UID and every file has an owning UID; permission checks compare the two (C02-L07). Names exist for people, and the mapping between names and numbers lives in text files in `/etc`.

**`/etc/passwd`** (readable by everyone; despite its name, no passwords) has one line per account and seven colon-separated fields:

```text
learner:x:1000:1000:C02 Learner:/home/learner:/bin/bash
│       │ │    │    │           │             └ 7 login shell (C02-L03)
│       │ │    │    │           └ 6 home directory
│       │ │    │    └ 5 comment ("GECOS"): full name, phone...
│       │ │    └ 4 primary group ID (GID)
│       │ └ 3 user ID (UID)
│       └ 2 "x": the password is in /etc/shadow
└ 1 user name
```

**`/etc/shadow`** (readable only by root) holds the password **hash** and the ageing rules, nine fields:

```text
learner:$y$j9T$...:20404:0:99999:7:::
│       │          │     │ │     │ │││
│       │          │     │ │     │ ││└ 9 reserved
│       │          │     │ │     │ │└ 8 account expiry date (days since 1970-01-01)
│       │          │     │ │     │ └ 7 days of grace after the password expires
│       │          │     │ │     └ 6 days of warning before it expires
│       │          │     │ └ 5 maximum days between changes (99999 = never expires)
│       │          │     └ 4 minimum days between changes
│       │          └ 3 date of last change in days since 1970-01-01; 0 = must change at next login
│       └ 2 password hash, or ! / * (locked or no password)
└ 1 user name
```

The hash prefix tells you the algorithm: **`$y$`** is yescrypt (Ubuntu's default since 22.04), **`$6$`** is SHA-512 crypt (Rocky 9's default). A hash beginning with **`!`** means the password is **locked**; `*` or `!` alone means the account has never had a usable password. Field 3 is a day count: 20404 days after 1 January 1970 is 12 November 2025.

**`/etc/group`** lists groups and their supplementary members, four fields: `ops:x:1001:asha,ravi` (name, password placeholder, GID, member list). **`/etc/gshadow`** is its root-only companion. A user has exactly one **primary group** (field 4 of `/etc/passwd`, used as the group of new files they create) and any number of **supplementary groups** (listed in `/etc/group`).

Do not edit these files with a text editor: the commands in section 4.3 lock the files, validate fields and update all four consistently. To *read* them, prefer **`getent`**, which also asks other configured sources (an LDAP or Active Directory directory on enterprise servers, C24): `getent passwd learner`, `getent group ops`.

### 4.2 UID ranges: root, system accounts and people

| Range | Who | Notes |
|---|---|---|
| **0** | **root** | The kernel gives UID 0 every privilege. The name does not matter: any account with UID 0 is root, which is why a second UID 0 account is a classic backdoor |
| 1-999 | **System accounts** for services | Ubuntu: 100-999 from `SYS_UID_MIN`/`SYS_UID_MAX` in `/etc/login.defs`; Rocky: 201-999 (0-200 are reserved for accounts with fixed numbers). Examples: `syslog`, `sshd`, `systemd-network` |
| **1000 and up** | **People** | `UID_MIN 1000` in `/etc/login.defs` on both families; `learner` is 1000 on both servers |
| 65534 | `nobody` | An account that owns nothing, used for unprivileged work |

The same ranges apply to GIDs. Audits and scripts (for example the C02-SV4 skill validation) select "human accounts" as UID 1000 or above.

### 4.3 Managing users and groups

The low-level tools come from the **shadow-utils** suite and exist on every distribution:

| Task | Command | Notes |
|---|---|---|
| Create a user | `sudo useradd -m -s /bin/bash -c "Asha Rao" -G ops asha` | `-m` creates the home directory from `/etc/skel`; `-s` the shell; `-c` the comment; `-G` supplementary groups |
| Set or change a password | `sudo passwd asha` | Interactive. In scripts: `echo 'asha:Temp-Pass-1' \| sudo chpasswd` |
| Force a change at first login | `sudo chage -d 0 asha` (or `sudo passwd -e asha`) | Sets field 3 of shadow to 0 |
| Show ageing | `sudo chage -l asha` | |
| Add to a group | `sudo usermod -aG ops asha` | **`-a` (append) is essential**: `-G` alone *replaces* all supplementary groups |
| Remove from a group | `sudo gpasswd -d asha ops` | |
| Lock / unlock the password | `sudo usermod -L asha` / `-U` (or `passwd -l` / `-u`) | Adds or removes `!` in front of the hash. SSH keys may still work: also expire the account to stop all logins |
| Expire the account | `sudo usermod -e 1 asha` (or `chage -E 0 asha`) | Blocks every PAM login method, including keys |
| Delete a user | `sudo userdel -r tom` | `-r` also removes the home directory and mail spool. Without it, the home directory stays, owned by a number that may later be reused |
| Create / delete a group | `sudo groupadd ops` / `sudo groupdel ops` | |
| Who am I, what can I be? | `id asha`, `groups asha` | `id` prints UID, primary GID and supplementary groups |

**Family differences.** On **Rocky**, `useradd` creates the home directory and uses `/bin/bash` by default; on **Ubuntu**, `useradd` without options creates **no home directory** and gives the shell `/bin/sh`, so always pass `-m -s /bin/bash` (they work everywhere). Home directories are created with mode 750 on Ubuntu 24.04 (`HOME_MODE` in `/etc/login.defs`) and 700 on Rocky.

**`adduser` on Ubuntu** is a friendlier Debian front end: `sudo adduser asha` creates the home directory, asks for the password and the full name interactively, and applies Ubuntu's policies. It is good for a person at a keyboard; scripts use `useradd` because it is non-interactive and identical on both families. (Older Debian tutorials pass `--gecos` to `adduser`; current versions call it `--comment`.) On Rocky, `adduser` is simply another name for `useradd`.

**New memberships need a new login.** A user's group list is read when they log in. After `usermod -aG ops asha`, any shell Asha already has open still lacks `ops`; she must log out and in again (or start a new session). Forgetting this is one of the commonest "but I added her to the group!" tickets (C02-L08).

### 4.4 Becoming root: `su` versus `sudo`

Two commands run things with another identity:

- **`su`** (substitute user) starts a shell as another user and asks for **that user's** password: `su - asha` needs Asha's password; `su -` (root) needs root's. With root locked on both course servers, plain `su -` cannot work, by design. The `-` makes it a login shell with the target's environment.
- **`sudo`** runs **one command** as root (or another user) after asking for **your own** password, if a rule in the **sudoers** policy allows it. Successful authentication is remembered for 15 minutes per terminal by default.

Why teams use `sudo` instead of sharing root's password:

| | Shared root password with `su` | Personal `sudo` rules |
|---|---|---|
| Who did it? | Logs show "root" | Each command is logged with the real user's name (`journalctl _COMM=sudo`; `/var/log/auth.log` on Ubuntu, `/var/log/secure` on Rocky) |
| Someone leaves | Change root's password everywhere and tell everyone else | Remove or lock one account |
| Limit what a role can do | Impossible: root is all or nothing | Rules can name exact commands |

Useful forms: **`sudo -l`** lists what *you* may run; **`sudo -l -U asha`** (as an administrator) lists Asha's rights; **`sudo -i`** starts a root login shell when you really need several commands in a row (it is logged, and every command inside it is root, so leave it with `exit` as soon as you can); **`sudo -u brewbase command`** runs a command as another user; **`sudo -k`** forgets your cached authentication.

### 4.5 The admin group: `sudo` on Ubuntu, `wheel` on Rocky

Both distributions ship a sudoers rule that gives one group full rights:

| | Ubuntu 24.04 | Rocky Linux 9 |
|---|---|---|
| Group | **`sudo`** | **`wheel`** |
| Rule in `/etc/sudoers` | `%sudo ALL=(ALL:ALL) ALL` | `%wheel ALL=(ALL) ALL` |
| Root account | No password: locked from the start | Locked by the installer by default (C02-L02) |
| First user | Added to `sudo` by the installer | Added to `wheel` when "administrator" is ticked |

Membership of these groups is **full root**: anyone in them can run any command, including a root shell. Grant it only to people who administer the whole server, and give everyone else command-limited rules.

### 4.6 Writing sudo rules safely: `/etc/sudoers.d` and `visudo`

The policy is `/etc/sudoers` plus every file in **`/etc/sudoers.d/`** (included by the `@includedir /etc/sudoers.d` line on Ubuntu and `#includedir /etc/sudoers.d` on Rocky; the `#` there is not a comment). Never edit `/etc/sudoers` itself: package updates may replace it, and one syntax error there can lock every administrator out of sudo. Add a **drop-in** file per purpose instead.

A rule has the form:

```text
WHO         WHERE = (AS_WHOM)   WHAT
%ops        ALL   = (root)      /usr/bin/systemctl restart brewbase-web.service, /usr/bin/systemctl restart brewbase-orders.service
│           │       │           └ commands, with FULL paths, and their exact arguments
│           │       └ the user(s) the commands may run as
│           └ host names this rule applies to (ALL is normal on a single server)
└ a user name, or %group
```

Rules about the **WHAT** part that matter for least privilege:

- **Use full paths** (`/usr/bin/systemctl`): a bare name would let a user run a program called `systemctl` from anywhere.
- **Arguments must match exactly.** The rule above allows `sudo systemctl restart brewbase-web.service`, but **not** `sudo systemctl restart brewbase-web` (without `.service`): a different argument list. Tell people which form to type, or list both.
- **A command without arguments allows any arguments**: `/usr/bin/systemctl` alone means "any `systemctl` subcommand on any unit", which includes stopping SSH.
- **Wildcards match more than you think.** In sudoers, `*` in arguments also matches spaces, so `/usr/bin/systemctl restart brewbase-*` would allow `systemctl restart brewbase-x ssh.service`, restarting anything. List the exact commands.
- **Never grant editors, shells, interpreters or file tools as root** (`vim`, `less`, `bash`, `python3`, `cp`, `tee`, `find`): most of them can start a shell or overwrite any file, which turns a narrow rule into full root. To let someone edit one file, use `sudoedit` (C02-L07 shows it).

**`visudo` is the only safe way to change sudoers.** `sudo visudo -f /etc/sudoers.d/brewbase-ops` opens the file in an editor and checks the syntax before saving; `sudo visudo -cf file` checks a file you wrote another way; `sudo visudo -c` checks the whole policy. Drop-in files must be owned by root, mode **0440**, and have names **without a dot or a trailing `~`** (sudo silently ignores `brewbase.conf` or `rules~` in `/etc/sudoers.d`). Keep a second root session open while you change sudo rules, so a mistake cannot lock you out.

A `Cmnd_Alias` gives a list of commands a name, which keeps longer policies readable:

```text
Cmnd_Alias BREWBASE_RESTART = /usr/bin/systemctl restart brewbase-web.service, \
                              /usr/bin/systemctl restart brewbase-orders.service
%ops ALL=(root) BREWBASE_RESTART
```

### 4.7 Service accounts: identities for programs

An application should run as its own unprivileged account, never as root and never as a person. If it is compromised, the attacker gets only what that account can do. A good **service account**:

- is a **system account** (`useradd --system`): UID below 1000, no password ageing, not shown on login screens;
- has **no login shell**: `/usr/sbin/nologin` prints "This account is currently not available." and exits, so nobody can log in as it, even with a password or key; `/bin/false` does the same silently;
- has **no usable password** (`useradd --system` leaves it locked);
- has **no home directory**, or a **system home** that holds its data, such as `/var/lib/brewbase` (`--home-dir /var/lib/brewbase --create-home`);
- is in **no admin group**.

```bash
sudo useradd --system --shell /usr/sbin/nologin --home-dir /var/lib/brewbase --create-home \
             --comment "Brewbase services" brewbase
```

Administrators who need to run a command as the service use `sudo -u brewbase command` (or `sudo -u brewbase -s` with an explicit shell when debugging); the account itself never logs in. In C02-L11 the Brewbase service runs as this account under systemd.

### 4.8 Who is here, and who was here?

| Command | Shows | Source |
|---|---|---|
| `who` | Logged-in users, terminal and login time (C02-L03) | `/run/utmp` |
| `w` | The same plus idle time, load average and what each user is running | `/run/utmp`, `/proc` |
| `last` | Login and logout history, newest first, including reboots (`last reboot`) | `/var/log/wtmp` |
| `lastb` (root) | Failed login attempts | `/var/log/btmp` |
| `lastlog` | The most recent login of **every** account; "**Never logged in**" identifies unused accounts | `/var/log/lastlog` |

These are the first commands of an access review and of a security investigation ("was anyone else on this server last night?"). The authentication log (`/var/log/auth.log` or `/var/log/secure`, C02-L04) and the journal give the detail, including every `sudo` command.

> **What changed.** The classic `utmp`/`wtmp`/`lastlog` files use 32-bit timestamps and stop working in 2038. Newer distributions are replacing them with `wtmpdb` and `lastlog2`, so on releases after Ubuntu 24.04 and Rocky 9 `last` and `lastlog` may be provided by those tools or missing. On the two course servers they work as shown here.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| UID / GID | The numbers the kernel uses for users and groups | User and group names (only labels for the numbers) |
| Primary group | The one group in `/etc/passwd`; new files get it | Supplementary groups listed in `/etc/group` |
| `/etc/shadow` | Root-only file with password hashes and ageing | `/etc/passwd`, which everyone can read and holds no hashes |
| Locked account | Password hash prefixed with `!`; password logins fail | An expired account (`usermod -e`), which blocks all logins including keys |
| System account | UID below 1000, for services | A person's account (UID 1000+) |
| `su` | Become another user with *their* password | `sudo`, which runs commands with *your* password under a policy |
| sudoers drop-in | A rule file in `/etc/sudoers.d/`, mode 0440, no dot in its name | Editing `/etc/sudoers` directly |
| `visudo` | Editor wrapper that validates sudoers syntax | Any text editor (no validation) |
| Least privilege | Granting only the access a task needs | Convenience ("just add them to sudo") |
| `nologin` | Shell that refuses interactive logins | Locking the password (keys could still work) |

## 5. Architecture and working principles

This lesson has no separate diagram; the flow below is the whole picture of what happens when Asha types `sudo systemctl restart brewbase-web.service`:

```text
asha's shell (UID 1001, groups asha ops)
  │ 1 runs /usr/bin/sudo, a setuid-root program: it starts with root's rights but checks before acting
  ▼
sudo
  │ 2 reads the policy: /etc/sudoers + /etc/sudoers.d/* (in order; the LAST matching rule wins)
  │ 3 finds "%ops ALL=(root) /usr/bin/systemctl restart brewbase-web.service, ..."
  │   asha is in ops (via /etc/group), the full path and arguments match exactly
  │ 4 asks PAM to authenticate ASHA (her password, checked against /etc/shadow),
  │   unless she authenticated in this terminal in the last 15 minutes
  │ 5 logs: who, where, as whom, which command (journal + auth.log / secure)
  │ 6 starts systemctl as root with a clean environment and a safe PATH (secure_path)
  ▼
systemctl (UID 0) asks systemd to restart the unit
```

If step 3 finds no rule, sudo prints `Sorry, user asha is not allowed to execute '...' as root on ubu1.` and logs the attempt; administrators should notice repeated refusals. If step 4 fails three times, sudo gives up. In every case the person is named.

**Login, the other path.** When a person logs in (console, SSH), the login program authenticates them through **PAM** (Pluggable Authentication Modules), which checks the password hash in `/etc/shadow`, whether it is locked or expired, and whether field 3 demands a change; then it starts their login shell from `/etc/passwd` with their UID, primary GID and **all supplementary groups as they are at that moment**. Every process they start inherits that identity. This is why group changes need a new login, why `nologin` stops service accounts at the last step, and why `chage -d 0` forces a password change before the shell appears.

## 6. Real-world engineering examples

**The shared admin account.** A small company's servers had one account, `admin`, whose password everyone knew. When a former contractor's laptop was stolen, the company could not tell whether anyone had used the account, because every log line said `admin`, and changing the password meant updating a dozen scripts. The fix took a week: named accounts for each engineer, an `ops` group with command-limited sudo, keys instead of passwords (C02-L19) and a quarterly access review using `lastlog` and the group lists.

**The wildcard that granted root.** A team allowed its support staff `ALL=(root) /usr/bin/less /var/log/*` so they could read logs. `less` can run shell commands (`!sh`), so the rule was full root, and `*` also matched `/var/log/../../etc/shadow`. A security review replaced it with membership of the `adm` group (Ubuntu) and `journalctl` access (C02-L12): read rights, no root at all.

**The application that ran as a person.** A team ran its API under the developer's account `ravi` because "it worked on his machine". When Ravi left and his account was removed, the service stopped and its files were left owned by a numeric UID. A dedicated service account, created by configuration management and documented in the runbook, would have made the person's departure irrelevant. That is the pattern C02-L11 uses for `brewbase-orders`.

## 7. Technical demonstration

Run on **ubu1** as `learner` (which has full sudo rights), then compare the marked commands on **rocky1**. These commands create a temporary user and group; the last block removes them. Outputs are examples: UIDs, dates and hashes differ.

### 7.1 Read the account files

```bash
getent passwd learner root syslog
getent group sudo
sudo getent shadow learner | cut -c1-20
id learner
grep -E '^(UID_MIN|UID_MAX|SYS_UID_MIN|SYS_UID_MAX)' /etc/login.defs
```

```text
learner:x:1000:1000:C02 Learner:/home/learner:/bin/bash
root:x:0:0:root:/root:/bin/bash
syslog:x:102:102::/nonexistent:/usr/sbin/nologin
sudo:x:27:learner
learner:$y$j9T$J4dQ
uid=1000(learner) gid=1000(learner) groups=1000(learner),4(adm),24(cdrom),27(sudo),30(dip),46(plugdev)
UID_MIN			 1000
UID_MAX			60000
#SYS_UID_MIN		  100
#SYS_UID_MAX		  999
```

- `syslog` is a system account: UID 102, home `/nonexistent`, shell `nologin`: the pattern of section 4.7.
- `learner`'s hash starts with `$y$` (yescrypt). On rocky1 it starts with `$6$`, and `id learner` shows `groups=1000(learner),10(wheel)`.
- Ubuntu's installer also put `learner` in `adm` (may read most logs), `cdrom`, `dip` and `plugdev`; your list may include more. In `/etc/login.defs` on Ubuntu the system range lines are commented out, meaning the built-in defaults (100-999) apply.

### 7.2 Create, inspect and change a test user

```bash
sudo groupadd demo-ops
sudo useradd -m -s /bin/bash -c "Demo User" -G demo-ops demo1
sudo passwd demo1
sudo chage -d 0 demo1
sudo chage -l demo1 | head -n 3
id demo1
ls -ld /home/demo1
```

```text
New password:
Retype new password:
passwd: password updated successfully
Last password change					: password must be changed
Password expires					: password must be changed
Password inactive					: password must be changed
uid=1001(demo1) gid=1002(demo1) groups=1002(demo1),1001(demo-ops)
drwxr-x--- 2 demo1 demo1 4096 Nov 12 10:30 /home/demo1
```

`useradd` created a private primary group `demo1` (GID 1002, because `demo-ops` took 1001) and the home directory with mode 750. Now see the `-a` trap with `usermod`:

```bash
sudo groupadd demo-dev
sudo usermod -G demo-dev demo1     # WITHOUT -a: replaces the supplementary list
id demo1
sudo usermod -aG demo-ops demo1    # with -a: appends
id demo1
```

```text
uid=1001(demo1) gid=1002(demo1) groups=1002(demo1),1003(demo-dev)
uid=1001(demo1) gid=1002(demo1) groups=1002(demo1),1001(demo-ops),1003(demo-dev)
```

Log in as `demo1` from the host (`ssh demo1@192.168.56.11`) to see the forced change: SSH asks for the current password, then says `You are required to change your password immediately (administrator enforced)` and asks for a new one twice before the session starts (and on Ubuntu then closes the connection, so you log in again).

### 7.3 A command-limited sudo rule

```bash
echo '%demo-ops ALL=(root) /usr/bin/systemctl restart cron.service' | sudo tee /tmp/demo-rule > /dev/null
sudo visudo -cf /tmp/demo-rule
sudo install -o root -g root -m 0440 /tmp/demo-rule /etc/sudoers.d/demo-ops
sudo visudo -c
sudo -l -U demo1
```

```text
/tmp/demo-rule: parsed OK
/etc/sudoers: parsed OK
/etc/sudoers.d/README: parsed OK
/etc/sudoers.d/demo-ops: parsed OK
Matching Defaults entries for demo1 on ubu1:
    env_reset, mail_badpass, secure_path=/usr/local/sbin\:/usr/local/bin\:/usr/sbin\:/usr/bin\:/sbin\:/bin\:/snap/bin, use_pty

User demo1 may run the following commands on ubu1:
    (root) /usr/bin/systemctl restart cron.service
```

(On rocky1 the service is `crond.service` and the defaults list differs.) `install` copies the file and sets owner and mode in one step. Ask sudo about specific commands; it prints the command when allowed and exits with status 1 when not:

```bash
sudo -l -U demo1 /usr/bin/systemctl restart cron.service; echo "status $?"
sudo -l -U demo1 /usr/bin/systemctl stop cron.service; echo "status $?"
```

```text
/usr/bin/systemctl restart cron.service
status 0
status 1
```

Now break the syntax on purpose to see what `visudo` protects you from:

```bash
echo '%demo-ops ALL=(root) /usr/bin/systemctl restart cron.service,' > /tmp/bad-rule
sudo visudo -cf /tmp/bad-rule; echo "status $?"
```

```text
/tmp/bad-rule:1:66: syntax error
%demo-ops ALL=(root) /usr/bin/systemctl restart cron.service,
                                                                 ^
status 1
```

Had that line been written straight into `/etc/sudoers.d/`, sudo would refuse to run for **everyone** until it was fixed (with the root account locked, the repair would need the rescue methods of C02-L23).

### 7.4 A service account and a refused login

```bash
sudo useradd --system --shell /usr/sbin/nologin --home-dir /var/lib/demo-svc --create-home --comment "Demo service" demo-svc
getent passwd demo-svc
sudo su demo-svc -c whoami; echo "status $?"
sudo -u demo-svc whoami
```

```text
demo-svc:x:998:998:Demo service:/var/lib/demo-svc:/usr/sbin/nologin
This account is currently not available.
status 1
demo-svc
```

The UID comes from the system range, counting down from 999 (yours may differ). `su` must start the account's shell, which is `nologin`, so it is refused; `sudo -u` runs one command directly as the account, which administrators use for maintenance.

### 7.5 Who is here, who was here, and clean up

```bash
w
last -n 3
sudo lastlog -u demo1
sudo rm /etc/sudoers.d/demo-ops
sudo userdel -r demo1; sudo userdel -r demo-svc
sudo groupdel demo-ops; sudo groupdel demo-dev
getent passwd demo1 || echo "demo1 is gone"
```

```text
 10:41:07 up  1:47,  2 users,  load average: 0.00, 0.01, 0.00
USER     TTY      FROM             LOGIN@   IDLE   JCPU   PCPU  WHAT
learner  tty1     -                08:54    1:46m  0.05s  0.03s -bash
learner  pts/0    192.168.56.1     09:15    1.00s  0.21s  0.01s w
learner  pts/0        192.168.56.1     Thu Nov 12 09:15   still logged in
demo1    pts/1        192.168.56.1     Thu Nov 12 10:33 - 10:33  (00:00)
reboot   system boot  6.8.0-87-generic Thu Nov 12 08:54   still running
Username         Port     From             Latest
demo1            pts/1    192.168.56.1     Thu Nov 12 10:33:14 +0000 2026
userdel: demo1 mail spool (/var/mail/demo1) not found
demo1 is gone
```

`userdel -r` warns that there was no mail spool to delete; that is harmless. `w` shows the load average and what each session is doing; `last` shows the `demo1` session from 7.2 and the last boot.

**Common errors.** `useradd: user 'asha' already exists`: check with `id asha`. `usermod: group 'ops' does not exist`: create it first. `userdel: user tom is currently used by process 2381`: end the user's processes (`sudo pkill -u tom`) and retry. `sudo: /etc/sudoers.d/x is world writable` or `bad permissions`: fix with `chmod 0440`. `asha is not in the sudoers file.` (older wording) or `Sorry, user asha may not run sudo on ubu1.`: no rule matches; check with `sudo -l -U asha`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_Onboard_The_Brewbase_Ops_Team/README.md`](../labs/LAB06_Onboard_The_Brewbase_Ops_Team/README.md). Summary:

- **Objective:** from a written request, create four user accounts in two groups, force a password change at first login, allow the `ops` group to restart only the Brewbase services via sudo, create a `brewbase` service account, then offboard one user.
- **Environment and cost:** ubu1, then repeat on rocky1 to see the family differences; free; about 60 minutes.
- **You will:** read request BB-2230; create groups and users with `useradd`; set temporary passwords and expire them; write and validate a drop-in sudo rule; create the service account; remove Tom properly; verify everything with `id`, `chage -l`, `sudo -l -U` and a test login.
- **Validation:** `bash check.sh` tests accounts, groups, forced password change, that sessions start for people and are refused for `brewbase`, and the `sudo -l` results (allowed and refused commands).

**Browser practice:** this lesson's page has a browser terminal where you can create users and groups and write sudo rules with no risk to your servers.

## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| A user lost all their groups except one | `usermod -G group user` without `-a` | Re-add the groups with `usermod -aG`; always use `-aG` |
| "I added her to ops but she still cannot..." | Her session started before the change | Log out and in again; check with `id` in the new session |
| New Ubuntu user has no home and a `$` prompt without colours | `useradd` without `-m -s /bin/bash` | `sudo mkhomedir_helper user` or recreate; `usermod -s /bin/bash user` |
| `sudo` refuses everyone: `parse error in /etc/sudoers.d/...` | A drop-in with a syntax error | Use another session that still has root (`sudo -i` opened beforehand) or the rescue steps of C02-L23; always `visudo -cf` first |
| A new drop-in has no effect | File name contains a `.` or ends in `~`, or the argument form differs (`brewbase-web` vs `brewbase-web.service`) | Rename (`brewbase-ops`); check with `sudo -l -U user command` |
| A user locked with `usermod -L` still logs in | SSH key authentication does not use the password | Also expire the account: `usermod -e 1 user`, or remove the key (C02-L19) |
| `userdel -r` says the user is in use | The user has running processes | `sudo pkill -u user`, then retry |
| Files show a number instead of an owner | Their owner was deleted; the UID may be reused later by someone else | `sudo find / -nouser -ls 2>/dev/null`; reassign or archive them before reusing UIDs |

**Debugging procedure for "permission to run something as root":** (1) `id user` in a *fresh* session: right groups? (2) `sudo -l -U user`: which rules apply? (3) `sudo -l -U user /full/path args`: does the exact command match? (4) `sudo visudo -c`: is the policy valid? (5) read the log: `sudo journalctl _COMM=sudo -n 20`.

**Security mistakes.** Adding people to `sudo`/`wheel` "temporarily" and never removing them; sudo rules for editors, shells or `systemctl` without arguments; `NOPASSWD:` for humans; a second UID 0 account; running applications as root or as a person; leaving accounts of people who left (find them with `lastlog` and HR lists).

## 10. Best practices

- **One person, one account**; no shared logins, and root stays locked.
- **Grant through groups, not individuals**: rules name `%ops`, and joining or leaving the team is one `usermod`/`gpasswd` command.
- **Least privilege in sudo**: full paths, exact arguments, no wildcards in arguments, no shells or editors; full `sudo`/`wheel` only for real server administrators.
- **One drop-in file per purpose** in `/etc/sudoers.d`, root-owned, mode 0440, named without dots, with a comment saying who asked for it and why (ticket number); always validated with `visudo`.
- **Temporary passwords are expired at creation** (`chage -d 0`) and sent through a secure channel, never in chat or email; keys replace passwords for SSH (C02-L19).
- **Offboard in order**: lock and expire the account, end sessions, archive anything the business needs from the home directory, then `userdel -r`; record it in the change log.
- **Service accounts** are system accounts with `nologin`, no password, a home under `/var/lib` if they need one, and no admin groups.
- **Review access regularly**: `getent group sudo wheel ops`, `lastlog`, and a script like the C02-SV4 audit.

## 11. Knowledge check

1. **(Multiple choice)** Which file holds password hashes?
   a) `/etc/passwd` b) `/etc/shadow` c) `/etc/group` d) `/etc/sudoers`
2. **(Output interpretation)** Explain each field: `ravi:x:1002:1002:Ravi Menon:/home/ravi:/bin/bash`.
3. **(Output interpretation)** In `/etc/shadow`, `lena:!$y$j9T$abc...:0:0:99999:7:::`. What two facts about Lena's password does this line tell you?
4. **(Multiple choice)** After `sudo usermod -G dev asha` (no `-a`), Asha was in `ops` and `adm`. What is she in now?
   a) `ops`, `adm`, `dev` b) only her primary group and `dev` c) only `dev`, with no primary group d) unchanged
5. **(Practical)** Write a drop-in sudo rule that lets members of `support` run `journalctl` for the brewbase-web unit only, and the command you use to validate it before installing.
6. **(Conceptual)** Why is `%ops ALL=(root) /usr/bin/systemctl restart brewbase-*` dangerous?
7. **(Scenario)** A colleague locked a departed engineer's account with `passwd -l`, but the security team sees an SSH login from that account the next day. Explain and fix.
8. **(Conceptual)** Give three properties of a good service account and the `useradd` options that produce them.
9. **(Practical)** On Rocky, how do you give a new administrator full sudo rights, and how would the same be done on Ubuntu?
10. **(Scenario)** You need to find accounts on a server that have never been used. Which command, and what do you look for?

Answers with explanations: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 12. Practical assignment

**An access review and fix for rocky1.** Brewbase's auditor asks for an access review of **rocky1** after LAB06 has been done there too.

**Requirements:**
1. Produce a table of every **human** account (UID 1000 and above): name, full name, groups, password status (set/locked/must change, from `chage -l` or `/etc/shadow`), last login (`lastlog`), and whether it can use sudo (and for what) from `sudo -l -U`.
2. List every account with **UID 0** and every member of `wheel`, and confirm that root is locked.
3. Add a support engineer `meera` ("Meera Iyer") who may **read the journal of the brewbase services** (`/usr/bin/journalctl -u brewbase-web.service` and `/usr/bin/journalctl -u brewbase-orders.service`) via sudo and nothing else; validate the rule and prove one allowed and one refused command with `sudo -l -U meera <command>`.
4. Find any files on the system owned by no user (`find / -nouser`), and say what you would do with them.
5. Write three recommendations for the auditor, each tied to a line of your table.

**Acceptance criteria:**
- The table lists every account with UID of 1000 or more and no system accounts, and its data matches the server.
- Only `root` has UID 0, and root's password status is locked.
- Meera's rule is in its own drop-in file, mode 0440, passes `visudo -c`, and `sudo -l -U meera /usr/bin/journalctl -u ssh` is refused.
- The recommendations are specific (name the account or rule) and justified by least privilege.

Hints (open only after a real attempt): [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Reference solution (open last): [`../exercises/L06_solution.md`](../exercises/L06_solution.md)

## 13. Lesson summary

- Users and groups are **numbers** (UID, GID) mapped to names in **`/etc/passwd`** and **`/etc/group`**; password hashes and ageing are in root-only **`/etc/shadow`**. Read them with `getent`.
- **UID 0** is root; **1-999** are system accounts; **1000+** are people.
- **`useradd -m -s /bin/bash -c ... -G ...`**, `usermod -aG` (never forget `-a`), `passwd`/`chpasswd`, **`chage -d 0`**, `usermod -L -e 1`, **`userdel -r`**, `groupadd`, `gpasswd -d`, `id`, `groups`; Ubuntu also has the interactive `adduser`.
- **`sudo`** runs single commands with your own password under a policy and logs them; **`su`** needs the target's password. `sudo -l`, `sudo -l -U user`, `sudo -i`.
- Full admin rights come from the **`sudo` group (Ubuntu)** or **`wheel` (Rocky)**; root is locked on both.
- Narrow rights go in **`/etc/sudoers.d/` drop-ins**, root-owned, 0440, with full paths and exact arguments, always validated with **`visudo`**.
- **Service accounts** are system accounts with `/usr/sbin/nologin`, no password and a system home or none.
- **`who`, `w`, `last`, `lastlog`** answer "who is here" and "who was here".

## 14. Further learning

Optional. This lesson is complete without these.

- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the user management and security pages for 24.04.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): *Configuring basic system settings* covers users, groups and sudo exactly as Rocky Linux 9 implements them.
- [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) (Center for Internet Security): the account and sudo sections show how organisations audit what this lesson configures (C24 goes further).
