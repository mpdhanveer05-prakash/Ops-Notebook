# LAB16 — SSH Keys, Tunnels and Jump Hosts

**Course:** C04 Networking  
**Lesson:** C04-L16  
**Duration:** 60 minutes  
**Platform:** Ubuntu 24.04 Server VM (`ubu1`)

## Learning objectives

By the end of this lab you will have:
- Generated an Ed25519 SSH key pair and installed it on a server.
- Disabled password authentication and confirmed only key-based login works.
- Set up `~/.ssh/config` with named host entries.
- Opened a local port forward and verified it with `curl` or `ssh`.
- Captured the encrypted SSH traffic with `tcpdump` to confirm the payload is unreadable.

## Prerequisites

- `ubu1` VM from C04-L02 is running and accessible.
- You can SSH to `ubu1` with a password right now.
- `tcpdump` is installed on `ubu1`: `sudo apt-get install -y tcpdump`.

## Tasks

### Task 1 — Generate an Ed25519 key pair

On your **host machine** (your laptop or the machine you use to SSH from):

```bash
ssh-keygen -t ed25519 -f ~/.ssh/brewbase_lab -C "brewbase-lab-$(date +%Y%m%d)"
```

Examine the two files created:
- `~/.ssh/brewbase_lab` — private key (never share this)
- `~/.ssh/brewbase_lab.pub` — public key (safe to share)

```bash
cat ~/.ssh/brewbase_lab.pub
```

Note the format: `ssh-ed25519 <base64-data> <comment>`.

### Task 2 — Install the public key on ubu1

```bash
ssh-copy-id -i ~/.ssh/brewbase_lab.pub <your-user>@<ubu1-ip>
```

Enter your password when prompted. After this, the public key is in `~/.ssh/authorized_keys` on `ubu1`.

Verify:
```bash
ssh -i ~/.ssh/brewbase_lab <your-user>@<ubu1-ip> cat ~/.ssh/authorized_keys
```

You should see your key printed.

### Task 3 — Configure ~/.ssh/config

On your host, create or edit `~/.ssh/config`:

```
Host ubu1
    HostName <ubu1-ip>
    User <your-user>
    IdentityFile ~/.ssh/brewbase_lab
```

Set correct permissions:
```bash
chmod 600 ~/.ssh/config
```

Test:
```bash
ssh ubu1
```

You should connect without typing a password or specifying a key.

### Task 4 — Disable password authentication on ubu1

SSH into `ubu1` and edit the daemon config:

```bash
sudo nano /etc/ssh/sshd_config
```

Find and change (or add):
```
PasswordAuthentication no
```

Restart the daemon:
```bash
sudo systemctl restart ssh
```

**Verify** password auth is blocked from your host:
```bash
ssh -o PubkeyAuthentication=no -o PasswordAuthentication=yes <your-user>@<ubu1-ip>
```

Expected output: `Permission denied (publickey).`

### Task 5 — Local port forward

`ubu1` has SSHD listening on port 22. We will forward a local port to it to simulate tunnelling to a hidden service.

On your host:
```bash
ssh -NfL 9922:localhost:22 ubu1
```

Now connect through the tunnel:
```bash
ssh -p 9922 <your-user>@localhost
```

You are now connected to `ubu1` via the tunnel. The traffic flows: your machine → SSH tunnel to ubu1 → localhost:22 on ubu1.

### Task 6 — Capture SSH traffic (optional)

On `ubu1`, start a capture before making a new connection:

```bash
sudo tcpdump -i any -w /tmp/ssh-capture.pcap port 22 &
```

From your host, make a new SSH connection:
```bash
ssh ubu1 echo "test"
```

Stop the capture:
```bash
sudo pkill tcpdump
```

Examine the capture:
```bash
sudo tcpdump -r /tmp/ssh-capture.pcap -A | head -40
```

Observe: the first few packets show the protocol banner (`SSH-2.0-OpenSSH...`) in cleartext. After the key exchange, all data is binary gibberish — the payload is encrypted.

## Verification checklist

- [ ] `ssh ubu1` connects without a password prompt
- [ ] `ssh -o PubkeyAuthentication=no <user>@<ubu1-ip>` returns `Permission denied`
- [ ] `ssh -p 9922 <user>@localhost` connects successfully
- [ ] `~/.ssh/authorized_keys` on `ubu1` contains your Ed25519 public key
- [ ] `~/.ssh/config` has a Host entry for `ubu1`

## Cleanup

To re-enable password authentication (for future lessons that may need it):

```bash
sudo sed -i 's/^PasswordAuthentication no/PasswordAuthentication yes/' /etc/ssh/sshd_config
sudo systemctl restart ssh
```

Kill the background tunnel:
```bash
pkill -f 'ssh -NfL 9922'
```
