---
id: C02-L20
course: C02
module: C02-M6
title: Troubleshooting remote access and connectivity
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L19]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "OpenSSH 9.6p1 on Ubuntu 24.04, 8.7p1 on Rocky 9", "systemd 255 on Ubuntu 24.04, 252 on Rocky 9 (journalctl, systemctl)", "iproute2 (ip, ss)", "getent, ping", "ufw on Ubuntu, firewalld on Rocky", "nftables (nft) for the Part A rehearsal", "Your hypervisor's console window (VirtualBox, Hyper-V, UTM)"]
diagrams: [C02-D14]
labs: [C02-LAB20]
browser: {runtime: linux-net, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Troubleshooting remote access and connectivity

## 1. Lesson introduction

On Monday morning you type `ssh rocky1` on ubu1, as you have done a hundred times, and nothing happens. Thirty seconds later: `Connection timed out`. A colleague says "the firewall, probably", another says "sshd crashed", a third suggests rebooting the server. Each of them may be right. Each guess, acted on blindly, can also make things worse: a reboot destroys the evidence, disabling the firewall "to test" leaves the server exposed, and editing the SSH configuration without a second session open is how people lock themselves out completely.

Remote access fails for a small number of reasons, and the SSH client is unusually honest about which one it is. "Could not resolve hostname", "No route to host", "Connection timed out", "Connection refused" and "Permission denied (publickey)" each point at a different layer: the name, the address and route, a firewall, the listening service, or authentication. Add `-v` and the client tells you exactly how far the conversation got. Look at the server's journal and sshd tells you, in plain words, why it refused a key.

**The problem this lesson solves:** you will learn to read those messages as evidence, walk the layers of an SSH connection in order, confirm each suspicion with one command, fix one thing at a time, and get back in through the hypervisor console when the network path is gone. In the lab, rocky1 is broken in four places at once; you will peel the faults off one by one, the way real outages unfold. Employers test exactly this in troubleshooting interviews, because every engineer who runs servers eventually locks themselves out of one.

## 2. Prerequisites

- You can log in from ubu1 to rocky1 with an Ed25519 key, use `~/.ssh/config` aliases, and you hardened both sshd configurations with drop-ins in `/etc/ssh/sshd_config.d/` (C02-L19, C02-LAB19).
- You gave ubu1 and rocky1 static host-only addresses and added both names to `/etc/hosts` on each VM (C02-L18). This lesson's examples use **192.168.56.11 for ubu1 and 192.168.56.12 for rocky1**; use the addresses in your lab inventory.
- You can read a unit's status and its journal with `systemctl status` and `journalctl -u` (C02-L11, C02-L12).
- You can read `ls -l` and `stat` permissions and fix them with `chmod` and `chown` (C02-L07).
- You know how to open the console window of each VM in your hypervisor and log in there (C02-L02).
- Your ops account (shown as `asha` in the examples) is in the `ops` group on both VMs, can use sudo, and **has a password that works at the console**. Key-only SSH does not disable local password logins; that is what makes console recovery possible.

**Self-check:**
1. Which file on rocky1 holds the public keys that may log in as `asha`, and which permissions must it have?
2. What does `sudo sshd -t` do, and why do you run it before reloading sshd?
3. On ubu1, which file maps the name `rocky1` to an address, and which command shows the address the system will really use?

## 3. Learning objectives

After this lesson you will be able to:

1. **Diagnose** SSH failures using `ssh -v`/`-vvv` on the client and the sshd journal on the server, naming the stage (connect, key exchange, host key, authentication) where the connection stopped.
2. **Isolate** a connectivity failure to the address, route, name resolution, firewall or listening service, confirming each with a specific command.
3. **Recover** access to a server through the hypervisor console when SSH is unavailable, without weakening its security settings.
4. **Record** findings in an incident note and **add** a prevention step to the lab runbook.

## 4. Conceptual explanation

### 4.1 What has to work for `ssh rocky1` to succeed

An SSH login is a chain of steps, and each step depends on the ones before it. When you type `ssh rocky1` on ubu1:

| # | Step | What happens | Where it can break |
|---|---|---|---|
| 1 | **Name** | The client turns `rocky1` into an address, using `~/.ssh/config` (`HostName`), then `/etc/hosts`, then DNS | Missing or wrong `/etc/hosts` line, wrong `HostName`, broken DNS |
| 2 | **Route** | The kernel picks an interface and next hop for that address | Address in a network the VM is not on, interface down, missing route |
| 3 | **Packets arrive** | TCP packets travel to rocky1 and rocky1's kernel receives them | VM powered off, wrong address, hypervisor network detached |
| 4 | **Firewall** | rocky1's host firewall (firewalld) decides whether to accept them | A rule that drops or rejects port 22 |
| 5 | **Listener** | A process (sshd) is listening on port 22 | sshd stopped, failed to start (bad config), listening on another port |
| 6 | **Protocol and key exchange** | Client and server exchange version strings and agree encryption keys | Incompatible algorithms (rare between current versions), server closing the connection early |
| 7 | **Host key** | The client checks the server's host key against `~/.ssh/known_hosts` | Server rebuilt, or you reached a different machine |
| 8 | **Authentication** | The server decides whether this user may log in with this key | Wrong user or key, `AllowGroups`, unsafe permissions on `~` or `~/.ssh`, wrong SELinux label |
| 9 | **Session** | A shell starts in the user's home directory | Missing home, invalid shell, full disk |

Steps 1 to 5 are networking and service health; they are the same for any network service (C02-L18, and C04 for the protocols). Steps 6 to 9 are specific to SSH. **The first failing step explains the failure.** That is why the order matters: a broken firewall (step 4) makes a perfect sshd configuration (step 5) invisible.

### 4.2 Read the client's message: it already names the layer

The last line the `ssh` client prints is the most valuable single piece of evidence. On ubu1 (OpenSSH 9.6) the messages look like this; the same wording appears on Rocky and macOS clients:

| Client message | What it proves | First suspects |
|---|---|---|
| `ssh: Could not resolve hostname rocky1: Name or service not known` | The name could not be turned into an address at all | Missing `/etc/hosts` entry or typo in the name; DNS (step 1) |
| `ssh: Could not resolve hostname rocky1: Temporary failure in name resolution` | The resolver could not reach a DNS server | DNS server or network down (step 1-2) |
| `ssh: connect to host rocky1 port 22: No route to host` | Something actively said "this destination cannot be reached" | Address not answering ARP on the local network (wrong or powered-off host), missing route, **or a firewall that rejects with an ICMP "host prohibited" message** (firewalld does this by default) |
| `ssh: connect to host rocky1 port 22: Connection timed out` | No answer came back at all | Packets dropped: a `drop`/`deny` firewall rule, a wrong address that routes into nothing, a powered-off host on a routed network (steps 3-4) |
| `ssh: connect to host rocky1 port 22: Connection refused` | The host is up and reachable and answered "nothing listens here" | sshd not running or listening elsewhere (step 5). A firewall `reject` with a TCP reset looks the same |
| `kex_exchange_identification: read: Connection reset by peer` or `... Connection closed by remote host` | TCP connected, then the server side closed before any SSH conversation | sshd failing behind socket activation, `MaxStartups` limiting, a ban tool or TCP filter (step 6) |
| `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` then `Host key verification failed.` | The server presented a different host key from the one recorded | Server reinstalled or keys regenerated, or a different machine now owns that address (step 7) |
| `asha@rocky1: Permission denied (publickey,gssapi-keyex,gssapi-with-mic).` | You reached sshd and the conversation worked; sshd refused every method you tried | Wrong user or key, key not in `authorized_keys`, `AllowGroups`, unsafe modes on `~`/`~/.ssh` (step 8). The list in brackets shows the methods the server offers |

Three distinctions are worth memorising:

- **Refused vs timed out.** *Refused* is good news in a way: your packets reached a running kernel that answered immediately. *Timed out* means silence, which is either a dead end (wrong address, host down) or a firewall that drops quietly. A refusal returns in milliseconds; a timeout takes as long as the client is willing to wait (`ConnectTimeout`, or about two minutes of TCP retries without it).
- **No route to host has two very different causes.** On the local host-only network it usually means no machine answered for that address (ARP failed), so the address is wrong or the VM is off. But firewalld's default for traffic a zone does not allow is to **reject it with an ICMP "host prohibited"** message, and Linux reports that to the client as "No route to host" too. On Rocky, "No route to host" for a port that should be open is a firewall clue, not a routing one. Ubuntu's ufw, by contrast, defaults to dropping, which gives timeouts.
- **Permission denied is not a network problem.** If you see it, the name, route, firewall, listener, key exchange and host key all worked. Stop looking at the network.

### 4.3 `ssh -v`: watch how far the conversation gets

`ssh -v` prints debug messages for each step; `-vv` and `-vvv` add more detail (mostly about algorithms and key handling). Start with `-v`; add more `v`s only when `-v` does not show the stopping point. Debug messages go to standard error, so to save them use `ssh -v rocky1 2> ssh-debug.txt`.

The lines that matter, grouped by stage:

| Stage | Key debug lines | Read it as |
|---|---|---|
| Configuration | `Reading configuration data /home/asha/.ssh/config` · `Applying options for rocky1` | Which config files and `Host` blocks were used, so you know which `HostName`, `User`, `Port` and `IdentityFile` apply |
| Connect | `Connecting to rocky1 [192.168.56.12] port 22.` · `Connection established.` | The address really used (after `/etc/hosts`/DNS), and whether TCP connected. If the output stops after `Connecting to`, the failure is at steps 2-5 |
| Protocol | `Local version string SSH-2.0-OpenSSH_9.6p1 ...` · `Remote protocol version 2.0, remote software version OpenSSH_8.7` | You are talking to an SSH server, and which version. A different version from what you expect means you reached a different machine |
| Key exchange | `SSH2_MSG_KEXINIT sent` · `kex: algorithm: ...` · `SSH2_MSG_NEWKEYS received` | Encryption agreed. Failures here are rare between current OpenSSH versions; they appear with very old servers or appliances |
| Host key | `Server host key: ssh-ed25519 SHA256:...` · `Host 'rocky1' is known and matches the ED25519 host key.` | The server is the one you recorded in `known_hosts` |
| Authentication | `Authentications that can continue: publickey,...` · `Offering public key: /home/asha/.ssh/id_ed25519 ...` · `Server accepts key` or another `Authentications that can continue` | Which keys the client tried, in which order, and whether the server accepted any of them |
| Success | `Authenticated to rocky1 ([192.168.56.12]:22) using "publickey".` | Login done; anything after this is about the session (shell, home directory) |

Two client-side settings change what you see. **`BatchMode=yes`** stops the client asking for passwords or passphrases, which makes test commands fail fast instead of hanging. **`-o PubkeyAuthentication=no`** makes the client skip keys, so the `Authentications that can continue` line shows exactly which methods the server still offers; that is how you prove from outside that password login is really off.

### 4.4 The server side: sshd's journal and its effective settings

The client sees only "denied". The server knows *why*, and writes it to the journal (and, through rsyslog, to a log file):

| | Ubuntu 24.04 (ubu1) | Rocky Linux 9 (rocky1) |
|---|---|---|
| Unit name | `ssh.service`, started by `ssh.socket` | `sshd.service` |
| Journal | `sudo journalctl -u ssh` | `sudo journalctl -u sshd` |
| Log file | `/var/log/auth.log` | `/var/log/secure` |
| Validate config | `sudo sshd -t` | `sudo sshd -t` |
| Effective settings | `sudo sshd -T` | `sudo sshd -T` |

Messages you will meet, and what they mean:

| Server message (journal) | Meaning |
|---|---|
| `Accepted publickey for asha from 192.168.56.11 port 50412 ssh2: ED25519 SHA256:...` | Success, with the key's fingerprint, so you know which key was used |
| `Authentication refused: bad ownership or modes for directory /home/asha` | **StrictModes**: the home directory, `~/.ssh` or `authorized_keys` can be written by someone other than the user (or root), so sshd ignores the keys |
| `User asha from 192.168.56.11 not allowed because none of user's groups are listed in AllowGroups` | The account is not in a group your hardening drop-in allows |
| `Connection closed by authenticating user asha 192.168.56.11 port 50412 [preauth]` | The client gave up after the server refused its keys; look at the lines just before it for the reason |
| `<file>: line 3: Bad configuration option: PasswordAuthentcation` then `<file>: terminating, 1 bad configuration options` | sshd will not start: one unknown keyword is fatal |

Use **`sshd -T`** whenever a setting "does not take effect". It prints every setting as sshd will really use it, after reading the main file and every drop-in. That matters because for most keywords **sshd keeps the first value it reads**, and drop-ins are read in name order where the `Include` line sits (at the top of the main file on both distributions). A hardening file called `60-hardening.conf` that sets `PasswordAuthentication no` loses to an earlier `50-cloud-init.conf` that says `yes`, which the Ubuntu installer can create. `sudo sshd -T | grep -i passwordauthentication` settles the question in one line. (C02-L19 explains the drop-in order; here you use it to debug.)

### 4.5 Configuration errors and the second-session rule

Changing sshd's configuration is the classic way to lock yourself out, so experienced administrators follow a fixed routine:

1. **Keep a second session open** (a second SSH connection, or the console) before touching the configuration. An existing SSH session keeps working when sshd is reloaded or even stopped: each logged-in session is its own process, and the units are written so that restarting the listener does not kill them.
2. **Validate before applying:** `sudo sshd -t` prints nothing and exits 0 when the configuration is valid. If it prints an error, fix it before going further.
3. **Reload rather than restart** where possible (`sudo systemctl reload ssh` on Ubuntu, `reload sshd` on Rocky), then **test a new login from a third terminal** before closing the second session.

What happens when someone skips step 2 and restarts with a typo depends on the distribution:

- **Rocky:** `sshd.service` fails; nothing listens on port 22; clients get **Connection refused**. `systemctl status sshd` shows `failed`, and the journal shows the `Bad configuration option` line.
- **Ubuntu 24.04:** systemd itself listens on port 22 through **`ssh.socket`** and starts `ssh.service` when a connection arrives. The unit runs `sshd -t` before starting, so a bad configuration makes that start fail; the client then typically sees the connection accepted and closed (`kex_exchange_identification: ...`) rather than refused, and after repeated failures the socket can stop listening altogether. Check both units: `systemctl status ssh.socket ssh.service`. Socket activation also means a `Port` change needs `sudo systemctl daemon-reload` and `sudo systemctl restart ssh.socket` to take effect (C02-L19); a "port change that did nothing" is a common cause of refused connections on the new port.

### 4.6 Permissions, ownership and labels on the server

With `StrictModes yes` (the default), sshd refuses to use `authorized_keys` if anyone other than the user (or root) could have changed it. The reasoning: if another account can write your home directory, it can replace your `~/.ssh` and add its own key. sshd checks the whole path:

| Path | Required | Typical safe value |
|---|---|---|
| `/home/asha` | Owned by `asha`; not writable by group or others | `750` or `700` (`755` is also accepted) |
| `/home/asha/.ssh` | Owned by `asha`; not writable by group or others | `700` |
| `/home/asha/.ssh/authorized_keys` | Owned by `asha`; not writable by group or others | `600` |

Readability by others does not trigger the refusal; writability does. So `chmod 775 /home/asha`, a common side effect of "fixing" a shared folder with a recursive `chmod`, silently disables that user's key login. The client says only `Permission denied (publickey)`; the server's journal says `bad ownership or modes`.

On **Rocky** there is one more layer: **SELinux labels**. sshd may only read `authorized_keys` files labelled `ssh_home_t`. Files copied into place with `cp` from elsewhere, or home directories moved to a non-standard path, can carry the wrong label, and the refusal then shows up as an AVC denial in `sudo ausearch -m avc -ts recent` rather than as a StrictModes message. The fix is `restorecon -Rv ~/.ssh`, never switching SELinux off (C02-L08).

### 4.7 The firewall: a first look

Both lab servers run a host firewall, and a firewall problem looks like a network problem from the client. In this lesson you only need to **read** the rules; writing a baseline is C02-L21, and how packet filtering works (chains, hooks, nftables) is C04.

```bash
# Ubuntu 24.04 (ubu1)
sudo ufw status verbose
```

```bash
# Rocky Linux 9 (rocky1): which zone handles the host-only interface, and what it allows
sudo firewall-cmd --get-active-zones
sudo firewall-cmd --list-all --zone=public
```

What to look for: is `ssh` (or `22/tcp`) allowed in the zone or ufw rule set that applies to the interface you connect through, and is there any **rich rule** or `DENY` line that matches port 22 first? Remember the default behaviours: ufw **drops** unmatched incoming traffic (client sees a timeout); firewalld **rejects** it with "host prohibited" (client sees "No route to host"); a rule with an explicit `drop` action gives a timeout on either.

**Never "test" by switching the firewall off.** If you must prove the firewall is the cause, add one narrow, temporary rule (C02-L21), test, then make the proper change. Switching it off fixes the symptom, hides the cause, and is the step people forget to undo.

### 4.8 Address, route and name: the commands that settle them

| Question | Command (both distributions) | Healthy looks like |
|---|---|---|
| Which address does `rocky1` resolve to *for programs*? | `getent hosts rocky1` | `192.168.56.12 rocky1` (the address in your inventory) |
| What does DNS alone say? | `resolvectl query rocky1` (Ubuntu) or `dig rocky1` if installed | Useful only when `/etc/hosts` has no entry; DNS is skipped when it does |
| Which interface and source address will be used? | `ip route get 192.168.56.12` | `192.168.56.12 dev enp0s8 src 192.168.56.11 ...` (the host-only interface) |
| Is anything there at all? | `ping -c 3 192.168.56.12` | Replies. No reply is weak evidence: ICMP can be blocked |
| Is the TCP port open, without SSH? | `nc -zv -w 3 192.168.56.12 22` (if `nc` is installed) or `timeout 3 bash -c '</dev/tcp/192.168.56.12/22' && echo open` | `succeeded` / `open` |
| What does the server listen on? (on the server) | `sudo ss -tlnp` | `LISTEN ... 0.0.0.0:22 ... users:(("sshd",...))` (on Ubuntu the listener belongs to `systemd`, through `ssh.socket`) |

Use **`getent hosts`**, not `ping` or DNS tools, to check names: `getent` asks the system resolver library in the same order SSH does (`/etc/nsswitch.conf`: files first, then DNS), so it shows what SSH will really use. A stale `/etc/hosts` line beats a correct DNS record every time.

### 4.9 The console: the access path that does not need the network

Every VM has a **console**: the window your hypervisor opens (VirtualBox's VM window, Hyper-V's *Connect*, UTM's display). It is a virtual keyboard and screen attached directly to the VM, so it works when the network, the firewall and sshd are all broken. Cloud providers offer the same idea as a *serial console* or *session manager* (C16-C19).

The console is the **last resort**, not the first tool, for three reasons: it is slower and clumsier than SSH (no copy and paste in many hypervisors), it does not exist in the same form for every production machine, and using it bypasses the controls SSH gives you (keys, logging of who connected from where). But you must be able to use it:

- Console login uses the **local password** of your account. Key-only SSH does not affect it, so keep that password in your password manager.
- If no account has a usable password, you need the boot-time recovery methods of C02-L23.
- On the console, do the same disciplined work: collect evidence (`systemctl status sshd`, `journalctl -u sshd -n 30`, `firewall-cmd --list-all`, `ls -ld ~`), change one thing, then **test from ubu1 again** rather than declaring victory from the console.

### 4.10 Write it down: incident note and runbook

Every lockout you fix should leave two artefacts. The **incident note** (the template from C01-L06 and C01-L18) records symptom, timeline, evidence, cause per fault, fix and prevention; with several faults, list each with its layer. The **runbook** is the short procedure the next person follows; adding one **prevention step** to it after each incident is how a team stops repeating mistakes. Examples of prevention steps: "run `sshd -t` and keep a second session open before reloading sshd", "after changing permissions on /home, test a key login", "keep /etc/hosts for lab names in one file copied to both VMs".

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Connection refused | The target host answered at once that nothing accepts connections on that port | A firewall drop (which gives a timeout) |
| Connection timed out | No answer came back before the client gave up | A slow server; a refused connection |
| No route to host | The kernel or a firewall reported the destination unreachable | Always a routing problem (on Rocky it is often a firewalld reject) |
| `ssh -v` | Client debug output showing each stage of the connection | Server logs (which say why the server refused) |
| StrictModes | sshd's refusal to trust key files that others could modify | A file being unreadable |
| `sshd -t` / `sshd -T` | Validate the configuration / print the effective settings | Reloading or restarting sshd |
| Socket activation | systemd listens on the port and starts the service on demand (`ssh.socket` on Ubuntu 24.04) | sshd listening by itself |
| Rich rule | A firewalld rule with source, port and action (accept, reject, drop) | A zone's list of allowed services |
| Hypervisor console | Virtual keyboard and screen of a VM, independent of its network | An SSH session |
| Second-session rule | Keep one working session open while you change remote-access settings | Testing in the same session you are changing |

## 5. Architecture and working principles

### 5.1 From error message to layer

```mermaid
%% C02-D14 Is it the network, the firewall or the service?
flowchart TD
    S["ssh rocky1 fails<br/>read the LAST line of the error"] --> E{"Which message?"}
    E -->|"Could not resolve hostname"| N["NAME<br/>getent hosts rocky1<br/>/etc/hosts, resolvectl query"]
    E -->|"No route to host"| R["ADDRESS / ROUTE<br/>ip route get ADDR, ping ADDR<br/>(on Rocky also: firewalld REJECT)"]
    E -->|"Connection timed out"| T["PACKETS DROPPED<br/>host down or wrong address,<br/>or a firewall DROP rule"]
    E -->|"Connection refused"| C["HOST UP, NOTHING LISTENS<br/>sshd stopped or failed,<br/>wrong port"]
    E -->|"Host key verification failed"| H["HOST KEY<br/>rebuilt server or wrong host:<br/>verify fingerprint, ssh-keygen -R"]
    E -->|"Permission denied (publickey)"| A["AUTHENTICATION<br/>wrong user or key, AllowGroups,<br/>~/.ssh modes, SELinux label"]
    E -->|"Connection closed / reset<br/>before login"| K["SERVER DROPPED THE SESSION<br/>broken config behind ssh.socket,<br/>MaxStartups, fail2ban"]
    N --> FIX
    R --> CON
    T --> CON
    C --> CON
    K --> CON
    H --> FIX
    A --> LOG["Server journal says why:<br/>journalctl -u ssh (Ubuntu)<br/>journalctl -u sshd (Rocky)"]
    LOG --> FIX
    CON{"Can you still log in<br/>another way?"} -->|"yes: second session"| SRV["On the server: ss -tlnp, systemctl status,<br/>sshd -t, ufw status / firewall-cmd --list-all"]
    CON -->|"no"| CONS["Hypervisor console<br/>(last resort, always there)"]
    CONS --> SRV
    SRV --> FIX["Change ONE thing, test with ssh -v"]
    FIX -->|"new message"| E
    FIX -->|"logged in"| V["Verify key-only login by name,<br/>write the incident note"]
```

*Figure C02-D14: turning the client's error message into a layer, the evidence to collect there, and the loop of one change and one re-test.*

1. Run the failing command again and read the **last line**. Note it with the time.
2. Map the message to a layer: name, address and route, dropped packets, missing listener, host key, authentication, or an early close by the server.
3. Name problems and host-key problems are fixed on the client. Authentication problems are explained by the server's journal, which you can usually still reach in another session.
4. For route, timeout, refused and early-close messages, you need to look at the server: through a second session if you have one, through the hypervisor console if not.
5. On the server, confirm with one command per suspicion (`ss -tlnp`, `systemctl status`, `sshd -t`, the firewall listing), change **one** thing, and test from the client with `ssh -v`.
6. A *different* message after a fix is progress: you have moved up a layer. Loop until you are logged in, then verify key-only login by name and write the incident note.

*Alt text: A decision flow that starts from the last line of a failed ssh command and sends each error message to the layer it points at: name resolution, address and route, firewall, listening service, host key or authentication, each with the commands that confirm it, ending with a verified login and an incident note.*

### 5.2 Working principles

- **Messages move up the stack as you fix things.** In the lab, the sequence is typically: no route (wrong address) → timeout (firewall drop) → refused (sshd down) → permission denied (modes) → logged in. Each new message is evidence that the previous fault is gone.
- **Client errors say where; server logs say why.** Use both. A `Permission denied` without the server's journal line is a guess.
- **Check what the system will really use, not what you think it uses:** `getent hosts` for names, `ip route get` for routes, `sshd -T` for settings, `ss -tlnp` for listeners, `firewall-cmd --list-all`/`ufw status` for rules.
- **Never weaken security to get in.** Enabling passwords, setting `chmod 777`, disabling SELinux or the firewall "temporarily" are symptoms of skipping diagnosis. Every one of them is a finding in a security review (C02-L21).
- **One access path in reserve.** Keep a second session or the console available before any change to SSH, firewall or network configuration.

## 6. Real-world engineering examples

**The firewall change that only broke new sessions.** An operations team tightens a firewall zone on a fleet of RHEL-family servers during a maintenance window. Everyone already logged in stays logged in, so the change "looks fine". The next morning, new SSH connections fail with "No route to host". Engineers first suspect the network team; one of them notices that "No route to host" for an otherwise reachable host matches firewalld's default reject. `firewall-cmd --list-all` shows the host-only source range was attached to a zone without the `ssh` service. The prevention step added to the change procedure: test a *new* connection from a machine outside the change before closing the window.

**The deploy script that loosened a home directory.** A deploy script runs `chmod -R g+w /home/deploy` so a build group can write a cache. Automated deployments that use the `deploy` user's SSH key start failing with `Permission denied (publickey)`, although nobody touched the keys. The sshd log on the target says `Authentication refused: bad ownership or modes for directory /home/deploy`. The fix moves the shared cache to `/srv/cache` with a proper group (C02-L07) and restores `750` on the home directory.

**The rebuilt server and the scary warning.** A test server is reinstalled from scratch with the same name and address. Everyone's client now prints `REMOTE HOST IDENTIFICATION HAS CHANGED`. Some engineers delete their whole `known_hosts`; one adds `StrictHostKeyChecking no` to their config "to stop the noise". The team's runbook says instead: confirm the new fingerprint through a trusted path (the console: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`), then remove only the old entry with `ssh-keygen -R testserver`. The warning exists to catch the day it is *not* a rebuild.

## 7. Technical demonstration

The demonstration runs from **ubu1** (Ubuntu 24.04) to **rocky1** (Rocky Linux 9) with both VMs healthy after C02-LAB19. You will provoke the safe failures on purpose and read them, so you recognise them in the lab. Keep a **second SSH session to rocky1 open** throughout.

> **About the outputs:** the message texts below are OpenSSH's and systemd's own wording, but this lesson's commands have not yet been run on the course VMs by the authors. Addresses, ports, fingerprints, PIDs and algorithm names on your VMs will differ; debug output is shortened (`...`).

### 7.1 A healthy login, verbosely

```bash
# ubu1 (Ubuntu 24.04)
ssh -v rocky1 true 2>&1 | grep -E 'Reading configuration|Applying options|Connecting to|Connection established|remote software version|Server host key|is known and matches|Authentications that can continue|Offering public key|Server accepts key|Authenticated to'
```

```text
debug1: Reading configuration data /home/asha/.ssh/config
debug1: /home/asha/.ssh/config line 1: Applying options for rocky1
debug1: Reading configuration data /etc/ssh/ssh_config
debug1: Connecting to rocky1 [192.168.56.12] port 22.
debug1: Connection established.
debug1: Remote protocol version 2.0, remote software version OpenSSH_8.7
debug1: Server host key: ssh-ed25519 SHA256:...
debug1: Host 'rocky1' is known and matches the ED25519 host key.
debug1: Authentications that can continue: publickey,gssapi-keyex,gssapi-with-mic
debug1: Offering public key: /home/asha/.ssh/id_ed25519 ED25519 SHA256:... explicit agent
debug1: Server accepts key: /home/asha/.ssh/id_ed25519 ED25519 SHA256:... explicit agent
Authenticated to rocky1 ([192.168.56.12]:22) using "publickey".
```

`grep` keeps one line per stage from section 4.3. Note three facts for later: the address used (`192.168.56.12`), the server's version (`OpenSSH_8.7`, so this really is Rocky 9), and the methods offered (`publickey` plus Rocky's GSSAPI methods, **no `password`**: the hardening from C02-LAB19 works). `-v` writes to standard error, hence `2>&1` before the pipe.

### 7.2 Name problems

```bash
# ubu1
ssh rocky2
getent hosts rocky1 rocky2
```

```text
ssh: Could not resolve hostname rocky2: Name or service not known
192.168.56.12   rocky1
```

`getent` printed a line for `rocky1` and nothing for `rocky2`, and exits with status 2 for "not found", so it is easy to use in scripts. If `getent hosts rocky1` ever prints an address that is not in your inventory, `/etc/hosts` (or DNS) is wrong, and every later layer is being tested against the wrong machine.

### 7.3 Refused, timed out, no route: the same command against three situations

```bash
# ubu1: port 2200 on rocky1 is not open in firewalld
ssh -p 2200 rocky1
```

```text
ssh: connect to host rocky1 port 2200: No route to host
```

The route is fine (port 22 works). This is firewalld's default **reject** for a port its zone does not allow: Linux reports the "host prohibited" ICMP message as "No route to host". Now the opposite direction:

```bash
# rocky1: port 2200 on ubu1 (ufw not enabled yet in this course; it is in C02-L21)
ssh -p 2200 ubu1
```

```text
ssh: connect to host ubu1 port 2200: Connection refused
```

Nothing filters ubu1's port 2200, so ubu1's kernel answers with a TCP reset: refused. Finally an address that gives no answer at all (192.0.2.0/24 is reserved for documentation and is not used by real hosts):

```bash
# ubu1
time ssh -o ConnectTimeout=5 192.0.2.10
```

```text
ssh: connect to host 192.0.2.10 port 22: Connection timed out

real    0m5.0s
```

`ConnectTimeout=5` makes the client give up after 5 seconds; without it you would wait for TCP's retries, about two minutes on Linux defaults. Put `ConnectTimeout 5` in your `~/.ssh/config` `Host *` block so lab failures show up quickly.

Also try an unused address *inside* the host-only network:

```bash
# ubu1
ssh -o ConnectTimeout=5 192.168.56.99
```

```text
ssh: connect to host 192.168.56.99 port 22: No route to host
```

On a local network the kernel first asks "who has 192.168.56.99?" (ARP); when nobody answers after about three seconds it reports the host unreachable. Two causes, one message: that is why you check the address (`getent`, inventory) before blaming the firewall.

### 7.4 Proving a port is open without SSH

```bash
# ubu1
timeout 3 bash -c '</dev/tcp/192.168.56.12/22' && echo "22 open" || echo "22 not reachable"
```

```text
22 open
```

Bash opens a TCP connection when you redirect from `/dev/tcp/HOST/PORT` (a Bash feature, not a real file). This tests steps 1-5 without involving SSH keys, so it separates "network or service" from "authentication". `nc -zv 192.168.56.12 22` does the same if `netcat` is installed.

### 7.5 An authentication failure and the server's reason

Make your home directory on rocky1 group-writable, in the **second session**, and try a new login:

```bash
# rocky1, second session (Rocky Linux 9)
chmod 775 ~
```

```bash
# ubu1
ssh rocky1 true
```

```text
asha@rocky1: Permission denied (publickey,gssapi-keyex,gssapi-with-mic).
```

Network, firewall, sshd and host key all worked; the problem is authentication. The client cannot say more, so ask the server:

```bash
# rocky1, second session
sudo journalctl -u sshd -n 5 --no-pager
```

```text
Nov 12 10:41:07 rocky1 sshd[2214]: Authentication refused: bad ownership or modes for directory /home/asha
Nov 12 10:41:07 rocky1 sshd[2214]: Connection closed by authenticating user asha 192.168.56.11 port 50412 [preauth]
```

Fix and re-test:

```bash
# rocky1, second session
chmod 750 ~
ls -ld ~ ~/.ssh ~/.ssh/authorized_keys
```

```text
drwxr-x---. 4 asha asha  111 Nov 12 09:02 /home/asha
drwx------. 2 asha asha   48 Nov 12 09:02 /home/asha/.ssh
-rw-------. 1 asha asha  101 Nov 12 09:02 /home/asha/.ssh/authorized_keys
```

The dot after the permission letters on Rocky means the file has an SELinux label; `ls -Z ~/.ssh/authorized_keys` shows it (`ssh_home_t`). Now `ssh rocky1 true` from ubu1 succeeds silently.

### 7.6 A configuration error caught before it hurts

On ubu1, add a hardening line with a typo, the way a tired administrator might, and validate before reloading:

```bash
# ubu1 (Ubuntu 24.04)
echo 'PermitRootLogn no' | sudo tee /etc/ssh/sshd_config.d/45-demo.conf
sudo sshd -t; echo "exit status $?"
```

```text
PermitRootLogn no
/etc/ssh/sshd_config.d/45-demo.conf: line 1: Bad configuration option: PermitRootLogn
/etc/ssh/sshd_config.d/45-demo.conf: terminating, 1 bad configuration options
exit status 255
```

The wording varies with the mistake (a bad value instead of a bad keyword gives a different message), but the pattern is always the same: file, line number, problem, and a non-zero exit status. Because you validated first, nothing broke. Remove the file and validate again:

```bash
# ubu1
sudo rm /etc/ssh/sshd_config.d/45-demo.conf
sudo sshd -t && echo "configuration OK"
```

```text
configuration OK
```

Had you restarted with the typo, Rocky would refuse connections, and Ubuntu's `ssh.socket` would accept and immediately close them; in both cases your open second session would still work, which is exactly why the rule exists.

### 7.7 Proving the hardening from the outside

```bash
# ubu1
sudo sshd -T | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowgroups) '
ssh -v -o BatchMode=yes -o PubkeyAuthentication=no rocky1 true 2>&1 | grep 'can continue'
```

```text
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
allowgroups ops
debug1: Authentications that can continue: publickey,gssapi-keyex,gssapi-with-mic
```

The first command shows ubu1's own effective server settings. The second asks rocky1, from outside, which methods it still offers once keys are skipped: no `password`, no `keyboard-interactive`. This is how the lab's check script proves that nobody "fixed" a lockout by turning passwords back on.

### 7.8 Using the console

Open rocky1's window in your hypervisor and log in as `asha` **with your password**. From there, the same evidence commands work: `systemctl status sshd`, `sudo journalctl -u sshd -n 30`, `sudo firewall-cmd --list-all`, `ls -ld ~`. Two practical tips: switch to a larger console font if the text is small (`sudo setfont` is rarely worth it; most hypervisors can scale the window), and type commands rather than pasting, since many console windows do not pass the clipboard. When you have fixed something on the console, test from ubu1 before you call it done.

## 8. Hands-on lab

The full lab is in [`../labs/LAB20_Locked_Out_Of_Rocky1/README.md`](../labs/LAB20_Locked_Out_Of_Rocky1/README.md). Summary:

- **Objective:** restore key-only SSH from ubu1 to rocky1 by name after four simultaneous faults, without weakening any security setting, and write an incident note plus one runbook prevention step.
- **Environment and cost:** ubu1 and rocky1 with their hypervisor consoles (tier `local-vm`); free; about 75 minutes.
- **Part A, rehearsal on ubu1 (scripted, about 25 minutes):** `setup.sh` builds a practice SSH server called `rocky1-lab` on ubu1 itself (a second sshd on `127.0.0.20:2222`, with its own account, hardening drop-in and firewall table), proves a key login works, then breaks it with the same four kinds of fault as Part B. You fix it from the ticket alone; `check.sh` verifies. Nothing touches ubu1's real SSH server.
- **Part B, the real lockout (about 50 minutes):** `files/break_rocky1.sh` (on rocky1) applies an sshd drop-in typo plus restart, a firewalld rule that drops port 22 in the host-only zone, and a group-writable home directory; `files/break_ubu1.sh` (on ubu1) points `rocky1` at the wrong address in `/etc/hosts`. You restore access, using the console only when SSH cannot help.
- **Validation:** `bash check_from_ubu1.sh` tests from the client side: resolution to rocky1's real address, key login, publickey-only methods, root refused, sshd and firewalld active, safe modes, SELinux enforcing.

**Browser practice:** this lesson's page offers a two-VM browser exercise in which an SSH connection between two in-browser Linux machines fails and you diagnose it with the same commands. It practises reading the messages and the server log; the lab adds the firewall, the console and Rocky specifics.

## 9. Common mistakes and troubleshooting

**Beginner mistakes**

| Mistake | Why it hurts | Instead |
|---|---|---|
| Reading only the first line of the error, or none | The decisive line is usually the last one | Read the last line; then run `ssh -v` |
| Rebooting the server "to see if it helps" | Destroys the state (failed unit, journal context) and often does not fix configuration faults | Collect evidence first; a reboot is a change like any other |
| Treating every failure as "the network" | `Permission denied` and `Host key verification failed` prove the network works | Map the message to its layer (section 4.2) |
| Testing with `ping` only | ICMP may be blocked while SSH works, or allowed while SSH is filtered | Test the TCP port itself (section 7.4) |
| Editing `sshd_config` in the only session | One typo and a restart, and you are locked out | Second session, `sshd -t`, reload, test a new login |
| Deleting `~/.ssh/known_hosts` entirely after a host-key warning | Throws away every other server's verified key | Verify the new fingerprint, then `ssh-keygen -R NAME` |

**Production failures and their tell-tale signs**

| Symptom | Likely cause | Confirm with | Fix |
|---|---|---|---|
| Timeouts to one server only, after a firewall change | Drop rule or zone change | `firewall-cmd --list-all --zone=Z`, `ufw status numbered` | Remove or correct the one rule; keep the firewall on |
| "No route to host" to a Rocky server that answers ping | firewalld rejects the port | `firewall-cmd --list-all` | Allow `ssh` in the zone that handles the source (C02-L21) |
| Refused after a config change | sshd failed to start | `systemctl status sshd`, `journalctl -u sshd -n 20`, `sshd -t` | Fix the line `sshd -t` names, restart, test |
| Some users denied, others fine | `AllowGroups`, modes or labels for those users | Server journal lines for that user | Add to the right group, fix modes, `restorecon -Rv ~/.ssh` |
| Works by address, not by name | Wrong `/etc/hosts` or DNS | `getent hosts NAME` | Correct the entry; keep one source of truth |
| New port "does not work" on Ubuntu 24.04 | Socket activation still listens on the old port | `ss -tlnp`, `systemctl status ssh.socket` | `daemon-reload` and `restart ssh.socket` |

**Debugging procedure (memorise this order):** reproduce and read the last line → `getent hosts` → TCP port test → `ssh -v` → server: `ss -tlnp`, `systemctl status`, `sshd -t`, journal, firewall listing → one change → re-test from the client → note it.

**Security mistakes.** Turning on `PasswordAuthentication yes` "just for now", `chmod 777` on a home directory, `setenforce 0`, `systemctl stop firewalld`, or `StrictHostKeyChecking no` in a client config. Each one hides a cause and creates a new risk. C02-SV2 fails any fix of this kind.

**Performance-flavoured issues.** A login that takes 10-30 seconds before the prompt usually waits on a timeout somewhere: reverse DNS lookups (`UseDNS`, off by default in current OpenSSH), GSSAPI attempts, or a slow `pam` module. `ssh -v` with timestamps (`ssh -v ... 2>&1 | ts` if `moreutils` is installed) shows the pause.

## 10. Best practices

- **Always have two ways in.** A second session during any change, and console access (with a known local password) for every server you are responsible for.
- **Validate, then reload, then test a new connection** for every SSH change; automate the `sshd -t` step in any script that edits sshd configuration.
- **Set `ConnectTimeout`** in your client configuration so failures surface in seconds, and use `BatchMode=yes` in scripts so they never hang on a prompt.
- **Keep names consistent.** One inventory, one `/etc/hosts` block copied to every lab VM (or one DNS zone), and `getent hosts` in your checklist.
- **Prove hardening from the outside** (`PubkeyAuthentication=no` test), not only by reading configuration files.
- **Log what you see.** Times, messages and commands in your notes while you work; the incident note writes itself afterwards.
- **Turn every incident into a runbook line.** The prevention step is the part that pays back the time you lost.

## 11. Knowledge check

1. **(Multiple choice)** `ssh rocky1` prints `ssh: connect to host rocky1 port 22: Connection refused`. Which layer is the *most likely* cause?
   a) Name resolution b) A firewall drop rule c) No process listening on port 22 d) Wrong key in `authorized_keys`
2. **(Multiple choice)** Which client message proves that the network, firewall and sshd all worked?
   a) `Connection timed out` b) `No route to host` c) `Permission denied (publickey)` d) `Could not resolve hostname`
3. **(Conceptual)** Explain why "No route to host" from ubu1 to rocky1 can be caused by two completely different problems, and give the first command you would run to tell them apart.
4. **(Practical)** Write the `ssh` command that shows, from ubu1, which authentication methods rocky1 offers once keys are skipped, without ever prompting for a password. What output proves password login is off?
5. **(Scenario)** After a colleague "tidied up" `/home` on rocky1, `asha` gets `Permission denied (publickey)` while `ravi` logs in fine. What do you look at on rocky1, what message do you expect, and what is the fix?
6. **(Scenario)** You restarted sshd on rocky1 with a typo in a drop-in and closed your session. ubu1 now gets "Connection refused". Describe how you regain access and what you check before restarting sshd again.
7. **(Conceptual)** Why does this lesson tell you to use `getent hosts rocky1` rather than `ping rocky1` or a DNS lookup to check name resolution?
8. **(Practical)** On Ubuntu 24.04 you changed `Port 22` to `Port 2022` in a drop-in, ran `sshd -t` and `systemctl reload ssh`, but `ssh -p 2022 ubu1` is refused and port 22 still answers. What did you miss?

Answers with explanations: [`../exercises/L20_answers.md`](../exercises/L20_answers.md)

## 12. Practical assignment

**Write the remote-access runbook for the Brewbase lab, and test it against a fault you did not create.**

**Context.** After C02-LAB20, the team wants a one-page runbook titled "Cannot SSH to a lab server" that anyone can follow at 3 a.m. You will write it, then ask a study partner (or use the lab's Part A with a new fault you choose blind, see hints) to break rocky1 once more, and follow your own runbook to fix it.

**Requirements.**

1. The runbook starts from the client's error message and maps each of at least **six** messages to the layer and the confirming command (a table is fine).
2. It contains the debugging order as numbered steps with exact commands for **both** Ubuntu and Rocky where they differ (unit names, log files, firewall commands).
3. It has a section "Before you change SSH, firewall or network settings" with the second-session rule, `sshd -t` and a new-login test.
4. It has a section "Console access" stating how to reach each VM's console in your hypervisor and which account and password to use (store the password reference, not the password).
5. It lists at least **three prevention steps** learned from C02-LAB20.
6. You run it once against an unseen fault and write a short incident note (symptom, evidence, cause, fix, prevention).

**Acceptance criteria.**

- Every command in the runbook runs as written on ubu1 or rocky1 (as marked) without errors.
- The message-to-layer table matches section 4.2, including the firewalld "No route to host" case.
- The incident note quotes the client message *and* a server-side line (journal, firewall listing or `stat` output) as evidence.
- No step in the runbook weakens security (no password authentication, no disabling firewall or SELinux, no `chmod 777`).
- `bash check_from_ubu1.sh` passes after your fix.

Hints (open only after a real attempt): [`../exercises/L20_hints.md`](../exercises/L20_hints.md) · Reference solution (open last): [`../exercises/L20_solution.md`](../exercises/L20_solution.md)

## 13. Lesson summary

- An SSH login is a chain: **name → route → packets arrive → firewall → listener → key exchange → host key → authentication → session**. The first broken link explains the failure.
- The client's last line names the layer: *could not resolve* (name), *no route* (address, or a firewalld reject), *timed out* (dropped), *refused* (nothing listening), *host key verification failed* (identity), *permission denied* (authentication: the network is fine).
- `ssh -v` shows how far the conversation got; the server's journal (`journalctl -u ssh` on Ubuntu, `-u sshd` on Rocky) says why it refused; `sshd -T` shows the settings sshd really uses.
- StrictModes ignores keys when `~`, `~/.ssh` or `authorized_keys` are writable by others; on Rocky, wrong SELinux labels do the same.
- Change SSH settings only with a **second session open**, after `sshd -t`, and test a **new** login before closing it.
- The hypervisor console is the access path of last resort; it needs a working local password.
- Fix one thing at a time, never by weakening security, and finish with an incident note and a runbook prevention step.

## 14. Further learning

Optional. Our lesson is complete without these.

- [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys) (DigitalOcean Community): a broad practical reference for client options, configuration and keys, useful when you meet an option this lesson did not cover.
- [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) (SadServers): several free scenarios are network and SSH faults on real broken servers, under time pressure like an interview.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): its "OpenSSH" page has a detailed troubleshooting section that applies to any distribution.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the firewalld and SELinux guides for RHEL 9 explain zones, rich rules and `ssh_home_t` in depth for Rocky.
