# C02-LAB19 Key-only SSH between host and servers

> Lesson: [C02-L19 SSH - keys, configuration and secure remote access](../../lessons/L19_SSH_Keys_Configuration_And_Secure_Remote_Access.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft

## Objective

Create an Ed25519 key pair on your host, install it on ubu1 and rocky1, add an `~/.ssh/config` with aliases and `ProxyJump` through ubu1, then harden both sshd configurations with drop-ins so that only the `ops` group can log in, and only with keys. Success: `check.sh` on each VM confirms password and root logins are refused and `sshd -t` passes, and your host logs in to both with its key.

## Environment and cost

Your host's terminal (Windows Terminal/PowerShell, macOS Terminal or Linux; OpenSSH client built in), ubu1 and rocky1 with static host-only addresses from C02-LAB18 (`192.168.56.11`, `.12`). Free. Snapshot both VMs (`before-lab19`). **Keep one SSH session (or the console) open on each VM while you change sshd**; test the new configuration in a second session.

The ops accounts are those of C02-LAB07 (`asha` and `ravi` in group `ops`; `tom` is not). Use your own admin user too if it is in `ops`; if your admin user is not in `ops`, add it (`sudo usermod -aG ops YOU`) **before** applying `AllowGroups ops`, or you lock yourself out.

**Rehearsal mode (also CI):** `bash setup.sh` on ubu1 starts a second, lab-only sshd on `127.0.0.1:2222` with a weak configuration; `bash solution.sh` shows the whole procedure against it. The real sshd on port 22 is never touched.

## Prerequisites

- C02-L19 sections 4 and 7; C02-L06 (users, groups, sudo), C02-L18 (addresses and names).

## Tools and versions

| Tool | Written against | Notes |
|---|---|---|
| OpenSSH on ubu1 | 9.6p1 (Ubuntu 24.04), socket-activated `ssh.socket` | service name `ssh` |
| OpenSSH on rocky1 | 8.7p1 (Rocky 9) | service name `sshd`; SELinux |
| Host client | OpenSSH client in Windows 10/11, macOS or Linux | `ssh-copy-id` is not included on Windows (step 3 shows the alternative) |

## What you will build (sketch)

```text
host ~/.ssh/id_ed25519_c02 (+ .pub)        ~/.ssh/config: ubu1, rocky1 (ProxyJump ubu1)
   │ ssh asha@ubu1 ──────────────► ubu1 sshd  ~asha/.ssh/authorized_keys (600)
   │ ssh rocky1  ── via ubu1 ────► rocky1 sshd
both servers: /etc/ssh/sshd_config.d/10-c02-hardening.conf
   PermitRootLogin no · PasswordAuthentication no · KbdInteractiveAuthentication no · AllowGroups ops
```

## Steps

### Step 1: a key pair on the host

```bash
# host (PowerShell, macOS or Linux)
ssh-keygen -t ed25519 -C "asha@c02-host" -f ~/.ssh/id_ed25519_c02
```

Choose a passphrase. On PowerShell `~` works with OpenSSH; the files land in `C:\Users\<you>\.ssh\`.

### Step 2: load it into the agent

```bash
ssh-add ~/.ssh/id_ed25519_c02            # Linux/macOS (start an agent first if needed: eval "$(ssh-agent)")
```

On Windows, enable the agent once from an administrator PowerShell (`Get-Service ssh-agent | Set-Service -StartupType Automatic; Start-Service ssh-agent`), then `ssh-add`.

### Step 3: install the public key on both VMs (password login still allowed at this point)

```bash
ssh-copy-id -i ~/.ssh/id_ed25519_c02.pub asha@192.168.56.11          # Linux/macOS
```

```powershell
# Windows PowerShell (no ssh-copy-id)
Get-Content $env:USERPROFILE\.ssh\id_ed25519_c02.pub | ssh asha@192.168.56.11 "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

Repeat for `192.168.56.12`. Accept each host key only after comparing its fingerprint with the one shown on the VM console (`ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`). On rocky1, if the key is not accepted, run `restorecon -Rv ~/.ssh` there (SELinux labels).

### Step 4: the client config

Copy `files/ssh_config.example` into `~/.ssh/config` on the host and adjust `User`. Then:

```bash
ssh ubu1 hostname
ssh rocky1 hostname          # goes through ubu1 (ProxyJump)
```

### Step 5: harden ubu1, validate, reload, test in a NEW session

```bash
# ubu1 (keep your current session open)
sudo install -m 644 files/10-c02-hardening.conf /etc/ssh/sshd_config.d/10-c02-hardening.conf
sudo sshd -t && echo OK
sudo sshd -T -C user=asha,host=x,addr=192.168.56.1 | grep -E '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowgroups) '
sudo systemctl reload ssh
```

From the host, in a new terminal: `ssh ubu1 true` (works), `ssh -o PubkeyAuthentication=no asha@ubu1` (`Permission denied (publickey)`), `ssh root@ubu1` (refused).

### Step 6: harden rocky1 the same way

Same file, `sudo sshd -t`, then `sudo systemctl reload sshd`. Check `/etc/ssh/sshd_config.d/` for an installer file such as `01-permitrootlogin.conf`: it sorts before `10-` and its value would win; remove its setting or name your file `00-...`, then verify with `sshd -T`.

### Step 7: copy files and a tunnel

```bash
scp ./notes.txt ubu1:/tmp/
rsync -avz ./scripts/ ubu1:~/scripts/        # rsync must be installed on both ends
ssh -L 8080:192.168.56.11:3000 ubu1          # then http://127.0.0.1:8080/healthz on the host
```

### Step 8: check on each VM

```bash
bash check.sh
```

## Validation

On a VM:

```text
(VM mode: checking this machine's sshd, ubu1)
PASS sshd -t accepts the configuration
PASS effective permitrootlogin is no
PASS effective passwordauthentication is no
PASS effective kbdinteractiveauthentication is no
PASS effective allowgroups is ops
PASS server offers only publickey
PASS asha has authorized_keys with mode 600
PASS hardening is in /etc/ssh/sshd_config.d
All checks passed.
```

In rehearsal mode `check.sh` additionally proves that asha's key works, tom's key is refused and the ProxyJump alias works.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Key ignored, password asked | Wrong permissions on `~` , `~/.ssh` or `authorized_keys`; key in the wrong user's file | `chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys`; home not group/world-writable; read `journalctl -u ssh` (Ubuntu) / `-u sshd` (Rocky) |
| `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!` | VM reinstalled (new host key) or a real attack | Verify on the console; then `ssh-keygen -R ubu1` |
| Locked out after reload | Your user is not in `ops`, or no working key | Use the session you kept open or the console; fix and `sshd -t` |
| `sshd -t` error `Bad configuration option` | Typo, or keyword not known to that OpenSSH version | Fix the drop-in; run `sshd -t` again |
| rocky1: key refused with correct modes | SELinux labels on `~/.ssh` | `restorecon -Rv ~/.ssh` |
| Ubuntu: port change in a drop-in has no effect | `ssh.socket` owns the listening port | `sudo systemctl daemon-reload && sudo systemctl restart ssh.socket` (lesson 4.7) |

## Cleanup

Keep the real configuration (C02-LAB20 and C02-SV1 build on it). For rehearsal mode: `bash cleanup.sh` then `bash check.sh --cleaned`.

## Stretch goals

- Restrict asha's key to `from="192.168.56.0/24"` in `authorized_keys` and test from another address.
- Add a `Match Group ops` block that disables `X11Forwarding` only for that group, and confirm with `sshd -T -C`.
- Use `ssh -J ubu1 asha@rocky1` without the config file and compare.
