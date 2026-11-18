---
id: C04-L16
title: "SSH as a secure transport, tunnel and jump host"
course: C04
module: C04-M5
type: hands-on
level: intermediate
duration: 90
lab_id: C04-LAB16
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# SSH as a secure transport, tunnel and jump host

## 1. Lesson introduction

It is 2:00 AM and the Brewbase orders-api is throwing 500 errors in production. The on-call engineer needs to SSH into the application server, but that server sits in a private subnet with no public IP address. The only way in is through a bastion host — a single locked-down machine that faces the internet. The engineer's laptop is at home. How does she get to a machine she cannot reach directly?

The answer is SSH's jump-host feature, and it is one of the most useful things any engineer can know. But before you can use SSH intelligently you need to understand what it is actually doing: encrypting a channel, verifying you are talking to the right server, and authenticating who you are — without sending your password over the wire.

SSH (Secure Shell) replaced insecure predecessors like Telnet and rsh in the late 1990s. Today it is the universal remote-access tool for servers, network devices and cloud VMs. Beyond opening a shell, SSH can:

- **forward ports** (tunnel any TCP service through the encrypted channel),
- **copy files securely** (`scp`, `rsync -e ssh`, `sftp`),
- **proxy connections** through intermediate hosts (jump hosts / bastions),
- and serve as the transport for tools like Ansible and Git over SSH.

This lesson teaches you how SSH works, how to configure key-based authentication, how to set up local and remote port forwards, and how to chain through a jump host.

## 2. Prerequisites

- **C04-L11 TCP and UDP:** you need to understand TCP connections and ports.
- **C04-L15 TLS, certificates and HTTPS:** asymmetric cryptography, digital signatures and key exchange — SSH uses similar ideas.
- Your lab VM `ubu1` (Ubuntu Server 24.04) from C04-L02 with internet access.
- A second VM or the ability to SSH localhost-to-localhost.

**Self-check:**
1. What is the difference between a public key and a private key?
2. What TCP port does SSH use by default?
3. Why is password authentication over an unencrypted connection dangerous?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the SSH handshake: host key verification, key exchange and user authentication.
2. **Generate** an Ed25519 key pair and configure key-based authentication.
3. **Establish** local and remote port forwards to tunnel TCP services through SSH.
4. **Configure** a jump host in `~/.ssh/config` and connect through it with a single command.
5. **Diagnose** common SSH errors: host key changed, permission denied, connection refused.

## 4. Conceptual explanation

### 4.1 What SSH does in one sentence

SSH opens an encrypted, authenticated TCP channel between two machines. Everything else — shell sessions, file transfers, port forwards, Git — rides on top of that channel.

### 4.2 The SSH handshake

When you type `ssh user@server`, three things happen in order:

**Step 1 — Server authentication (host key verification)**

The server presents its public host key. Your SSH client checks this against `~/.ssh/known_hosts`. If the key is new, you are asked to trust it. If the key has *changed* since your last visit, SSH refuses and prints a scary warning (see section 9). This protects you against connecting to an impostor.

**Step 2 — Encrypted channel establishment**

Both sides run a Diffie-Hellman or ECDH key exchange to agree on a shared session key without ever sending it over the network. After this point every byte is encrypted.

**Step 3 — User authentication**

Inside the encrypted channel, you prove who you are. SSH supports:
- **Public-key authentication** (the default for automated and professional use): the server checks that you possess the private key matching a public key in `~/.ssh/authorized_keys`.
- **Password authentication**: you send a password inside the encrypted channel. This works, but is slower and vulnerable if the password is weak.
- **Certificate authentication**: a central CA signs your key; every server trusts the CA. Used in large organisations.

### 4.3 Key-based authentication in detail

A key pair has two halves:

| File | Lives on | Never leaves |
|------|----------|--------------|
| `~/.ssh/id_ed25519` (private key) | Your laptop | Your laptop |
| `~/.ssh/id_ed25519.pub` (public key) | Your laptop | Can be shared freely |
| `~/.ssh/authorized_keys` on the server | The server | The server |

When you try to connect, SSH uses your private key to sign a challenge sent by the server. The server verifies the signature using the public key in `authorized_keys`. Your private key never leaves your machine.

**Key terms:**

| Term | Meaning |
|------|---------|
| **Host key** | The server's key pair, stored in `/etc/ssh/`. Proves the server is who it says it is. |
| **Known hosts** | Your local record of trusted host keys: `~/.ssh/known_hosts` |
| **Authorized keys** | File on the server listing who may log in: `~/.ssh/authorized_keys` |
| **Ed25519** | Elliptic-curve algorithm; the preferred key type as of 2024. Faster and shorter than RSA. |
| **Port forward** | Mapping a local or remote port through the SSH tunnel to another host/port |
| **Jump host / bastion** | An SSH server used as a relay to reach private hosts |
| **ProxyJump** | The modern SSH option (`-J`) that chains connections through one or more jump hosts |

### 4.4 Port forwarding

SSH can tunnel any TCP traffic through its encrypted channel. There are two directions:

**Local port forwarding (`-L`):**
You open a local port; traffic sent to it is forwarded through the SSH server to a destination.

```
ssh -L local_port:remote_host:remote_port user@ssh_server
```

Example: access the Brewbase PostgreSQL database (which listens on port 5432 on the private network host `db.brewbase.internal`) from your laptop via a jump host:

```bash
ssh -L 5433:db.brewbase.internal:5432 jump.brewbase.com
# Now on your laptop:
psql -h localhost -p 5433 -U brewbase
```

**Remote port forwarding (`-R`):**
You ask the SSH server to open a port; traffic sent to that port is forwarded back to a destination reachable from your machine.

```
ssh -R remote_port:local_host:local_port user@ssh_server
```

Example: expose a development server running on your laptop to the SSH server:
```bash
ssh -R 8080:localhost:3000 dev-server.brewbase.com
```

### 4.5 Jump hosts and ProxyJump

A jump host (also called a bastion host) is an SSH server that sits at the network boundary. Private servers only accept connections from the jump host's IP; your laptop connects to the jump host, which then opens a second SSH connection to the target.

The modern way is `ProxyJump` (`-J` flag):
```bash
ssh -J bastion.brewbase.com app-server-01.internal
```

SSH opens an encrypted connection to `bastion.brewbase.com`, then tunnels a second SSH connection through it to `app-server-01.internal`. The bastion never sees your private key (it is not needed there) and never decrypts the second connection.

You can stack multiple jumps:
```bash
ssh -J bastion,mid-host final-destination
```

## 5. Architecture and working principles

```mermaid
%% C04-D18 Bastion host with local port forward
flowchart TD
    subgraph KX["Key Exchange and Authentication"]
        C1([Client]) -->|"1 TCP SYN → port 22"| S1([Server])
        S1 -->|"2 Server sends public host key"| C1
        C1 -->|"3 Client verifies host key (known_hosts)"| C1
        C1 -->|"4 DH / ECDH key agreement"| S1
        S1 -->|"5 Both sides derive session key"| S1
        C1 -->|"6 Client authenticates (key or password)"| S1
        S1 -->|"7 Encrypted shell or command channel"| C1
    end

    subgraph TUN["Local Port Forwarding (Tunnel)"]
        DEV([Developer laptop\nlocalhost:5433]) -->|"ssh -L 5433:db:5432 jump"| JUMP([Jump host])
        JUMP -->|"forwards to"| DB([PostgreSQL\ndb:5432])
        DEV -->|"psql -h localhost -p 5433"| DEV
    end

    subgraph JUMP_CHAIN["Jump Host / ProxyJump Chain"]
        WS([Workstation]) -->|"ssh -J bastion app-server"| BAS([Bastion host\npublic IP])
        BAS -->|"SSH relay (ProxyJump)"| APP([app-server\nprivate 10.0.1.10])
    end
```

*Figure C04-D18: Left: the SSH handshake — the client verifies the server's host key, both sides run a key exchange, then the user authenticates. Centre: a local port forward tunnelling a database port. Right: a ProxyJump chain through a bastion host to a private server.*

**Flow explanation:**
1. Client opens TCP to port 22. Server sends its host key.
2. Client checks the key against `known_hosts`. First connection: you must decide whether to trust it. Subsequent connections: SSH fails if the key has changed.
3. DH/ECDH key exchange produces a shared session key known to neither side before this connection. All subsequent bytes are encrypted with this key.
4. Inside the encrypted channel, the user authenticates. With key-based auth, the server sends a challenge signed by the private key; the server verifies using `authorized_keys`.
5. The encrypted channel is now open. For port forwarding, the SSH client binds a local port and forwards TCP streams through the channel to the destination.

## 6. Real-world engineering examples

**Scenario 1 — Emergency access through a bastion:**
The Brewbase orders-api service on `app-01.internal` is unreachable. The only public host is `bastion.brewbase.com`. An engineer runs:

```bash
ssh -J bastion.brewbase.com ec2-user@app-01.internal
```

She is now on `app-01.internal`. She checks `journalctl -u orders-api` and finds a segfault. The jump happens transparently — her credentials never touch the bastion.

**Scenario 2 — Tunnel a database for local debugging:**
The Brewbase PostgreSQL instance (`db.brewbase.internal:5432`) is not reachable from the internet. A developer needs to run a migration from his laptop. He opens a tunnel:

```bash
ssh -NL 5433:db.brewbase.internal:5432 bastion.brewbase.com
```

(`-N` means "do not open a shell, just forward".) He then connects his migration tool to `localhost:5433`. The connection travels encrypted through the bastion to the database.

**Scenario 3 — Automation and deployment pipelines:**
Ansible connects to servers over SSH. CI/CD systems deploy to staging servers using SSH keys stored as pipeline secrets. Git over SSH (`git clone git@github.com:...`) uses key authentication.

## 7. Technical demonstration

### 7.1 Generate an Ed25519 key pair

```bash
ssh-keygen -t ed25519 -C "brewbase-lab"
```

Expected output:
```text
Generating public/private ed25519 key pair.
Enter file in which to save the key (/home/user/.ssh/id_ed25519): 
Enter passphrase (empty for no passphrase): 
Enter same passphrase again: 
Your identification has been saved in /home/user/.ssh/id_ed25519
Your public key has been saved in /home/user/.ssh/id_ed25519.pub
The key fingerprint is:
SHA256:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx brewbase-lab
```

Always set a passphrase in production. For lab use, an empty passphrase is acceptable to avoid typing it repeatedly.

### 7.2 Copy the public key to the server

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@server
```

This appends your public key to `~/.ssh/authorized_keys` on the server.

Manual alternative:
```bash
cat ~/.ssh/id_ed25519.pub | ssh user@server 'mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys'
```

### 7.3 Test the connection

```bash
ssh -v user@server
```

The `-v` flag shows the negotiation. Look for:
```text
debug1: Authentications that can continue: publickey,password
debug1: Trying private key: /home/user/.ssh/id_ed25519
debug1: Authentication succeeded (publickey).
```

### 7.4 Set up a jump-host config entry

Rather than typing flags every time, put the configuration in `~/.ssh/config`:

```text
Host bastion
    HostName bastion.brewbase.com
    User ec2-user
    IdentityFile ~/.ssh/id_ed25519

Host app-01
    HostName app-01.internal
    User ec2-user
    ProxyJump bastion
    IdentityFile ~/.ssh/id_ed25519
```

Now `ssh app-01` connects through the bastion automatically.

### 7.5 Open a background tunnel

```bash
ssh -NfL 5433:db.brewbase.internal:5432 bastion
```

`-N` = no shell. `-f` = go to background. The tunnel stays open until you kill it (`kill $(pgrep -f 'ssh -NfL')`).

## 8. Hands-on lab

**Lab C04-LAB16 — SSH keys, tunnels and jump hosts**

See `labs/LAB16_SSH_Keys_Tunnels_And_Jump_Hosts/README.md` for the full lab guide.

**Summary of tasks:**
1. Generate an Ed25519 key pair and copy it to `ubu1`.
2. Verify key-based authentication works; disable password authentication in `sshd_config`.
3. Set up a second user account on `ubu1` to simulate a jump-host scenario.
4. Configure `~/.ssh/config` with a ProxyJump entry.
5. Open a local port forward to `ubu1`'s web port and verify it with `curl`.
6. Capture the SSH handshake with `tcpdump` and confirm the payload is encrypted.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Permission denied (publickey)` | Public key not in `authorized_keys`, wrong key, or bad file permissions | Check `~/.ssh/authorized_keys` on the server exists and has mode `600`. Check the correct key was copied. Use `ssh -v` to see which key is being tried. |
| `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` | The server's host key changed (new VM, reinstall, or MITM) | Verify out-of-band that the server changed. Remove the old entry with `ssh-keygen -R hostname`. |
| `Connection refused` | sshd is not running or the firewall blocks port 22 | Check `systemctl status ssh` on the server. Check firewall rules. |
| `Could not resolve hostname` | DNS failure | Check `resolv.conf` and connectivity. |
| `Bad permissions` on private key | Private key file is group- or world-readable | `chmod 600 ~/.ssh/id_ed25519` |
| `Host key verification failed` | `known_hosts` has the old key and `StrictHostKeyChecking` is not disabled | Update `known_hosts` after verifying the new key. |
| Port forward connects but target refuses | The destination host/port is wrong, or the target service is not listening | Check the destination with `ss -tlnp` on the SSH server. |

**SSH debugging sequence:**
1. `ssh -v` (verbose) — shows every step of the handshake.
2. `ssh -vv` or `-vvv` for more detail.
3. On the server: `journalctl -u ssh` or `/var/log/auth.log` for authentication failures.
4. `sshd -T` — prints the effective sshd configuration.

## 10. Best practices

1. **Use Ed25519 keys.** RSA 2048 is still acceptable; RSA 1024 is broken. Ed25519 is faster and shorter.
2. **Set a passphrase on private keys.** Use `ssh-agent` to avoid typing it repeatedly.
3. **Disable root login and password authentication on production servers.** In `/etc/ssh/sshd_config`: `PermitRootLogin no`, `PasswordAuthentication no`.
4. **Keep `known_hosts` up to date.** Use `ssh-keyscan` in automation to pre-populate it.
5. **Rotate keys.** When an employee leaves, remove their public key from `authorized_keys`.
6. **Restrict bastion access.** The bastion should only forward SSH, have minimal packages, and log every connection.
7. **Use `~/.ssh/config`.** Hard-coded IPs and flags in scripts are fragile. Config entries are portable and readable.
8. **Never put private keys in version control or container images.**
9. **Monitor SSH logins.** `fail2ban` or similar tools block brute-force password attempts; even with key-only auth, log anomalous logins.
10. **Use certificate-based SSH at scale.** When you have more than a handful of servers, signing user keys with a central CA is more manageable than distributing `authorized_keys` files.

## 11. Knowledge check

1. During the SSH handshake, in what step does the *client* verify the *server's* identity?
   - a) After the user types their password
   - b) During ECDH key exchange
   - c) *When the server presents its host key and the client checks `known_hosts`*
   - d) When the server sends its banner

2. Where does the server store the public keys of users allowed to log in?
   - a) `/etc/ssh/ssh_host_ed25519_key.pub`
   - b) *`~/.ssh/authorized_keys` in the user's home directory*
   - c) `~/.ssh/known_hosts`
   - d) `/etc/ssh/sshd_config`

3. You run `ssh -L 8080:api.internal:80 jump.example.com`. What happens?
   - a) The jump host's port 80 is forwarded to your laptop's port 8080
   - b) *Your laptop's port 8080 is forwarded through the SSH connection to `api.internal:80`*
   - c) Your laptop's port 80 is exposed as port 8080 on the jump host
   - d) Nothing — `-L` is for remote forwarding

4. What is the purpose of the `-N` flag in `ssh -NL 5433:db:5432 jump`?
   - a) Do not check the host key
   - b) *Do not open a remote shell — only set up the port forward*
   - c) Run SSH in the background
   - d) Use a non-default port

5. You try to SSH to a server and get "WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!". What is the FIRST thing you should do?
   - a) Run `ssh-keygen -R hostname` to clear the warning and proceed
   - b) *Verify out-of-band (ask a colleague, check your cloud console) whether the server's key legitimately changed*
   - c) Add `StrictHostKeyChecking no` to your config
   - d) Regenerate your own key pair

6. What does `ProxyJump bastion` in `~/.ssh/config` do?
   - a) Routes all internet traffic through the bastion
   - b) Uses the bastion as a DNS resolver
   - c) *Tells SSH to open a connection to the target host through the bastion as a relay*
   - d) Copies your key pair to the bastion

7. The file permissions on `~/.ssh/id_ed25519` are `644`. What will happen when you try to use it?
   - a) Nothing — SSH ignores file permissions
   - b) SSH will ask for a passphrase even if none was set
   - c) *SSH will refuse to use the key and print "bad permissions"*
   - d) SSH will silently fall back to password authentication

8. Which command non-interactively copies your public key to a remote server?
   - a) `ssh-keygen --install user@server`
   - b) `scp ~/.ssh/id_ed25519 user@server:~/.ssh/`
   - c) *`ssh-copy-id -i ~/.ssh/id_ed25519.pub user@server`*
   - d) `ssh --auth-install user@server`

## 12. Practical assignment

**Task:** Secure the Brewbase orders-api server.

You have a VM `ubu1` representing the orders-api server. Complete the following:

1. Create a new user `deploy` on `ubu1`.
2. Generate a new Ed25519 key pair named `deploy_key` on your host.
3. Install the public key into `deploy`'s `authorized_keys` on `ubu1`.
4. Disable password authentication for the `deploy` user in `sshd_config`.
5. Configure `~/.ssh/config` on your host so `ssh ubu1-deploy` connects as `deploy` using `deploy_key`.
6. Open a local port forward: local port `9000` forwarded to `ubu1`'s port `22` via the SSH connection. Verify the forward works by SSHing to `localhost:9000`.
7. Document the commands you ran and explain what each line does.

**Acceptance criteria:**
- `ssh ubu1-deploy` connects without prompting for a password.
- `ssh -NfL 9000:localhost:22 ubu1-deploy` succeeds and `ssh -p 9000 deploy@localhost` opens a session.
- Attempting `ssh -o PubkeyAuthentication=no deploy@ubu1` is refused with "Permission denied".

## 13. Lesson summary

SSH is the universal tool for secure remote access to servers. Its design combines:
- **Host key verification** to ensure you are connecting to the right server.
- **ECDH key exchange** to establish an encrypted session key without transmitting it.
- **Public-key authentication** to prove your identity without sending a password.

Beyond opening shells, SSH's port-forwarding capabilities make it a general-purpose encrypted tunnel for any TCP service. Local forwarding (`-L`) brings remote services to your machine; remote forwarding (`-R`) exposes local services on the server. ProxyJump (`-J`) chains connections through intermediate hosts, making it possible to reach servers in private networks through a single locked-down bastion.

Good SSH hygiene — Ed25519 keys with passphrases, password auth disabled, `known_hosts` maintained, and config entries rather than raw flags — transforms SSH from a login tool into a reliable foundation for automation and secure access.

## 14. Further learning

- **OpenSSH manual pages:** `man ssh`, `man ssh_config`, `man sshd_config` — the definitive reference for every option.
- **SSH, The Secure Shell: The Definitive Guide** (Barrett, Silverman & Byrnes, O'Reilly) — comprehensive coverage of all SSH features.
- **Mozilla SSH guidelines:** `infosec.mozilla.org/guidelines/openssh` — recommended configurations for modern OpenSSH deployments.
- **Tailscale blog — SSH over Tailscale:** an example of how modern zero-trust tools build on SSH concepts while removing the need for a traditional bastion host.
