# C02-LAB20 Locked out of rocky1

> Lesson: [C02-L20 Troubleshooting remote access and connectivity](../../lessons/L20_Troubleshooting_Remote_Access_And_Connectivity.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft (scripts not yet run on the course VMs)

## Objective

Restore key-only SSH from ubu1 to rocky1 **by name** after four faults were applied at once, using the layer method from C02-L20, the client's messages, the server's journal and, only when nothing else works, the hypervisor console. Nothing may be weakened on the way: passwords stay off, the firewall stays on, SELinux stays enforcing. Finish with an incident note and one new prevention step in your runbook.

The lab has two parts:

- **Part A, rehearsal on ubu1 (scripted).** A practice SSH server, `rocky1-lab`, runs on ubu1 itself and is broken with the same four kinds of fault. You practise the method where a mistake costs nothing. This part is also what the project's automated tests run.
- **Part B, the real lockout.** rocky1's real sshd, firewalld and your home directory are broken, plus ubu1's `/etc/hosts`. You fix them from ubu1, using rocky1's console only when you must.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) and rocky1 (Rocky Linux 9) from C02-L02, with static host-only addresses and `/etc/hosts` entries (C02-L18) and key-only SSH for your ops account (C02-LAB19). Free. Both VMs must be running for Part B.

**Take a snapshot of both VMs first** (for example `before-lab20`). Do **not** restore it to "fix" the lab: restoring is not fixing. It is there in case something unrelated goes wrong.

## Prerequisites

- C02-L20 read, especially sections 4.2 (messages), 4.4 (server journal), 4.9 (console) and 7.
- Your ops account (shown as `asha`) can log in to rocky1's **console** with its password. Try it now, before you break anything.
- The course `labs` folder is on ubu1 (for example `~/c02-labs`), and `files/break_rocky1.sh` is copied to rocky1 (`scp -r ~/c02-labs/LAB20_Locked_Out_Of_Rocky1/files rocky1:lab20-files` while SSH still works).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS (ubu1) | OpenSSH 9.6p1, systemd 255, `ssh.socket` activation |
| Rocky Linux | 9.x (rocky1) | OpenSSH 8.7p1, systemd 252, firewalld, SELinux enforcing |
| nftables (`nft`) | From the Ubuntu archive | Part A only; installed by `setup.sh` if missing. Its own table `inet lab20`; nftables theory is C04 |
| ssh, sshd, journalctl, ss, getent, ip, stat | Preinstalled | The evidence tools from C02-L20 |

## What you will build (sketch)

```text
Part A (all on ubu1)                                Part B
 you ── ssh -F ~/lab20/ssh_config rocky1-lab         ubu1 ── ssh rocky1 ─────────────► rocky1
          │ name: /etc/hosts "rocky1-lab"             │ name: /etc/hosts "rocky1"       │ firewalld zone (host-only)
          │ firewall: nft table inet lab20            │                                 │ sshd + drop-ins (sshd_config.d)
          ▼                                           │                                 │ /home/asha, ~/.ssh
   lab20-sshd.service: sshd on 127.0.0.20:2222        └── console window (hypervisor) ──┘ SELinux labels
   /etc/lab20/sshd_config + sshd_config.d/
   user lab20ops, /home/lab20ops/.ssh
```

## Steps

### Part A: rehearsal on ubu1

**Step 1: start a notebook.** Create `~/notes/lab20.txt` with the incident template from C01-L06 and a `Timeline:` section. Write `HH:MM what I ran: what I saw` as you work.

**Step 2: set up and break the practice server.**

```bash
# ubu1 (Ubuntu 24.04)
cd ~/c02-labs/LAB20_Locked_Out_Of_Rocky1
bash setup.sh
```

```text
== 1/6 packages (openssh-server for the sshd binary, nftables for the nft command)
== 2/6 fresh start
== 3/6 account lab20ops and client key in /home/asha/lab20
== 4/6 practice server configuration in /etc/lab20
== 5/6 before the break: key login works
logged in to rocky1-lab as lab20ops
== 6/6 breaking it

=== Ticket OPS-3317 ============================================================
"Nobody can SSH to rocky1-lab since last night's hardening change. We need key
 login back for the lab20ops account - keys only, no shortcuts."
  Try it:  ssh -F ~/lab20/ssh_config rocky1-lab
=================================================================================
```

Why: you saw it working before the break, so you know the target state. `sudo` asks for your password because the script creates a user, a systemd unit and a firewall table.

**Step 3: reproduce and walk the layers.** Use only the ticket and the lesson. The practice server's names, for your evidence commands:

| Thing | Part A name |
|---|---|
| Client command | `ssh -F ~/lab20/ssh_config rocky1-lab` (add `-v` for debug output) |
| Server address and port | `127.0.0.20:2222` |
| systemd unit | `lab20-sshd.service` (`systemctl status lab20-sshd`, `sudo journalctl -u lab20-sshd`) |
| Server configuration | `/etc/lab20/sshd_config` and `/etc/lab20/sshd_config.d/*.conf`; validate with `sudo sshd -t -f /etc/lab20/sshd_config`; effective settings `sudo sshd -T -f /etc/lab20/sshd_config` |
| Firewall | `sudo nft list ruleset` (look for the table `inet lab20`); remove a whole lab table with `sudo nft delete table inet lab20` |
| Account | `lab20ops`, home `/home/lab20ops` |

Expect the message to change each time you fix a layer. Note every message with the time.

**Step 4: validate Part A.**

```bash
# ubu1
bash check.sh
```

```text
PASS name: rocky1-lab resolves to 127.0.0.20
PASS firewall: no rule drops tcp port 2222
PASS service: lab20-sshd is active
PASS service: sshd -t accepts the configuration
PASS service: 127.0.0.20:2222 accepts connections
PASS settings: permitrootlogin no
PASS settings: passwordauthentication no
PASS settings: kbdinteractiveauthentication no
PASS settings: allowgroups lab20ops
PASS settings: strictmodes yes
PASS settings: pubkeyauthentication yes
PASS files: home is 750, owned by lab20ops
PASS files: ~/.ssh is 700
PASS files: authorized_keys is 600
PASS client: key login as lab20ops works
PASS client: server offers only 'publickey'
All checks passed. Write your incident note (README, step 8).
```

Run `bash setup.sh` again for a fresh round if you want more practice, then `bash cleanup.sh` before Part B.

### Part B: the real lockout

**Step 5: break rocky1 and ubu1.** On rocky1 (still reachable), as your ops user:

```bash
# rocky1 (Rocky Linux 9)
sudo bash ~/lab20-files/break_rocky1.sh
```

```text
rocky1 is broken (3 faults on this server). When you have finished, 'sudo cat /root/.lab20-faults' shows what was done.
Now run files/break_ubu1.sh on ubu1, then work from ubu1 (and from the rocky1 console only when you must).
```

Log out of rocky1. Then on ubu1:

```bash
# ubu1
sudo bash ~/c02-labs/LAB20_Locked_Out_Of_Rocky1/files/break_ubu1.sh
```

```text
ubu1 is broken (1 fault). Ticket: "ssh rocky1 stopped working after last night's hardening change."
```

The ubu1 script keeps a copy of the original file as `/etc/hosts.before-lab20`. Diagnose from evidence first; comparing with the copy is allowed only to confirm what you found.

**Step 6: restore access, one layer at a time.** Start at ubu1 with `ssh -o ConnectTimeout=5 rocky1 true`. Rules:

- Collect evidence before every change and write it down.
- Use rocky1's **console** only when no SSH path can tell you more (it will be needed at least once).
- Every fix on rocky1 must be the *narrowest* one: remove the one bad rule, fix the one bad line, restore the one wrong mode. Do not stop firewalld, do not enable passwords, do not touch SELinux.
- After each fix, re-test from ubu1 and note the new message.

**Step 7: validate Part B.** On ubu1, as your ops user:

```bash
# ubu1
bash ~/c02-labs/LAB20_Locked_Out_Of_Rocky1/files/check_from_ubu1.sh
```

```text
PASS name: rocky1 resolves to 192.168.56.12
PASS client: key login to rocky1 works
PASS name: 192.168.56.12 is really rocky1's address
PASS server: sshd is active
PASS server: firewalld is still active
PASS server: home is 700
PASS server: ~/.ssh is 700
PASS server: authorized_keys is 600
PASS server: files owned by asha
PASS server: SELinux is enforcing
PASS server offers: publickey,gssapi-keyex,gssapi-with-mic (no password methods)
PASS root login is refused
All checks passed. Finish your incident note and runbook entry.
```

Your home mode may be `700` or `750`; both pass. Then compare your findings with `sudo cat /root/.lab20-faults` on both VMs.

**Step 8: incident note and runbook.** Write one note covering all four faults: for each, the layer, the client message it produced, the server-side evidence and the exact fix. Add at least one prevention step to your runbook (C02-L20 section 4.10).

## Validation

| Script | Where | What it proves |
|---|---|---|
| `bash check.sh` | ubu1 (Part A) | Name, firewall, service, valid and unweakened configuration (`sshd -T`), StrictModes-safe files, key login, publickey-only methods |
| `bash check.sh --cleaned` | ubu1 | `cleanup.sh` removed everything Part A created |
| `bash files/check_from_ubu1.sh` | ubu1 (Part B) | Everything above for the real rocky1, from the client's side, plus firewalld active, SELinux enforcing and root refused |

After `setup.sh`, `check.sh` fails on several lines; that proves the faults exist. Automated runs (CI) execute Part A only.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `setup.sh`: `ERROR: Part A is written for ubu1` | Run on rocky1 | Part A uses Ubuntu packages; run it on ubu1 |
| `setup.sh` stops at "before the break" with `Permission denied` | Your home on ubu1 is unusual, or AppArmor/other policy interferes | Run `bash setup.sh` again; if it repeats, check `sudo journalctl -u lab20-sshd -n 20` |
| Part A: every attempt times out even after removing the table | Another nft rule or ufw rule you added blocks 2222 | `sudo nft list ruleset \| grep 2222` |
| Part B: `break_rocky1.sh` says firewalld is not running | firewalld disabled earlier | `sudo systemctl enable --now firewalld` first (it must run in this lab) |
| Part B: "No route to host" stays after fixing `/etc/hosts` | The firewalld reject or a powered-off VM, or the address in your hosts line is still wrong | `getent hosts rocky1`; then console: `sudo firewall-cmd --list-all` |
| Console: `asha` password not accepted | Wrong keyboard layout in the console, or no password set | Type it in the username field to see the characters; if no password exists, C02-L23 shows boot-time recovery |
| Key login works but `check_from_ubu1.sh` says modes are wrong | `~/.ssh` or `authorized_keys` loosened while fixing | `chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys` |
| After fixing modes, still denied on Rocky only | SELinux label lost (files copied or recreated) | `ls -Z ~/.ssh`; `restorecon -Rv ~/.ssh` |

## Cleanup

- Part A: `bash cleanup.sh`, then `bash check.sh --cleaned` (every line `PASS`).
- Part B: nothing to remove once fixed; `/etc/hosts.before-lab20` on ubu1 and `/root/.lab20-faults` on both VMs can be deleted. Keep your notes.
- Optionally delete the `before-lab20` snapshots once both checks pass.

## Stretch goals

1. Repeat Part B with a partner who chooses one *different* fault for you (for example `AllowGroups wheel` only, or `ListenAddress` set to the NAT address).
2. Change rocky1's firewalld rule so that port 22 is allowed **only from the host-only network** and confirm that ubu1 still connects (preview of C02-L21).
3. Add `Host *` defaults (`ConnectTimeout 5`, `ServerAliveInterval 30`) to your `~/.ssh/config` and explain what each changes during an outage.

<details><summary>Reference fix for Part B (open only after you finish)</summary>

1. ubu1: `getent hosts rocky1` shows the wrong address → correct the line in `/etc/hosts` → message changes from "No route to host" to "Connection timed out".
2. Console on rocky1: `sudo firewall-cmd --list-all --zone=<zone>` shows `rule family="ipv4" port port="22" protocol="tcp" drop` → `sudo firewall-cmd --permanent --zone=<zone> --remove-rich-rule='rule family="ipv4" port port="22" protocol="tcp" drop'` and `sudo firewall-cmd --reload` → message becomes "Connection refused".
3. Console: `systemctl status sshd` shows `failed`; `sudo journalctl -u sshd -n 20` names the file and line with `PasswordAuthentcation` → fix the spelling → `sudo sshd -t` → `sudo systemctl restart sshd` → message becomes "Permission denied (publickey...)".
4. Console: `sudo journalctl -u sshd -n 10` shows `bad ownership or modes for directory /home/asha` → `chmod g-w ~` (or `chmod 700 ~`) → `ssh rocky1` works from ubu1.
</details>
