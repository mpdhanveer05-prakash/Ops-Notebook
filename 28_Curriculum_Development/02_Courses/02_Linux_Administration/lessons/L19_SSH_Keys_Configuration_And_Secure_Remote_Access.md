---
id: C02-L19
course: C02
module: C02-M6
title: SSH - keys, configuration and secure remote access
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L18, C02-L07]
environment: local-vm
cost: "Free"
tools: ["OpenSSH 9.6p1 (Ubuntu 24.04, ubu1)", "OpenSSH 8.7p1 (Rocky Linux 9, rocky1)", "OpenSSH client on the host (Windows 10/11, macOS or Linux)", "ssh-keygen, ssh-agent, ssh-add, ssh-copy-id, scp, sftp, rsync"]
diagrams: [C02-D13]
labs: [C02-LAB19]
browser: {runtime: linux-net, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# SSH - keys, configuration and secure remote access

## 1. Lesson introduction

Until now you have typed a password every time you logged in to ubu1 and rocky1. That is fine for two lab VMs and a disaster for a real fleet. Passwords can be guessed: any SSH server on the internet sees automated password-guessing attempts within minutes of going online. Passwords are typed by hand, so they cannot be used safely by scripts, CI pipelines or configuration management (C14). And a password reused on several servers spreads one leak everywhere.

**SSH keys** fix all three problems. You generate a key pair once; the public half goes on every server you may log in to; the private half never leaves your machine, protected by a passphrase and held in memory by an agent. Then you **turn passwords off** on the servers, forbid direct root logins, and allow only the group of people who should administer the machine. Done carelessly, that last step locks you out of your own server; done with the routine in this lesson (drop-in file, `sshd -t`, reload, test in a second session) it is safe.

This lesson covers the client side (keys, agent, `known_hosts`, `~/.ssh/config`, `scp`/`sftp`/`rsync`, a port forward) and the server side (`authorized_keys`, `sshd_config.d` drop-ins, validation, Ubuntu 24.04's socket activation). How the SSH protocol itself works (key exchange, ciphers, tunnelling and jump hosts in depth) belongs to C04-L16.

## 2. Prerequisites

- Users, groups and sudo, including group membership (C02-L06); permissions on files and directories (C02-L07).
- Static addresses and names for ubu1 (`192.168.56.11`) and rocky1 (`192.168.56.12`) from C02-L18/LAB18.
- systemd units, `reload` vs `restart` and socket units in outline (C02-L11).
- A terminal with the OpenSSH client on your host (built into Windows 10/11, macOS and Linux).

**Self-check:**

1. What does `chmod 600` allow, and for whom?
2. Which file tells a Linux machine which groups a user belongs to?
3. What is the difference between `systemctl reload` and `systemctl restart`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Generate** an Ed25519 key pair with a passphrase, load it into `ssh-agent`, install the public key on a server, and log in without a password.
2. **Verify** a server's host key fingerprint and **explain** what the `known_hosts` warning protects against.
3. **Harden** sshd with a drop-in (no root login, no passwords, `AllowGroups`) and **validate** it with `sshd -t`/`sshd -T` before reloading, keeping a second session open.
4. **Explain** Ubuntu 24.04's `ssh.socket` activation and its effect on port changes.
5. **Organise** connections in `~/.ssh/config` (Host, HostName, User, IdentityFile, ProxyJump), **copy** files with `scp`, `sftp` and `rsync`, and **forward** a local port with `-L`.

## 4. Conceptual explanation

### 4.1 The client-server model, briefly

*Refresher (C04-L16 owns the protocol):* `ssh` is the client; `sshd` is the server daemon, listening on **TCP port 22** by default. A connection has three phases: (1) the two sides agree on algorithms and derive a shared, encrypted session (key exchange); (2) the **server proves its identity** with its **host key**; (3) the **user authenticates**, with a password, a public key or other methods. Only then does the server start a shell or run a command. Everything after phase 1 is encrypted, including your password if you use one, so the risk of passwords is guessing and reuse, not sniffing.

### 4.2 Key pairs

A **key pair** is two mathematically linked keys. The **private key** can create signatures; the **public key** can only verify them. Giving the public key to a server costs you nothing; anybody who obtains the private key becomes you.

```bash
ssh-keygen -t ed25519 -C "asha@laptop" -f ~/.ssh/id_ed25519
```

- `-t ed25519` chooses the Ed25519 algorithm: short keys (the public key is one short line), fast, and recommended for new keys. OpenSSH 9.5 and later (Ubuntu 24.04 has 9.6) generate Ed25519 by default; older versions such as Rocky 9's 8.7 default to RSA, so always pass `-t` explicitly. Use RSA (3072 bits or more) only for very old servers.
- `-C` sets a comment, usually who and where, to recognise the key later in `authorized_keys`.
- `-f` names the file: the private key `id_ed25519` and the public key `id_ed25519.pub`.
- The **passphrase** encrypts the private key on disk. If someone copies the file, it is useless without the passphrase. Use one for personal keys; unattended automation uses dedicated keys with tightly restricted rights instead (C11 covers deployment keys and short-lived credentials).

**ssh-agent** keeps decrypted private keys in memory so you type the passphrase once per session: `ssh-add ~/.ssh/id_ed25519` loads it, `ssh-add -l` lists loaded keys. The agent signs on the client's behalf; the key never travels to the server. (Agent *forwarding*, `-A`, lets a remote server use your agent; avoid it on servers you do not fully trust, and prefer `ProxyJump`, section 4.8.)

### 4.3 Installing a public key: authorized_keys

On the server, each user's `~/.ssh/authorized_keys` lists the public keys allowed to log in as that user, one per line:

```text
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIC... asha@laptop
from="192.168.56.0/24",no-agent-forwarding ssh-ed25519 AAAAC3Nz... deploy@ci
```

The second line shows optional **options** before the key: `from=` restricts source addresses, `no-agent-forwarding`, `command="..."` forces a single command. `ssh-copy-id -i ~/.ssh/id_ed25519.pub asha@ubu1` appends the key and sets permissions for you (it logs in with your password once). Windows does not include `ssh-copy-id`; the lab shows a one-line PowerShell equivalent.

**Permissions matter.** sshd's `StrictModes` (on by default) **ignores** `authorized_keys` if the user's home directory, `~/.ssh` or the file can be written by anyone else, because then someone else could add their key. Use: home not group- or world-writable, `~/.ssh` **700**, `authorized_keys` **600**, all owned by the user. On Rocky Linux, SELinux also requires the right label; `restorecon -Rv ~/.ssh` fixes keys copied in by unusual means.

### 4.4 Host keys and known_hosts

Users authenticate to the server, but first the **server authenticates to you**. Each server has host key pairs in `/etc/ssh/ssh_host_*_key`, created at installation. The first time you connect, the client shows the key's **fingerprint** (a short hash) and asks whether to trust it:

```text
The authenticity of host 'ubu1 (192.168.56.11)' can't be established.
ED25519 key fingerprint is SHA256:Qm8p2k1v4cW0y3Yf0b7Jd2S9mXr6tZ3nV1aE5hL8uKc.
Are you sure you want to continue connecting (yes/no/[fingerprint])?
```

The right answer is to **compare** that fingerprint with one you got through a trusted channel, for example from the VM console: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. Once accepted, the key is stored in `~/.ssh/known_hosts`. On every later connection the client compares; if the key has **changed**, it refuses with `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!`.

That warning protects you against a **man-in-the-middle**: someone who intercepts your connection (a rogue Wi-Fi access point, a hijacked address) and pretends to be the server, so that you type your password into their machine. It also fires for innocent reasons: the server was reinstalled, or a new VM took the old address. Never "fix" it blindly; find out why, and only then remove the old entry with `ssh-keygen -R ubu1`. Clouds and large fleets distribute host keys automatically (SSH certificates, `SSHFP` DNS records; C04-L16), so that users never have to answer the question by eye.

### 4.5 Server configuration: sshd_config and drop-ins

sshd reads `/etc/ssh/sshd_config`. On both Ubuntu 24.04 and Rocky Linux 9, its first active line is:

```text
Include /etc/ssh/sshd_config.d/*.conf
```

So every `*.conf` file in `sshd_config.d` is read **before** the rest of the main file, in lexical order of name. Two facts decide which setting wins:

- For most keywords **the first value sshd reads is the one it uses**; later lines for the same keyword are ignored. (This is the opposite of most configuration files, and of systemd drop-ins.)
- Because the include comes first, a drop-in beats the main file, and a drop-in with a **lower** name beats a higher one: `10-c02-hardening.conf` beats `50-cloud-init.conf`.

Installers and cloud images add their own drop-ins: on Ubuntu you may find `50-cloud-init.conf` (it can contain `PasswordAuthentication yes`) or `60-cloudimg-settings.conf`; on Rocky 9 `50-redhat.conf` and, if root SSH login was allowed during installation, `01-permitrootlogin.conf`, which sorts before `10-` and would win. Always look at the directory and verify the **effective** result rather than reading files.

The baseline this course uses:

```text
# /etc/ssh/sshd_config.d/10-c02-hardening.conf
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AllowGroups ops
```

| Setting | Effect | Why |
|---|---|---|
| `PermitRootLogin no` | root cannot log in over SSH at all | Admins log in as themselves and use `sudo`: every action is attributable (C02-L06). The OpenSSH default, `prohibit-password`, still allows root with a key |
| `PasswordAuthentication no` | No passwords | Removes password guessing completely |
| `KbdInteractiveAuthentication no` | No keyboard-interactive method | With PAM, this method can also ask for a password; turn it off too |
| `PubkeyAuthentication yes` | Keys allowed (default, stated for clarity) | |
| `AllowGroups ops` | Only members of `ops` may log in, whatever else they have | Least privilege: other accounts (service users, developers) cannot get a shell even with a key |

`AllowGroups` is powerful and dangerous: if **your** account is not in `ops`, applying it locks you out. Check `id` first.

### 4.6 Changing sshd safely

sshd is the door you are standing in. The routine:

1. **Keep a session open** (or have the VM console ready). An existing session survives a reload of sshd; it is your way back if the new configuration locks out new logins.
2. **Change a drop-in**, not the vendor's `sshd_config`.
3. **Validate syntax:** `sudo sshd -t`. Silence means OK; any error (`Bad configuration option`, `unsupported option`) must be fixed first. Never reload a configuration that fails `sshd -t`.
4. **Check the effective values:** `sudo sshd -T -C user=asha,host=x,addr=192.168.56.1 | grep -E 'permitrootlogin|passwordauthentication|allowgroups'`. `-T` prints the configuration sshd would apply, after includes and first-value-wins; `-C` evaluates `Match` blocks for a given connection.
5. **Reload:** `sudo systemctl reload ssh` (Ubuntu; the service is `ssh`) or `sudo systemctl reload sshd` (Rocky). A reload makes sshd re-read its configuration for new connections without dropping existing ones.
6. **Test in a new session** from the host: a key login works, `ssh -o PubkeyAuthentication=no user@server` ends with `Permission denied (publickey)` (the list in brackets is what the server still offers), root is refused.

### 4.7 Ubuntu 24.04: socket activation and port changes

On Ubuntu 24.04, SSH is started by **socket activation**: `ssh.socket` (a systemd socket unit, C02-L11) holds port 22 and starts `ssh.service` when the first connection arrives. Two consequences:

- `ss -ltnp` shows port 22 held by `systemd` as well as `sshd`, and `systemctl status ssh` may show the service inactive until someone connects. That is normal.
- **Changing `Port` or `ListenAddress`** in `sshd_config` is not enough: the socket unit decides where to listen. Ubuntu generates the socket's settings from `sshd_config` at `systemctl daemon-reload`, so the sequence is: edit, `sudo sshd -t`, `sudo systemctl daemon-reload`, `sudo systemctl restart ssh.socket`. Check with `systemctl cat ssh.socket` and `ss -ltn`. A plain `systemctl restart ssh` leaves the old port in place, a known surprise documented in Ubuntu's bug tracker.

Changing only authentication settings (as this lesson does) needs just `sshd -t` and `systemctl reload ssh`. On **Rocky Linux** sshd is a normal service; changing the port there needs SELinux to allow it: `sudo semanage port -a -t ssh_port_t -p tcp 2222`, and a firewall rule (C02-L21). Moving SSH to another port reduces log noise from scanners; it is not a security control on its own.

### 4.8 Client configuration: ~/.ssh/config

Typing `ssh -i ~/.ssh/id_ed25519_c02 asha@192.168.56.11` gets old fast. `~/.ssh/config` stores per-host settings:

```text
Host ubu1
    HostName 192.168.56.11
    User asha
    IdentityFile ~/.ssh/id_ed25519_c02

Host rocky1
    HostName 192.168.56.12
    User asha
    IdentityFile ~/.ssh/id_ed25519_c02
    ProxyJump ubu1
```

- `Host` is the alias you type (`ssh ubu1`), and may contain wildcards (`Host *.lab`); `HostName` is the real address or name.
- `User` and `IdentityFile` save typing; add `IdentitiesOnly yes` when you have many keys, so the client offers only the named one (servers disconnect after too many failed keys).
- **`ProxyJump ubu1`** reaches rocky1 *through* ubu1: the client connects to ubu1, asks it to open a TCP connection to rocky1:22, and runs a second, end-to-end encrypted SSH session over it. ubu1 never sees rocky1's session keys or your private key. This is the **jump host** (bastion) pattern used to reach private networks; on the command line, `ssh -J ubu1 asha@rocky1`.
- Like sshd, the client uses the **first** value it finds, so put specific `Host` blocks before general `Host *` blocks.

The file must not be writable by others (`chmod 600 ~/.ssh/config` on Linux/macOS). On Windows it is `C:\Users\<you>\.ssh\config`.

### 4.9 Copying files and forwarding a port

| Tool | Use | Example |
|---|---|---|
| `scp` | Copy files like `cp`, across machines | `scp report.txt ubu1:/tmp/`; `scp -r ubu1:/var/log/brewbase ./logs` |
| `sftp` | Interactive file session (`ls`, `get`, `put`) | `sftp ubu1` |
| `rsync -avz` | Synchronise directories, transferring only differences; resumable; keeps permissions and times | `rsync -avz ./site/ ubu1:/srv/site/` (the trailing `/` on the source copies its contents) |

All three use your keys and `~/.ssh/config` aliases. Since OpenSSH 9.0, `scp` uses the SFTP protocol underneath by default. `rsync` must be installed on both ends; `-a` archive (recursive, keep metadata), `-v` verbose, `-z` compress, `--delete` makes the destination an exact mirror (use with care), `-n` is a dry run.

**Local port forwarding** (`-L`) makes a remote service appear on your machine:

```bash
ssh -L 8080:192.168.56.11:3000 ubu1
```

While this session is open, `http://127.0.0.1:8080/` on your host is carried inside SSH to ubu1, which connects to `192.168.56.11:3000`. Useful for reaching an admin interface that listens only on a private address, without opening a firewall port. Remote forwarding (`-R`), dynamic SOCKS proxies (`-D`) and tunnelling design are C04-L16 topics.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Key pair | Private key (signs, keep secret) and public key (verifies, share) | A password |
| Passphrase | Encrypts the private key file | The account password |
| ssh-agent | Holds decrypted keys in memory and signs for the client | Agent forwarding (`-A`) |
| authorized_keys | Server-side list of public keys allowed to log in as a user | known_hosts |
| Host key | The server's key pair, proving its identity | Your user key |
| known_hosts | Client-side record of trusted host keys | authorized_keys |
| Fingerprint | Short hash of a key, for comparison by humans | The key itself |
| Drop-in (`sshd_config.d`) | Extra config file included before the main file; first value wins | systemd drop-ins (last value wins) |
| `sshd -t` / `sshd -T` | Test syntax / print effective configuration | `systemctl reload` |
| Socket activation | systemd holds the port and starts sshd on demand (Ubuntu `ssh.socket`) | A stopped service |
| ProxyJump | Reach a host through a jump host, end-to-end encrypted | Agent forwarding |
| Local forward (`-L`) | Local port carried through SSH to a remote address | VPN |

## 5. Architecture and working principles

```mermaid
%% C02-D13 SSH key authentication sequence
sequenceDiagram
    participant C as ssh client (your host)
    participant A as ssh-agent
    participant S as sshd (ubu1)
    C->>S: TCP connect to port 22
    S-->>C: version string, algorithm lists
    C->>S: key exchange (both derive a shared session key)
    S-->>C: host public key + signature over the exchange
    Note over C: compare host key with ~/.ssh/known_hosts<br/>unknown: ask; changed: refuse (possible MITM)
    C->>S: request user "asha", method publickey, public key
    Note over S: is this key in ~asha/.ssh/authorized_keys?<br/>(owner and modes must be strict)
    S-->>C: key acceptable, prove you hold the private key
    C->>A: sign session data with private key
    A-->>C: signature
    C->>S: signature
    Note over S: verify signature with the public key<br/>apply PermitRootLogin, AllowGroups, ...
    S-->>C: authentication success, open session
```

*Figure C02-D13: how a key login proceeds, and where each file and setting is used.*

1. The client connects to port 22 and both sides negotiate algorithms and derive a session key; from here everything is encrypted.
2. The server signs the exchange with its **host key**; the client checks that key against `known_hosts` (ask if unknown, refuse if changed).
3. The client offers the user's **public key**; the server looks for it in that user's `authorized_keys`, checking ownership and modes.
4. The server asks for proof; the agent signs data bound to this session with the **private key**, which never leaves the client.
5. The server verifies the signature, applies its policy (`PermitRootLogin`, `AllowGroups`, ...) and opens the session.

*Alt text: The client connects to port 22, both sides agree on algorithms and a shared session key, and the server proves its identity with its host key, which the client checks against known_hosts. The user then offers a public key; the server finds it in authorized_keys and sends a challenge bound to the session, the client signs it with the private key (unlocked by ssh-agent), the server verifies the signature and checks sshd rules such as AllowGroups, and opens the session.*

**Working principles:**

- **Identity in both directions:** host keys protect you from the wrong server; user keys protect the server from the wrong user.
- **The private key never travels.** Only signatures do; a stolen signature is useless for another session.
- **Policy is the server's:** a valid key is necessary, not sufficient; `AllowGroups` and `PermitRootLogin` still apply.
- **Effective configuration is what counts:** first value wins across includes; check with `sshd -T`.

## 6. Real-world engineering examples

**The weekend of password guessing.** A team exposes a test VM with password login to the internet for a demo. By Monday `journalctl -u ssh` shows tens of thousands of failed logins for `root`, `admin` and `ubuntu`, and one success: a test account with password `test123`, now running a cryptocurrency miner. The rebuild uses keys only, `PasswordAuthentication no`, no root login, and `AllowGroups` for the admin group; C02-L21 adds fail2ban and a firewall.

**The drop-in that did not win.** An engineer adds `PasswordAuthentication no` to the end of `sshd_config` on cloud VMs, but password login still works. `sudo sshd -T | grep passwordauth` shows `yes`: the cloud image's `50-cloud-init.conf`, included at the top, already set it, and the first value wins. Moving the setting into `10-hardening.conf` fixes it, and the team adds `sshd -T` checks to its configuration management.

**The bastion.** A company's database servers have no public addresses. Engineers reach them with `ProxyJump bastion` entries in a shared `~/.ssh/config` template. The bastion runs nothing else, allows only the `ops` group with keys, and logs every connection. Agent forwarding is disabled on it, so a compromised bastion cannot use engineers' keys.

## 7. Technical demonstration

The demonstration uses a Linux or macOS host shell (Windows PowerShell differences are noted), ubu1 (`192.168.56.11`) and rocky1 (`192.168.56.12`) from C02-LAB18, and the user `asha` (group `ops`, C02-LAB07). Keep a console or session open on each VM while changing sshd.

> **About the outputs:** formats follow OpenSSH 9.6p1 (Ubuntu 24.04) and 8.7p1 (Rocky 9); fingerprints and keys shown are made-up examples, and the commands have not been run against the course VMs by the authors. The lab's practice-server scripts automate the same steps.

### 7.1 Create a key and load it into the agent

```bash
# host
ssh-keygen -t ed25519 -C "asha@c02-host" -f ~/.ssh/id_ed25519_c02
eval "$(ssh-agent -s)"; ssh-add ~/.ssh/id_ed25519_c02; ssh-add -l
```

```text
Generating public/private ed25519 key pair.
Enter passphrase (empty for no passphrase):
Your identification has been saved in /home/asha/.ssh/id_ed25519_c02
Your public key has been saved in /home/asha/.ssh/id_ed25519_c02.pub
The key fingerprint is:
SHA256:7wq0x3dN1bQ8pKc2YvL5mF9sTzR4hE6aJ0uIoP3gV1s asha@c02-host
Agent pid 4120
Identity added: /home/asha/.ssh/id_ed25519_c02 (asha@c02-host)
256 SHA256:7wq0x3dN1bQ8pKc2YvL5mF9sTzR4hE6aJ0uIoP3gV1s asha@c02-host (ED25519)
```

`256` is the Ed25519 key size in bits. On Windows, start the `ssh-agent` service once as administrator (`Get-Service ssh-agent | Set-Service -StartupType Automatic; Start-Service ssh-agent`), then `ssh-add`.

### 7.2 First connection: verify the host key

On ubu1's **console**, read the real fingerprint:

```bash
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
```

```text
256 SHA256:Qm8p2k1v4cW0y3Yf0b7Jd2S9mXr6tZ3nV1aE5hL8uKc root@ubu1 (ED25519)
```

Then connect from the host and compare before typing `yes`; the client stores the key in `~/.ssh/known_hosts`.

### 7.3 Install the public key and check permissions

```bash
# host (Linux/macOS)
ssh-copy-id -i ~/.ssh/id_ed25519_c02.pub asha@192.168.56.11
ssh -i ~/.ssh/id_ed25519_c02 asha@192.168.56.11 'ls -ld ~ ~/.ssh ~/.ssh/authorized_keys'
```

```text
Number of key(s) added: 1
drwxr-x--- 5 asha asha 4096 Nov 12 11:02 /home/asha
drwx------ 2 asha asha 4096 Nov 12 11:02 /home/asha/.ssh
-rw------- 1 asha asha   95 Nov 12 11:02 /home/asha/.ssh/authorized_keys
```

The second command logged in **without a password**: the key worked. On Windows use the PowerShell pipeline from the lab README. Repeat for rocky1.

### 7.4 Harden ubu1 with a drop-in, validate, reload, test

```bash
# ubu1 (session kept open)
id asha                                  # must include ops
ls /etc/ssh/sshd_config.d/
sudo install -m 644 ~/c02-labs/LAB19_Key_Only_SSH_Between_Host_And_Servers/files/10-c02-hardening.conf /etc/ssh/sshd_config.d/
sudo sshd -t && echo "syntax OK"
sudo sshd -T -C user=asha,host=x,addr=192.168.56.1 | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowgroups) '
sudo systemctl reload ssh
```

```text
uid=1001(asha) gid=1001(asha) groups=1001(asha),1003(ops)
50-cloud-init.conf
syntax OK
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
allowgroups ops
```

From the host, in a **new** terminal:

```bash
ssh -i ~/.ssh/id_ed25519_c02 asha@192.168.56.11 true && echo "key login OK"
ssh -o PubkeyAuthentication=no asha@192.168.56.11
ssh root@192.168.56.11
```

```text
key login OK
asha@192.168.56.11: Permission denied (publickey).
root@192.168.56.11: Permission denied (publickey).
```

The bracket lists the methods the server still offers: only `publickey`. Even if `50-cloud-init.conf` said `PasswordAuthentication yes`, our `10-` file was read first. On **rocky1** the steps are the same with `sudo systemctl reload sshd`; check for `01-permitrootlogin.conf` in the directory first (section 4.5).

The server's log shows refused attempts: `journalctl -u ssh -n 20` (Ubuntu) or `journalctl -u sshd -n 20` (Rocky), with lines such as `User tom from 192.168.56.1 not allowed because none of user's groups are listed in AllowGroups`.

### 7.5 Client config, ProxyJump, copying and a forward

Put the two `Host` blocks from section 4.8 into `~/.ssh/config` (the lab has them in `files/ssh_config.example`), then:

```bash
# host
ssh ubu1 hostname
ssh rocky1 hostname                       # via ubu1
ssh -v rocky1 true 2>&1 | grep -i 'jump\|Authenticated'
scp ./notes.txt ubu1:/tmp/
rsync -avz --dry-run ./scripts/ ubu1:~/scripts/
ssh -N -L 8080:192.168.56.11:3000 ubu1 &  # -N: no remote command, just the forward
curl -s http://127.0.0.1:8080/healthz; kill %1
```

```text
ubu1
rocky1
debug1: Setting implicit ProxyCommand from ProxyJump: ssh -v -W '[192.168.56.12]:22' ubu1
Authenticated to 192.168.56.12 (via proxy) using "publickey".
sending incremental file list
...
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2650, "cached_renders": 4}
```

`-W` in the debug line is how ProxyJump works: the first SSH session to ubu1 carries a raw connection to rocky1:22, and a second SSH session runs through it.

### 7.6 Change the port on Ubuntu 24.04 (demonstration only; revert afterwards)

```bash
# ubu1
echo 'Port 2222' | sudo tee /etc/ssh/sshd_config.d/20-port.conf
sudo sshd -t
sudo systemctl daemon-reload && sudo systemctl restart ssh.socket
ss -ltn | grep -E ':(22|2222) '
sudo rm /etc/ssh/sshd_config.d/20-port.conf && sudo systemctl daemon-reload && sudo systemctl restart ssh.socket
```

With `Port 2222` set, `ss` shows only `:2222`; after removing the file, port 22 is back. If you skip `daemon-reload`, the socket keeps listening on 22.

## 8. Hands-on lab

The full lab is in [`../labs/LAB19_Key_Only_SSH_Between_Host_And_Servers/README.md`](../labs/LAB19_Key_Only_SSH_Between_Host_And_Servers/README.md). Summary:

- **Objective:** create keys on the host, install them on ubu1 and rocky1, add an `~/.ssh/config` with aliases and `ProxyJump` through ubu1, then harden both sshd configurations with drop-ins so that only `ops` can log in, and only with keys.
- **Environment and cost:** host plus both VMs; free; about 60 minutes. A rehearsal mode runs a second, lab-only sshd on `127.0.0.1:2222` (what CI runs), never touching the real sshd.
- **Validation:** `check.sh` on each VM confirms `sshd -t`, the effective `permitrootlogin no`, `passwordauthentication no`, `kbdinteractiveauthentication no` and `allowgroups ops`, that the server offers only `publickey`, and a correct `authorized_keys`. In rehearsal mode it also proves that an ops key logs in, a non-ops key is refused, and the ProxyJump alias works.

**Browser practice:** this lesson's page offers two connected in-browser VMs where you can create keys, install them and harden sshd end to end.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Still asked for a password | `authorized_keys` ignored (modes, owner, wrong user, wrong file), or the client offers a different key | `ssh -v` shows which keys are offered; check modes; `IdentitiesOnly yes` |
| `Too many authentication failures` | The agent offers many keys before the right one | `IdentitiesOnly yes` with `IdentityFile` |
| Locked out after reload | Not in `AllowGroups`, keys not installed, or a typo | Use the open session/console; `sshd -t`; next time follow section 4.6 |
| Setting "ignored" | An earlier drop-in set it first | `sudo sshd -T`; rename your drop-in to sort earlier |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Rebuilt server or interception | Verify on the console, then `ssh-keygen -R HOST` |
| `Bad owner or permissions on ~/.ssh/config` | Config writable by others | `chmod 600 ~/.ssh/config` |
| rocky1 refuses a correct key | SELinux labels | `restorecon -Rv ~/.ssh` |
| Ubuntu port change ignored | `ssh.socket` | `daemon-reload` and `restart ssh.socket` |
| `UNPROTECTED PRIVATE KEY FILE!` | Private key readable by others | `chmod 600 ~/.ssh/id_*` (on Windows, remove inherited permissions on the file) |

**Security mistakes:** private keys without passphrases on laptops; copying the same private key to many machines; agent forwarding to untrusted servers; leaving `PermitRootLogin yes` "for emergencies" (use the console instead); sharing one account between several admins (no attribution).

## 10. Best practices

- **One key pair per person per device**, Ed25519, with a passphrase and an agent; revoke by deleting the line from `authorized_keys` when a device is lost.
- **Keys only, no root, allowed groups,** set in a low-numbered drop-in and verified with `sshd -T`.
- **Change safely:** open session, `sshd -t`, reload, test in a new session; on Ubuntu remember `ssh.socket` for port changes.
- **Verify host keys** on first contact through a trusted channel; treat a changed key as an incident until explained.
- **Use `~/.ssh/config`** and `ProxyJump` instead of long command lines and agent forwarding.
- **Manage `authorized_keys` and sshd configuration with code** at scale (C14), and audit who has access regularly (C02-L21, C21).

## 11. Knowledge check

1. **(Multiple choice)** Which file on the server lists the public keys allowed to log in as `asha`?
   a) `/etc/ssh/ssh_host_ed25519_key.pub` b) `~asha/.ssh/known_hosts` c) `~asha/.ssh/authorized_keys` d) `/etc/ssh/sshd_config`
2. **(Conceptual)** What does the `REMOTE HOST IDENTIFICATION HAS CHANGED` warning protect against, and what should you do when you see it?
3. **(Scenario)** You add `PasswordAuthentication no` at the end of `/etc/ssh/sshd_config`, reload, and password logins still work. Explain why and how to prove and fix it.
4. **(Practical)** Write the commands to validate an sshd change, show the effective root and password settings for user `asha`, and apply it on Ubuntu 24.04 and on Rocky 9.
5. **(Command output)** `ssh -o PubkeyAuthentication=no asha@ubu1` prints `Permission denied (publickey,password)`. What does that tell you?
6. **(Scenario)** On Ubuntu 24.04 you set `Port 2222` in a drop-in, ran `sshd -t` and `systemctl restart ssh`, but `ss -ltn` still shows only port 22. Why, and what is the fix?
7. **(Practical)** Write an `~/.ssh/config` entry `db1` for `10.0.5.20`, user `ops1`, key `~/.ssh/id_ed25519_work`, reached through the jump host `bastion`.
8. **(Conceptual)** Why is `PermitRootLogin no` better than leaving the default `prohibit-password`, even though the default already blocks root passwords?

Answers with explanations: [`../exercises/L19_answers.md`](../exercises/L19_answers.md)

## 12. Practical assignment

**An access policy and its proof.**

1. Write a short **SSH access policy** for the Brewbase lab (half a page): who may log in to which server (groups), how (keys only, passphrase required), how keys are added and removed, how host keys are verified, and how sshd changes are made safely.
2. Implement it on ubu1 and rocky1: the C02-LAB19 baseline plus a second ops user (`ravi`) with his own key, and a `Match` block that allows only the `ops` group to use TCP forwarding (`AllowTcpForwarding no` globally, `yes` inside `Match Group ops`).
3. **Prove** each rule with a command and its output: ravi's key works, tom's key is refused, password and root are refused, `sshd -T -C user=tom,...` shows `allowtcpforwarding no` and `user=asha,...` shows `yes`.
4. **Revoke** ravi's access (as if his laptop was lost) without affecting asha, and prove it.

**Acceptance criteria:** the policy matches the configuration; all proofs are real outputs; `sshd -t` passes on both VMs; `check.sh` passes on both; revocation removes exactly one key line.

Hints (open only after a real attempt): [`../exercises/L19_hints.md`](../exercises/L19_hints.md) · Reference solution (open last): [`../exercises/L19_solution.md`](../exercises/L19_solution.md)

## 13. Lesson summary

- SSH keys replace passwords: `ssh-keygen -t ed25519` with a passphrase, `ssh-agent`/`ssh-add`, public key into `~/.ssh/authorized_keys` (`ssh-copy-id` or a pipeline), with `~/.ssh` 700 and `authorized_keys` 600.
- **Host keys** prove the server's identity; verify fingerprints on first contact; a changed key may mean a man-in-the-middle.
- Harden with a **drop-in** in `/etc/ssh/sshd_config.d/`: `PermitRootLogin no`, `PasswordAuthentication no`, `KbdInteractiveAuthentication no`, `AllowGroups ops`. sshd uses the **first** value it reads.
- Change safely: open session, `sshd -t`, `sshd -T -C ...`, reload (`ssh` on Ubuntu, `sshd` on Rocky), test in a new session.
- Ubuntu 24.04 uses **`ssh.socket`**: port changes need `daemon-reload` and `restart ssh.socket`; Rocky needs SELinux `semanage port` for a new port.
- `~/.ssh/config` (Host, HostName, User, IdentityFile, ProxyJump), `scp`/`sftp`/`rsync -avz` and `ssh -L` cover daily remote work; protocol depth is in C04-L16.

## 14. Further learning

Optional. This lesson is complete without these.

- [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys) (DigitalOcean Community): a practical reference for client options, keys and tunnels.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the OpenSSH server pages, including socket activation on current releases.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Securing networks" for RHEL 9 covers OpenSSH configuration as used on Rocky Linux 9.
