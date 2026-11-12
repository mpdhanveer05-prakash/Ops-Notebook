---
id: C02-L21
course: C02
module: C02-M7
title: Linux security and hardening basics
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L19, C02-L09]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "ufw 0.36.2 (Ubuntu)", "firewalld (Rocky 9 default)", "unattended-upgrades and needrestart (Ubuntu)", "dnf-automatic and dnf needs-restarting (Rocky)", "fail2ban (Ubuntu archive; EPEL on Rocky)", "AppArmor (Ubuntu), SELinux (Rocky)", "libpam-pwquality (Ubuntu), libpwquality (Rocky)", "Lynis 3.x (Ubuntu archive; EPEL on Rocky)", "ss, last, lastb, journalctl"]
diagrams: [C02-D15]
labs: [C02-LAB21]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Linux security and hardening basics

## 1. Lesson introduction

Put a new Linux server on any network that the internet can reach and, within minutes, its SSH port starts receiving login attempts for users called `admin`, `test` and `oracle`. Nobody targeted it. Automated scanners walk the whole IPv4 address space continuously, trying default passwords, known vulnerabilities in old software and services that should never have been exposed. The lab servers on your host-only network are hidden from that traffic, but the servers you will run at work are not, and the habits you build here are the ones you will use there.

**Hardening** is the work of reducing what an attacker can reach and what they can do once they reach it. It is not one product or one setting: it is a short list of layered measures, each answering a specific threat. Keep software patched so known holes close. Run only the services you need. Let the host firewall admit only the traffic you expect. Let SSH accept only keys, and ban addresses that keep guessing. Give people only the privileges their job needs, and log what they do with them. Keep AppArmor or SELinux enforcing, so that a compromised service is still boxed in.

**The problem this lesson solves:** "make the server secure" is too vague to act on, and the usual response is either nothing or a copy-pasted list of settings nobody understands. You will apply a concrete 15-item baseline to ubu1 and rocky1, learn which threat each item reduces, audit the result with free tools, and know where a single-server baseline stops and fleet-scale benchmarks (CIS, owned by C24) take over.

## 2. Prerequisites

- Key-only SSH with hardening drop-ins on both VMs, and the second-session rule (C02-L19, C02-L20).
- Installing, updating and querying packages with `apt` and `dnf`, and enabling EPEL on Rocky (C02-L09, C02-L10).
- Users, groups and the `sudo`/`wheel` difference; sudoers drop-ins edited with `visudo` (C02-L06).
- AppArmor and SELinux in outline: what "enforcing" means and how to read a denial (C02-L08).
- systemd units and the journal (C02-L11, C02-L12), and `ss -tulpn` (C02-L18).
- Static host-only addresses from your lab inventory. This lesson's examples use the network **192.168.56.0/24**, ubu1 at .11 and rocky1 at .12; brewbase-orders listens on **port 3000** (C02-L11).

**Self-check:**
1. On which file does a sudoers mistake lock out every administrator, and which command prevents it?
2. What does `getenforce` print on a correctly configured rocky1?
3. Which command shows every listening TCP and UDP socket with its process?

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** a baseline hardening checklist to Ubuntu and Rocky servers: updates, minimal services, SSH, host firewall, brute-force protection and MAC enforcing.
2. **Configure** a host firewall with ufw on Ubuntu and firewalld on Rocky that allows only required services from the required network.
3. **Audit** logins, sudo use and listening services, and **explain** what each finding means.
4. **Justify** each hardening step by the threat it reduces, and **identify** where fleet-scale benchmarks such as CIS take over.

## 4. Conceptual explanation

### 4.1 A threat model in outline

A **threat model** is a short, honest answer to: who might attack this system, through what, and what would they want? For a small Linux server that runs one application, four threats cover most real incidents:

| Threat | How it happens | Example |
|---|---|---|
| **Exposed services** | A program listens on a network port that should not be reachable, or listens more widely than needed | A database or debug web server bound to `0.0.0.0`, forgotten after a test |
| **Weak credentials** | Passwords that can be guessed, reused or brute-forced; keys that are shared or never removed | Password SSH on an internet address; a former colleague's key in `authorized_keys` |
| **Unpatched software** | A published vulnerability in a package nobody updated | A remotely exploitable flaw in an old library used by a web-facing service |
| **Privilege misuse** | Someone (or some malware) with a foothold uses more rights than the task needs | A service running as root; a user with unrestricted sudo who should only restart one service |

Hardening measures map onto these threats. If a measure does not reduce one of them (or help you notice an attack), question whether it is worth its cost: every control adds something to maintain and something that can break.

**Attack surface** is the sum of everything an attacker can interact with: listening ports, accounts that can log in, software versions with known holes. Most of this lesson is about making it smaller.

**Defence in depth** means no single control is trusted to stop everything. If the firewall is misconfigured, SSH still requires a key; if a service is compromised, AppArmor or SELinux still limits what its process may touch; if all of that fails, the logs show what happened. Diagram C02-D15 (section 5) shows the layers.

### 4.2 Patching: cadence, automation and restarts

Most successful attacks use vulnerabilities for which a fix already exists. Patching closes them, so it is the measure with the best return.

- **Cadence.** Security updates for a distribution arrive continuously. A sensible small-server policy: security updates are installed **automatically every day**; all other updates are applied **in a planned window** (weekly or monthly) after a quick test; kernel updates take effect only after a **reboot**, which is scheduled (C02-L25 plans it).
- **Ubuntu: `unattended-upgrades`.** Installed and enabled on Ubuntu Server by default. Two settings in `/etc/apt/apt.conf.d/20auto-upgrades` switch it on (`APT::Periodic::Update-Package-Lists "1";` and `APT::Periodic::Unattended-Upgrade "1";`), and `/etc/apt/apt.conf.d/50unattended-upgrades` says which origins are allowed; by default only the `-security` pocket (and Ubuntu Pro/ESM security where attached). Results are logged in `/var/log/unattended-upgrades/`. `sudo unattended-upgrade --dry-run --debug` shows what it would do.
- **Rocky: `dnf-automatic`.** Installed as a package; `/etc/dnf/automatic.conf` sets `upgrade_type = security` and `apply_updates = yes`, and `systemctl enable --now dnf-automatic.timer` runs it daily. Rocky publishes security advisories (errata), so `dnf updateinfo list --security` shows what is pending.
- **Restarts after updates.** Updating a library on disk does not change programs already running with the old copy in memory. **`needrestart`** (Ubuntu) lists services using outdated libraries and, on Ubuntu 24.04, restarts most of them automatically after apt runs; it also reports whether a newer kernel is waiting for a reboot. On Rocky, **`dnf needs-restarting -s`** lists services to restart and **`dnf needs-restarting -r`** says whether a reboot is required (exit code 1 when it is). Both are used again in C02-L25.

**What changed:** older guides for RHEL 7 and CentOS 7 use `yum-cron`; on Rocky 9 it is `dnf-automatic`. Older Ubuntu guides show `needrestart` prompting interactively during upgrades; Ubuntu 24.04 reworked it to restart services by default.

### 4.3 Minimal services: what is listening, and should it be?

Every listening socket is a door. The review is simple:

```bash
sudo ss -tulpn
```

`-t` TCP, `-u` UDP, `-l` listening only, `-p` show the process (needs sudo), `-n` numbers instead of names. For each line ask three questions: **what process is this** (the `users:(("name",pid=...))` column, then `systemctl status PID` to find its unit), **does the server's job need it**, and **does it need to listen on all addresses** (`0.0.0.0` or `[::]`) rather than loopback (`127.0.0.1`)?

| Typical finding | Verdict |
|---|---|
| `sshd` (or `systemd` holding `ssh.socket`) on `0.0.0.0:22` | Needed; restrict with the firewall |
| `python3` (brewbase-orders) on `0.0.0.0:3000` | Needed; restrict to the host-only network |
| `systemd-resolve` on `127.0.0.53:53` | Local DNS stub; loopback only, fine |
| `chronyd` on `127.0.0.1:323` (UDP) | Local time-service control port, fine |
| `cupsd`, `rpcbind`, an old FTP or debug web server on `0.0.0.0` | Not needed on this server: disable and remove |

To remove a service: `sudo systemctl disable --now NAME`, then remove its package (`apt remove`, `dnf remove`) so updates stop maintaining something unused. If you are unsure whether anything depends on it, **disable first, observe, then remove**. `systemctl mask NAME` goes further and prevents anything from starting it.

### 4.4 The host firewall: ufw and firewalld

A **host firewall** filters network traffic on the server itself, so it protects the server even when the network around it is flat or misconfigured. Both lab distributions use the kernel's netfilter framework underneath; you configure it through a front end. How packet filtering works inside the kernel (tables, chains, hooks, nftables syntax, stateful tracking) is taught in C04; here you need the administration commands and a clear policy.

**The policy for the lab servers:** deny incoming traffic by default; allow SSH (22/tcp) and brewbase-orders (3000/tcp) **only from the host-only network** 192.168.56.0/24; allow outgoing traffic. Return traffic for connections the server makes itself is allowed automatically (the firewalls are *stateful*).

**ufw on Ubuntu.** "Uncomplicated Firewall" stores rules in `/etc/ufw/` and is inactive on a fresh Ubuntu Server.

| Task | Command (Ubuntu 24.04) |
|---|---|
| Default policies | `sudo ufw default deny incoming` · `sudo ufw default allow outgoing` |
| Allow a port from one network only | `sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment 'SSH from host-only'` |
| See rules before enabling | `sudo ufw show added` |
| Enable (persists across reboots) | `sudo ufw enable` (it warns that existing SSH connections may be disrupted) |
| See the active rules | `sudo ufw status verbose` · `sudo ufw status numbered` |
| Delete a rule | `sudo ufw delete 3` (number from `status numbered`) |
| Deny explicitly | `sudo ufw deny 3306/tcp` (useful as documentation; default deny already blocks it) |
| Logging | `sudo ufw logging low` (blocked packets appear in the kernel log as `[UFW BLOCK]`) |

Order matters for ufw: rules are checked top to bottom and the first match wins, which is why `status numbered` and `insert` exist. The **safe sequence** is: add the allow rule for your SSH source **before** `ufw enable`, keep a second session open, enable, then test a new connection.

**firewalld on Rocky.** Running by default on Rocky 9. It organises rules into **zones**: each zone is a trust level with its own list of allowed services and ports, and every packet is handled by exactly one zone, chosen by its **source address** (if a zone lists that source) or else by the **interface** it arrived on. A fresh install puts every interface in `public`, which allows `ssh`, `cockpit` and `dhcpv6-client` from anywhere and rejects the rest.

| Task | Command (Rocky Linux 9) |
|---|---|
| What is active | `sudo firewall-cmd --get-active-zones` · `sudo firewall-cmd --list-all --zone=public` |
| Send the host-only network to a zone | `sudo firewall-cmd --permanent --zone=internal --add-source=192.168.56.0/24` |
| Allow a service or port in a zone | `--add-service=ssh` · `--add-port=3000/tcp` |
| Remove one | `--remove-service=cockpit` |
| Apply permanent changes | `sudo firewall-cmd --reload` |
| Fine-grained rule | `--add-rich-rule='rule family="ipv4" source address="192.168.56.0/24" port port="3000" protocol="tcp" accept'` |

**Runtime vs permanent.** Without `--permanent`, a change applies immediately but disappears at the next reload or reboot. With `--permanent`, it is saved but not active until `--reload`. The common pattern: make permanent changes, then reload once. (`--runtime-to-permanent` saves what you tested at runtime.)

The lab's design for rocky1: the `internal` zone gets the host-only network as its **source**, with only `ssh` and `3000/tcp` allowed; `ssh` and `cockpit` are removed from `public`, so the NAT side admits nothing new. Because source-based zones win over interface zones, traffic from 192.168.56.0/24 is judged by `internal` and everything else by `public`.

**Warning for VirtualBox NAT port forwarding:** if you reach a VM through a NAT forwarding rule (host `127.0.0.1:2222` → guest 22), the VM sees the connection coming from the NAT gateway (`10.0.2.2`), not from the host-only network, and these rules will block it. Use the host-only address, keep the console available, and add the allow rule before enabling.

### 4.5 SSH and brute-force protection

C02-L19 set SSH to keys only, no root login, and `AllowGroups ops`. The baseline keeps those and adds two things:

- **Verify the effective values** with `sudo sshd -T` rather than trusting a file: a drop-in that sorts later loses to an earlier one (C02-L20 section 4.4). The lab writes `10-baseline.conf`, which sorts before installer-created files such as `50-cloud-init.conf` (Ubuntu) and `50-redhat.conf` (Rocky).
- **fail2ban** reads authentication failures from the journal or log files and, when one address fails too often (`maxretry` failures within `findtime`), adds a temporary firewall rule banning it for `bantime`. On a key-only server, guessing cannot succeed anyway, so fail2ban's main value is reducing noise in logs and load from scanners, and protecting any service that does take passwords. A minimal jail in `/etc/fail2ban/jail.d/50-baseline-sshd.local`:

```ini
[sshd]
enabled  = true
backend  = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
ignoreip = 127.0.0.1/8 ::1
```

`backend = systemd` makes fail2ban read the journal directly, which works on both distributions whatever the log files are called. Put your own management network in `ignoreip` on real servers so a typo-prone colleague does not ban the whole office. Install it from the Ubuntu archive (`fail2ban`, plus `python3-systemd` for the journal backend) or from EPEL on Rocky (the `fail2ban` package there pulls in firewalld integration). On Ubuntu 24.04, make sure the system is updated: the release's first fail2ban build failed to start under Python 3.12, and the fix came as an update (1.0.2-3ubuntu0.1).

`sudo fail2ban-client status sshd` shows the jail, current failures and banned addresses; `sudo fail2ban-client set sshd unbanip ADDR` lifts a ban.

### 4.6 Mandatory access control stays enforcing

Ordinary permissions (C02-L07) are *discretionary*: the owner of a file decides. **Mandatory access control (MAC)** adds rules the owner cannot override, written per program: AppArmor on Ubuntu, SELinux on Rocky (C02-L08 taught both). Their value in hardening is containment: if an attacker takes over a confined service, the policy still stops that process from reading `/etc/shadow` or writing to other services' files.

| | Ubuntu (AppArmor) | Rocky (SELinux) |
|---|---|---|
| Is it on? | `sudo aa-status` (or `aa-enabled`) | `getenforce`, `sestatus` |
| Desired state | Module loaded, profiles in **enforce** mode | `Enforcing`, and `SELINUX=enforcing` in `/etc/selinux/config` |
| Denials | `sudo journalctl -k \| grep apparmor="DENIED"` | `sudo ausearch -m avc -ts recent` |

The baseline rule is short: **never disable MAC to make something work**. Fix the label, the boolean or the profile (C02-L08). A server where someone ran `setenforce 0` "for testing" months ago is one of the most common audit findings.

### 4.7 Auditing: who logged in, who used sudo, what is listening

Auditing answers "what happened?" after the fact, and "is anything wrong now?" during a review.

| Question | Command | Notes |
|---|---|---|
| Who logged in, from where, when? | `last -n 20` · `last -i` (addresses) | Reads the login record file (`/var/log/wtmp`); includes reboots (`last reboot`) |
| Who failed to log in? | `sudo lastb -n 20` | Reads `/var/log/btmp`; root only. On a key-only server, mostly scanners or typos |
| Who used sudo, and for what? | `sudo journalctl _COMM=sudo --since today` | Every sudo command with user, working directory and command line |
| Same, from log files | Ubuntu `/var/log/auth.log` · Rocky `/var/log/secure` | Also SSH logins and PAM messages |
| Dedicated sudo log | `Defaults logfile="/var/log/sudo.log"` in a sudoers drop-in | One line per command, easy to grep and to ship to central logging (C25) |
| What is listening? | `sudo ss -tulpn` | Compare with the documented list (section 4.3) |

How to read findings: an unknown address in `last` → find out who it was before anything else; many `lastb` entries from one address → expected background noise if fail2ban is banning them, a problem if they come from inside your network; a sudo command nobody can explain → treat as an incident; a listener that is not in the documentation → identify its unit and decide (section 4.3). Record what you found and what you decided; a baseline review is only as good as its notes.

### 4.8 Password policy in outline

Key-only SSH removes passwords from remote logins, but passwords still guard the console and `sudo`. **`pam_pwquality`** checks new passwords when users change them: minimum length, character classes, dictionary words. Rocky enables it by default; on Ubuntu install `libpam-pwquality`, which adds it to `/etc/pam.d/common-password`. Settings live in `/etc/security/pwquality.conf` or a drop-in under `/etc/security/pwquality.conf.d/`, for example `minlen = 12` and `minclass = 3`. Ageing rules per account use `chage` (C02-L06; C02-L24 sets them in a script). Long, unique passwords stored in a password manager matter more than complex rotation rules; current guidance from security agencies has moved away from forced periodic changes, which is one reason this course treats password policy only in outline.

### 4.9 Benchmarks, CIS and Lynis: where a baseline stops

A **baseline** like this lesson's is a short, explained list for one kind of server. A **benchmark** is a long, consensus-maintained catalogue of settings for a specific OS version, with rationale, audit and remediation steps for each, used by auditors and compliance programmes. The best known are the **CIS Benchmarks** (free PDFs after registration; separate documents for Ubuntu 24.04 and for RHEL-family 9). Applying them to many servers, choosing levels, documenting exceptions and enforcing them with configuration management is **fleet hardening**, taught in C24 (and automated in C14).

**Lynis** is a free, open-source audit tool you can run on one server to see how far it is from common hardening practice. It runs hundreds of read-only tests and prints warnings, suggestions (each with a test ID you can look up) and a **hardening index** from 0 to 100. Use it as a self-check, not as a score to chase: some suggestions do not apply to a lab VM, and a high index does not prove the server is secure. The lab runs it before and after the baseline and asks you to explain the changes that mattered most.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Hardening | Reducing attack surface and the impact of a compromise with layered, justified settings | Installing a security product |
| Threat model | Who might attack, through what, to gain what | A list of tools |
| Attack surface | Everything an attacker can reach: ports, accounts, vulnerable software | Only open ports |
| Defence in depth | Several independent layers, so one failure is not fatal | Many tools doing the same job |
| Stateful firewall | Allows replies to connections the server started, without explicit rules | Allowing all outgoing and incoming traffic |
| Zone (firewalld) | A named set of allowed services and ports, applied by source or interface | A DNS zone |
| Runtime vs permanent | Active now vs saved for after reload/reboot (firewalld) | ufw's enable/disable |
| fail2ban jail | A log filter plus a ban action for one service | A chroot "jail" |
| MAC | Mandatory policy per program (AppArmor, SELinux) that owners cannot override | File permissions |
| Baseline / benchmark | A short explained checklist / a long consensus catalogue (CIS) | Compliance itself |
| Hardening index | Lynis's 0-100 summary of its test results | A security guarantee |

## 5. Architecture and working principles

### 5.1 The layers

```mermaid
%% C02-D15 Layers of a hardened Linux server
flowchart LR
    NET(["Network<br/>host-only 192.168.56.0/24<br/>and everything else"]) --> L1
    subgraph SERVER["ubu1 / rocky1"]
        direction LR
        L1["1 Host firewall<br/>ufw / firewalld<br/>default deny; allow 22 and 3000<br/>from the host-only network only"] --> L2
        L2["2 Minimal surface<br/>only sshd and brewbase-orders listen<br/>unused services removed (ss -tulpn)"] --> L3
        L3["3 Strong access<br/>SSH keys only, no root login<br/>fail2ban bans repeated failures"] --> L4
        L4["4 Least privilege<br/>named accounts, ops group<br/>limited sudo, password policy"] --> L5
        L5["5 Confinement<br/>AppArmor / SELinux enforcing<br/>service runs as brewbase"] --> DATA[("Brewbase data<br/>and configuration")]
    end
    P["Patching<br/>unattended-upgrades / dnf-automatic<br/>needrestart / needs-restarting"] -. "removes known weaknesses<br/>in every layer" .-> SERVER
    A["Auditing<br/>last, lastb, journalctl _COMM=sudo<br/>auth.log / secure, Lynis"] -. "records and checks<br/>every layer" .-> SERVER
```

*Figure C02-D15: the layers a request from the network crosses before it reaches Brewbase data, with patching and auditing applying to all of them.*

1. Traffic from the network first meets the **host firewall**, which admits only SSH and port 3000, and only from the host-only network.
2. Admitted traffic can reach only what **listens**; a minimal service list means there is little to reach.
3. To act on the server, a person must pass **SSH authentication** (keys only, no root), while fail2ban bans addresses that keep failing.
4. Once logged in, a person has only the **privileges** their group and sudo rules give; passwords that do exist must meet the quality policy.
5. Each service runs as its own account and is **confined by MAC**, so even a compromised service cannot reach everything.
6. **Patching** removes known holes in all layers, and **auditing** records logins, sudo use and listeners so you notice when a layer fails.

*Alt text: A request from the network has to pass five nested layers to reach Brewbase data: the host firewall, the minimal set of listening services, SSH authentication with brute-force protection, least-privilege accounts and sudo, and mandatory access control around each service. Patching and auditing sit alongside all layers, reducing weaknesses and recording what happened.*

### 5.2 The 15-item baseline and the threat each item reduces

| # | Item | Layer | Threat reduced |
|---|---|---|---|
| 1 | System fully patched now | Patching | Unpatched software |
| 2 | Automatic security updates (unattended-upgrades / dnf-automatic, security only) | Patching | Unpatched software, between maintenance windows |
| 3 | Restart checker installed (needrestart / `dnf needs-restarting`) | Patching | Patched files on disk but vulnerable code still running |
| 4 | Unused services removed (the lab's `lab21-legacy-ftp`) | Minimal surface | Exposed services |
| 5 | Firewall default deny incoming (public zone admits nothing extra on Rocky) | Firewall | Exposed services |
| 6 | SSH allowed only from the host-only network | Firewall | Weak credentials (fewer sources can even try) |
| 7 | Port 3000 allowed only from the host-only network | Firewall | Exposed services |
| 8 | Firewall active and persistent | Firewall | All of the above, after a reboot |
| 9 | SSH: no root login, no password or keyboard-interactive methods | Access | Weak credentials, privilege misuse |
| 10 | fail2ban active with an sshd jail | Access | Brute force, log noise |
| 11 | AppArmor / SELinux enforcing (and at boot) | Confinement | Impact of any compromise |
| 12 | sudo use logged to `/var/log/sudo.log` | Auditing | Privilege misuse going unnoticed |
| 13 | `pam_pwquality` with minimum length 12 | Least privilege | Weak credentials at the console and for sudo |
| 14 | Listeners reviewed: only SSH and 3000 outside loopback | Minimal surface | Exposed services |
| 15 | Lynis run before and after; three main changes explained | Auditing | Gaps you did not think of |

### 5.3 Working principles

- **Every item has a reason.** If you cannot say which threat an item reduces, you cannot judge an exception later.
- **Least privilege at every layer:** the fewest ports, the fewest sources, the fewest accounts, the smallest sudo rule, the narrowest MAC policy that still lets the job work.
- **Change safely:** second session open, allow rules before deny defaults, validate (`sshd -t`, `visudo -c`) before applying, test a new connection afterwards.
- **Verify from outside and from inside:** a firewall rule is proven by a connection test from ubu1 or the host, not by reading the rule.
- **Write the baseline down and re-check it.** A script that verifies the baseline (the lab's `check.sh`) turns hardening from a one-off into something you can re-run after every change.

## 6. Real-world engineering examples

**The test database that stayed open.** A developer starts a database container on a cloud VM to reproduce a bug, binding it to all addresses with the default password. The cloud network rules happen to allow the port from anywhere. Two days later the database contains a ransom note instead of test data. The post-incident baseline for the team's VMs: host firewall default deny, `ss -tulpn` reviewed in the weekly checklist, and a rule that anything listening outside loopback must be in the server's documentation.

**The patch that was installed but not running.** An operations team applies a critical OpenSSL update across its servers within a day and closes the ticket. A scan a week later still flags several servers as vulnerable: long-running services were still using the old library loaded in memory. `needrestart` (Ubuntu) and `dnf needs-restarting -s` (RHEL family) would have listed exactly those services. The team adds "check for services needing restart" to the patch procedure.

**The sudo rule nobody remembered.** During an audit, a reviewer runs `journalctl _COMM=sudo` on a payments server and finds a support account running `sudo less /var/log/...` and, once, `sudo -i`. The sudoers drop-in, written years earlier, granted the support group `ALL`. Nobody misbehaved, but nothing stopped them either. The fix replaced it with a rule allowing only the specific log-reading commands, and sudo logging went to central collection.

## 7. Technical demonstration

The demonstration shows each tool once on ubu1 and rocky1, in a safe order. The lab applies all 15 items. Keep a **second SSH session** open to each VM while you change the firewall or SSH.

> **About the outputs:** formats follow ufw 0.36.2, firewalld on Rocky 9, fail2ban 1.0.2 and Lynis 3.x, but the commands have not yet been run on the course VMs by the authors. Counts, scores, PIDs and addresses will differ.

### 7.1 Inventory the attack surface first

```bash
# ubu1 (Ubuntu 24.04)
sudo ss -tulpn
```

```text
Netid State  Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
udp   UNCONN 0      0         127.0.0.54:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=16))
udp   UNCONN 0      0      127.0.0.53%lo:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=14))
tcp   LISTEN 0      4096   127.0.0.53%lo:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=15))
tcp   LISTEN 0      4096      127.0.0.54:53         0.0.0.0:*     users:(("systemd-resolve",pid=612,fd=17))
tcp   LISTEN 0      4096         0.0.0.0:22         0.0.0.0:*     users:(("sshd",pid=901,fd=3),("systemd",pid=1,fd=104))
tcp   LISTEN 0      5            0.0.0.0:3000       0.0.0.0:*     users:(("python3",pid=1022,fd=3))
tcp   LISTEN 0      5            0.0.0.0:2121       0.0.0.0:*     users:(("python3",pid=1388,fd=3))
tcp   LISTEN 0      4096            [::]:22            [::]:*     users:(("sshd",pid=901,fd=4),("systemd",pid=1,fd=105))
```

Read it as section 4.3: DNS stub on loopback (fine), SSH (needed; note that on Ubuntu 24.04 `systemd` holds the socket for `ssh.socket`), brewbase-orders on 3000 (needed), and something on **2121**. Find out what it is before deciding:

```bash
# ubu1
systemctl status 1388 --no-pager | head -n 3
```

```text
● lab21-legacy-ftp.service - Legacy file share (C02-LAB21 stand-in for an unused service)
     Loaded: loaded (/etc/systemd/system/lab21-legacy-ftp.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 10:02:41 UTC; 6min ago
```

`systemctl status PID` maps a process to its unit. This is the stand-in that the lab's `setup.sh` installs; on a real server you would check with the owner, then `sudo systemctl disable --now lab21-legacy-ftp` and remove its files.

### 7.2 ufw on ubu1, in the safe order

```bash
# ubu1 (Ubuntu 24.04): rules first, then defaults, then enable
sudo ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment 'SSH from host-only network'
sudo ufw allow from 192.168.56.0/24 to any port 3000 proto tcp comment 'brewbase-orders'
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw show added
```

```text
Rules updated
Rules updated
Default incoming policy changed to 'deny'
(be sure to update your rules accordingly)
Default outgoing policy changed to 'allow'
(be sure to update your rules accordingly)
Added user rules (see 'ufw status' for running firewall):
ufw allow from 192.168.56.0/24 to any port 22 proto tcp comment 'SSH from host-only network'
ufw allow from 192.168.56.0/24 to any port 3000 proto tcp comment 'brewbase-orders'
```

Because ufw is still inactive, nothing has changed on the wire yet; `show added` lets you review. Rules with a source address in an IPv4 network apply to IPv4 only, which is what we want here. Now enable it, with your second session open:

```bash
# ubu1
sudo ufw enable
sudo ufw status verbose
```

```text
Command may disrupt existing ssh connections. Proceed with operation (y|n)? y
Firewall is active and enabled on system startup
Status: active
Logging: on (low)
Default: deny (incoming), allow (outgoing), disabled (routed)
New profiles: skip

To                         Action      From
--                         ------      ----
22/tcp                     ALLOW IN    192.168.56.0/24            # SSH from host-only network
3000/tcp                   ALLOW IN    192.168.56.0/24            # brewbase-orders
```

Test from the **outside** before closing anything: from rocky1, `ssh ubu1 true` and `curl -s http://ubu1:3000/healthz` must still work, while port 2121 (before you remove the legacy service) now times out, because ufw drops what it does not allow:

```bash
# rocky1
timeout 3 bash -c '</dev/tcp/ubu1/2121' && echo open || echo "blocked or closed"
```

```text
blocked or closed
```

### 7.3 firewalld on rocky1: a zone for the host-only network

```bash
# rocky1 (Rocky Linux 9)
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --list-all --zone=public
```

```text
public
  interfaces: enp0s3 enp0s8
public (active)
  target: default
  icmp-block-inversion: no
  interfaces: enp0s3 enp0s8
  sources:
  services: cockpit dhcpv6-client ssh
  ports:
  protocols:
  forward: yes
  masquerade: no
  forward-ports:
  source-ports:
  icmp-blocks:
  rich rules:
```

Both interfaces (NAT and host-only; names differ by hypervisor) are in `public`, which admits SSH and Cockpit from anywhere. Move the host-only network into `internal`, allow only what it needs there, and close `public`:

```bash
# rocky1: permanent changes, one reload at the end
sudo firewall-cmd --permanent --zone=internal --add-source=192.168.56.0/24
for s in cockpit dhcpv6-client mdns samba-client; do sudo firewall-cmd --permanent --zone=internal --remove-service=$s; done
sudo firewall-cmd --permanent --zone=internal --add-service=ssh
sudo firewall-cmd --permanent --zone=internal --add-port=3000/tcp
sudo firewall-cmd --permanent --zone=public --remove-service=ssh
sudo firewall-cmd --permanent --zone=public --remove-service=cockpit
sudo firewall-cmd --reload
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --list-all --zone=internal | grep -E 'sources|services|ports:'
```

```text
success
...
success
internal
  sources: 192.168.56.0/24
public
  interfaces: enp0s3 enp0s8
  sources: 192.168.56.0/24
  services: ssh
  ports: 3000/tcp
```

Each command prints `success`. The `internal` zone is now chosen for any packet *from* 192.168.56.0/24, whatever interface it uses. Your existing SSH session from ubu1 survives the reload (firewalld keeps established connections); test a **new** one from ubu1, and `curl http://rocky1:3000/healthz` if brewbase-orders runs there.

If you lock yourself out, the console fixes it in one line: `sudo firewall-cmd --zone=public --add-service=ssh` (runtime only, gone at the next reload), then correct the permanent rules calmly.

### 7.4 fail2ban

```bash
# ubu1 (Ubuntu 24.04)
sudo apt install -y fail2ban python3-systemd
sudo tee /etc/fail2ban/jail.d/50-baseline-sshd.local >/dev/null <<'EOF'
[sshd]
enabled  = true
backend  = systemd
maxretry = 5
findtime = 10m
bantime  = 1h
ignoreip = 127.0.0.1/8 ::1
EOF
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
```

```text
Status for the jail: sshd
|- Filter
|  |- Currently failed: 0
|  |- Total failed:     0
|  `- Journal matches:  _SYSTEMD_UNIT=sshd.service + _COMM=sshd
`- Actions
   |- Currently banned: 0
   |- Total banned:     0
   `- Banned IP list:
```

The journal match includes `_COMM=sshd`, so it catches sshd's messages even though Ubuntu's unit is called `ssh.service`. On Rocky: `sudo dnf install -y epel-release && sudo dnf install -y fail2ban`, the same jail file, `sudo systemctl enable --now fail2ban`. To see a ban happen, try six wrong usernames from rocky1 (`ssh nobody@ubu1` repeatedly) and check the status again; then `sudo fail2ban-client set sshd unbanip 192.168.56.12`.

### 7.5 MAC, logins and sudo

```bash
# ubu1
sudo aa-status | head -n 3
# rocky1
getenforce; grep ^SELINUX= /etc/selinux/config
```

```text
apparmor module is loaded.
120 profiles are loaded.
50 profiles are in enforce mode.
Enforcing
SELINUX=enforcing
```

Profile counts vary with installed packages; what matters is that the module is loaded and profiles are enforcing (Ubuntu), and that SELinux is enforcing now *and* configured to be at boot (Rocky).

```bash
# ubu1: who logged in, who failed, who used sudo
last -n 5 -i
sudo lastb -n 5 -i
sudo journalctl _COMM=sudo --since today --no-pager | tail -n 3
```

```text
asha     pts/1        192.168.56.12    Thu Nov 12 10:12   still logged in
asha     pts/0        192.168.56.1     Thu Nov 12 09:58   still logged in
reboot   system boot  0.0.0.0          Thu Nov 12 09:55   still running

btmp begins Thu Nov 12 09:55:02 2026
Nov 12 10:14:03 ubu1 sudo[2210]:     asha : TTY=pts/0 ; PWD=/home/asha ; USER=root ; COMMAND=/usr/sbin/ufw status verbose
Nov 12 10:14:03 ubu1 sudo[2210]: pam_unix(sudo:session): session opened for user root(uid=0) by asha(uid=1000)
Nov 12 10:14:03 ubu1 sudo[2210]: pam_unix(sudo:session): session closed for user root
```

An empty `lastb` on a host-only lab VM is normal; key-based failures are not recorded there, only failures that reach a password prompt. Add a dedicated sudo log, validating before it takes effect:

```bash
# ubu1 and rocky1
echo 'Defaults logfile="/var/log/sudo.log"' | sudo tee /etc/sudoers.d/50-baseline-logging
sudo chmod 440 /etc/sudoers.d/50-baseline-logging
sudo visudo -c
```

```text
Defaults logfile="/var/log/sudo.log"
/etc/sudoers: parsed OK
/etc/sudoers.d/50-baseline-logging: parsed OK
```

### 7.6 Updates and restarts

```bash
# ubu1
apt-config shell v APT::Periodic::Unattended-Upgrade
sudo needrestart -r l
# rocky1
sudo dnf install -y dnf-automatic
sudo sed -i 's/^upgrade_type = .*/upgrade_type = security/; s/^apply_updates = .*/apply_updates = yes/' /etc/dnf/automatic.conf
sudo systemctl enable --now dnf-automatic.timer
sudo dnf needs-restarting -r; echo "exit $?"
```

```text
v='1'
Scanning processes...
Scanning linux images...

Running kernel seems to be up-to-date.

No services need to be restarted.
...
No core libraries or services have been updated since boot-up.
Reboot should not be necessary.
exit 0
```

`v='1'` confirms unattended upgrades are on. `needrestart -r l` only *lists* (it does not restart). The Rocky timer runs daily; `systemctl list-timers dnf-automatic.timer` shows the next run.

### 7.7 Lynis before and after

```bash
# ubu1 (Rocky: install lynis from EPEL)
sudo apt install -y lynis
sudo lynis audit system --quick --no-colors | tail -n 25
grep '^hardening_index=' /var/log/lynis-report.dat
```

```text
  Lynis security scan details:

  Hardening index : 61 [############        ]
  Tests performed : 262
  Plugins enabled : 0
...
hardening_index=61
```

Read the **Warnings** and **Suggestions** sections above the summary: each line names a test ID and a short description, and `sudo lynis show details TEST-ID` explains it. After the baseline, run it again and compare. Expect the index to rise by some points, not to reach 100; your notes should say which changes caused the biggest differences and which remaining suggestions you deliberately ignore for a lab VM (and why).

## 8. Hands-on lab

The full lab is in [`../labs/LAB21_Harden_Ubu1_And_Rocky1_To_A_Baseline/README.md`](../labs/LAB21_Harden_Ubu1_And_Rocky1_To_A_Baseline/README.md). Summary:

- **Objective:** apply the 15-item baseline (section 5.2) to ubu1 and to rocky1, verify every item with the check script, and explain the three highest-impact changes in the Lynis results.
- **Environment and cost:** ubu1 and rocky1 (tier `local-vm`), consoles available; free; about 90 minutes.
- **You will:** run `setup.sh` on each VM (installs Lynis, records a "before" audit and installs a stand-in "legacy" service listening on port 2121), apply the baseline yourself using the lesson, record an "after" audit, and run `check.sh`. Scripts detect Ubuntu or Rocky and check the right tools for each.
- **Validation:** `bash check.sh` prints one PASS line per baseline item; your `~/lab21/notes.md` explains the three Lynis changes that mattered most.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Locked out right after `ufw enable` | No allow rule for your SSH source, or you connect through NAT port forwarding (source `10.0.2.2`) | Console: `sudo ufw disable` (or `sudo ufw allow from <your source> to any port 22 proto tcp`), then redo in the safe order |
| rocky1: SSH from ubu1 works, from the host does not | The host's host-only address is in 192.168.56.0/24, but you used the NAT forward | Connect to the host-only address; or add a narrow rule for the forward |
| firewalld change "did nothing" | Made with `--permanent` but not reloaded, or made at runtime and lost at reload | `--reload` after permanent changes; compare `--list-all` with `--list-all --permanent` |
| firewalld change "vanished after reboot" | Made without `--permanent` | Repeat with `--permanent`, or `--runtime-to-permanent` |
| fail2ban fails to start on Ubuntu 24.04 | Old package build without the Python 3.12 fix; or a syntax error in the jail | `sudo apt update && sudo apt install --only-upgrade fail2ban`; `sudo fail2ban-client -t` tests the configuration |
| fail2ban jail exists but never bans | Wrong backend or log path; `ignoreip` covers the tester | `fail2ban-client status sshd` shows "Total failed"; use `backend = systemd`; test from an address not in `ignoreip` |
| `sudo` broken after editing sudoers | Edited without `visudo` | Console: `pkexec visudo` may help on Ubuntu; otherwise boot recovery (C02-L23). Prevent: always `visudo -cf FILE` |
| sshd setting ignored | An earlier drop-in sets the same keyword | `sudo sshd -T \| grep KEYWORD`; give your file a lower number |
| Lynis index went down | Usually a newly installed package or service it now evaluates | Read the new warnings; the index is a hint, not the goal |

**Security mistakes to avoid:** "temporarily" disabling the firewall or MAC; allowing a port "from anywhere" because the source network is inconvenient; adding a broad `ALL=(ALL) NOPASSWD: ALL` sudo rule for automation; putting your own address range in `ignoreip` on an internet-facing server without thinking about who else shares it; treating a Lynis score as proof of security.

**Debugging a blocked connection:** reproduce from the client (`timeout 3 bash -c '</dev/tcp/HOST/PORT'`), then on the server: is it listening (`ss -tlnp`)? Which zone or rule applies (`firewall-cmd --get-active-zones`, `ufw status numbered`)? Does the kernel log show `[UFW BLOCK]` lines (`sudo journalctl -k | grep UFW`) or firewalld rejections (`sudo firewall-cmd --set-log-denied=all`, then `journalctl -k`)? Change one rule, test again.

## 10. Best practices

- **Baseline as code.** Keep the baseline in a script or, from C14, in Ansible; run the checker after every change and on a schedule. A baseline applied once by hand decays.
- **Allow by source, not just by port.** Management ports (SSH, admin interfaces) should be reachable only from management networks or a bastion; application ports from where clients really are.
- **Patch automatically, reboot deliberately.** Automatic security updates daily; planned windows for the rest; reboots scheduled and verified (C02-L25).
- **Prefer removing to disabling** for software the server will never need; fewer packages, fewer updates, fewer vulnerabilities.
- **Keep MAC enforcing and learn its fixes;** treat `setenforce 0` or `aa-disable` on a production server as an incident.
- **Log centrally and look at the logs.** Local auth and sudo logs are lost if the server is compromised or deleted; central logging is C25. A weekly glance at `last`, `lastb` and the sudo log is the minimum.
- **Document exceptions.** Every deviation from the baseline has an owner, a reason and a review date; that is exactly how CIS-based programmes (C24) work at scale.

## 11. Knowledge check

1. **(Multiple choice)** Which baseline item mainly reduces the threat "unpatched software"?
   a) fail2ban b) `dnf-automatic` with `upgrade_type = security` c) `AllowGroups ops` d) `ufw default deny incoming`
2. **(Multiple choice)** On rocky1 you ran `sudo firewall-cmd --permanent --zone=internal --add-port=3000/tcp`, but ubu1 still cannot reach port 3000. What is the most likely reason?
   a) firewalld needs a reboot b) The change is saved but not active until `firewall-cmd --reload` c) Port 3000 needs a rich rule d) SELinux blocks all ports above 1024
3. **(Conceptual)** Explain defence in depth using two layers from diagram C02-D15: what does the second layer still protect if the first one fails?
4. **(Practical)** Write the ufw commands, in a safe order, that allow SSH only from 192.168.56.0/24, deny other incoming traffic and turn the firewall on. What must you have open while you run the last one?
5. **(Scenario)** `sudo ss -tulpn` on ubu1 shows `0.0.0.0:6379` owned by `redis-server`. The documentation for ubu1 lists only SSH and brewbase-orders. What do you do, step by step, and why not just block the port in the firewall?
6. **(Scenario)** A colleague says fail2ban is pointless on a server that accepts only SSH keys. Give one argument for and one against keeping it.
7. **(Practical)** Which two commands show, on Ubuntu and on Rocky respectively, every command run with sudo today? Where else might the same information be written?
8. **(Conceptual)** What is the difference between this lesson's baseline and a CIS Benchmark, and when would a team move from one to the other?

Answers with explanations: [`../exercises/L21_answers.md`](../exercises/L21_answers.md)

## 12. Practical assignment

**Write and test a baseline verification report for both servers.**

**Context.** Your team lead asks for a one-page "security baseline report" for ubu1 and rocky1 that a reviewer can read without logging in: what the baseline is, the evidence that each item is met, what Lynis found, and which findings you accept as exceptions.

**Requirements.**

1. A table with all 15 baseline items, one row each, with columns *Item · Threat reduced · ubu1 evidence · rocky1 evidence*. Evidence is a command and the key line of its output (for example `sudo sshd -T | grep passwordauth` → `passwordauthentication no`).
2. The firewall rules of both servers as listed by `ufw status verbose` and `firewall-cmd --list-all --zone=internal` / `--zone=public`.
3. A connection test from **outside** each server proving: SSH and port 3000 reachable from the host-only network, port 2121 not reachable.
4. The Lynis hardening index before and after for each server, and the three highest-impact changes explained (what Lynis tested, what you changed, which threat it reduces).
5. At least two Lynis suggestions you deliberately do **not** apply to these lab VMs, each with a one-sentence justification and a review date.
6. One paragraph: which parts of this baseline would be handled by a CIS Benchmark and configuration management at fleet scale (C24, C14).

**Acceptance criteria.**

- `bash check.sh` passes on both VMs (no FAIL lines).
- Every evidence cell contains a real command and output, not a statement.
- The outside-in tests are run from the other VM or the host, not on the server itself.
- Exceptions name a threat and a reason; "not needed" alone does not pass.

Hints (open only after a real attempt): [`../exercises/L21_hints.md`](../exercises/L21_hints.md) · Reference solution (open last): [`../exercises/L21_solution.md`](../exercises/L21_solution.md)

## 13. Lesson summary

- Hardening reduces **attack surface** and limits damage, layer by layer; every measure should answer a threat: exposed services, weak credentials, unpatched software or privilege misuse.
- **Patch** automatically for security (unattended-upgrades, dnf-automatic) and check what still runs old code (needrestart, `dnf needs-restarting`).
- **Remove** what you do not need; review `ss -tulpn` and map each listener to its unit.
- **Firewall:** default deny, allow by port *and source*; ufw (`allow from ... to any port ...`, `status numbered`) on Ubuntu, firewalld zones with `--permanent` and `--reload` on Rocky. Add allow rules before enabling, with a second session open.
- **SSH** keys only, no root, verified with `sshd -T`; **fail2ban** bans repeated failures; **AppArmor/SELinux** stay enforcing.
- **Audit** with `last`, `lastb`, `journalctl _COMM=sudo`, `/var/log/auth.log` or `/var/log/secure`, and a dedicated sudo log; `pam_pwquality` guards the passwords that remain.
- **Lynis** is a free self-check; **CIS Benchmarks** and fleet hardening belong to C24.

## 14. Further learning

Optional. Our lesson is complete without these.

- [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) (Center for Internet Security): the free benchmark PDFs for Ubuntu 24.04 and RHEL-family 9 show what a full, consensus hardening catalogue looks like; C24 applies them at scale.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the security section covers ufw, AppArmor, automatic updates and user management for the release you run.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the RHEL 9 "Securing networks", firewalld and SELinux guides apply directly to Rocky Linux 9.
- [Linux Upskill Challenge](https://linuxupskillchallenge.org/) (community): its security days walk through the same ideas on an internet-facing server, where you will see real scanning traffic in the logs.
