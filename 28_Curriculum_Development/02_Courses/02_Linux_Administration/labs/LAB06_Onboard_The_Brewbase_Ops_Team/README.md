# C02-LAB06 Onboard the Brewbase ops team

> Lesson: [C02-L06 Users, groups and sudo](../../lessons/L06_Users_Groups_And_Sudo.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft

## Objective

From a written request (BB-2230), create four user accounts in two groups, force a password change at first login, allow the `ops` group to restart **only** the Brewbase services via sudo, create a `brewbase` service account, then offboard one user. A check script tests the accounts, a session for each person, the refused login of the service account, and `sudo -l` results.

## Environment and cost

ubu1 first, then rocky1 (the same scripts handle both families). Free. You need `sudo`. Keep a **second SSH session** open as `learner` with `sudo -i` running while you change sudo rules, so a mistake cannot lock you out.

## Prerequisites

- C02-L06 sections 4.1-4.7 and the demonstration in section 7.
- The course labs in `~/c02-labs` (C02-LAB02 step D1).

## Tools and versions

| Tool | ubu1 (Ubuntu 24.04) | rocky1 (Rocky 9) |
|---|---|---|
| `useradd`, `usermod`, `userdel`, `groupadd`, `chage`, `chpasswd` | shadow 4.13 | shadow-utils 4.9 |
| `sudo`, `visudo` | 1.9.15 | 1.9.5 |
| `runuser`, `su` | util-linux 2.39 | util-linux 2.37 |

## What you will build (sketch)

```text
groups:  ops = asha, ravi        dev = lena (tom removed)
users:   asha ravi lena  (UID 1000+, /bin/bash, home, must change password)
system:  brewbase  (UID < 1000, /usr/sbin/nologin, home /var/lib/brewbase, no password)
sudo:    /etc/sudoers.d/brewbase-ops (root, 0440):
         %ops ALL=(root) /usr/bin/systemctl restart brewbase-web.service, /usr/bin/systemctl restart brewbase-orders.service
```

## Steps

### Step 1: read the request

```bash
cd ~/c02-labs/LAB06_Onboard_The_Brewbase_Ops_Team
bash setup.sh
```

`setup.sh` records any of the names that already exist (so `cleanup.sh` never deletes them) and prints request BB-2230. Read it fully before you type anything, and plan your commands in a notebook.

### Step 2: groups and people

Create `ops` and `dev`, then the four users with home directories, `/bin/bash`, their full names and their group (lesson sections 4.3 and 7.2). Give each a temporary password and expire it. Generate temporary passwords rather than inventing them, for example `openssl rand -base64 12`, and record them only where your team's credential policy says (for the lab, a root-only file is acceptable: `sudo install -m 600 /dev/null /root/onboarding.txt`).

Verify:

```bash
id asha; id lena
sudo chage -l ravi | head -n 1
```

```text
uid=1001(asha) gid=1003(asha) groups=1003(asha),1001(ops)
uid=1003(lena) gid=1005(lena) groups=1005(lena),1002(dev)
Last password change					: password must be changed
```

(Your numbers depend on the order you created things.)

### Step 3: the sudo rule

Write the rule into a temporary file, validate it with `visudo -cf`, then install it as `/etc/sudoers.d/brewbase-ops` with owner root and mode 0440 (lesson section 7.3). Then:

```bash
sudo visudo -c
sudo -l -U asha
sudo -l -U lena
```

Expected for Asha: a line `(root) /usr/bin/systemctl restart brewbase-web.service, /usr/bin/systemctl restart brewbase-orders.service`. Expected for Lena: `User lena is not allowed to run sudo on ubu1.`

The services do not exist yet (C02-L11 creates them); the rule is checked by `sudo -l`, not by restarting anything.

### Step 4: the service account

Create `brewbase` as a system account with no login shell, home `/var/lib/brewbase` and the comment from the request (lesson section 4.7). Prove that it cannot log in: `sudo su brewbase -c whoami` must print `This account is currently not available.`

### Step 5: offboard Tom

Lock and expire his account first, end any processes, then remove the account and home directory. Confirm with `id tom` (`no such user`) and `ls /home`.

### Step 6: check

```bash
bash check.sh
```

```text
PASS group ops exists
PASS group dev exists
PASS asha is a human account (uid 1001)
PASS asha is in ops
PASS asha owns home /home/asha
PASS asha logs in with /bin/bash
PASS asha has a password set
PASS asha must change the password at first login
PASS a session as asha starts and has group ops
...
PASS tom's account is removed
PASS tom's home directory is removed
PASS brewbase is a system account (uid 998)
PASS brewbase has no login shell (/usr/sbin/nologin)
PASS brewbase home is /var/lib/brewbase
PASS brewbase has no usable password
PASS logging in as brewbase is refused
PASS brewbase has no admin group
PASS /etc/sudoers.d/brewbase-ops is root-owned, mode 440
PASS visudo -c: sudoers files parse
PASS asha may: systemctl restart brewbase-web.service
PASS asha may: systemctl restart brewbase-orders.service
PASS ravi may restart brewbase-web.service
PASS asha may not restart other services
PASS asha may not stop services
PASS asha may not run a root shell
PASS lena (dev) has no sudo rights
RESULT: all checks passed
```

### Step 7: the first login, by hand

From your host: `ssh asha@192.168.56.11` with her temporary password. You are forced to choose a new password, then (on Ubuntu) disconnected; log in again with the new one and run `id` and `sudo -l` as Asha. Try `sudo systemctl restart brewbase-web` (without `.service`): it is refused, because sudo arguments must match exactly (lesson section 4.6).

### Step 8: repeat on rocky1

Run the same steps on rocky1. Note the differences: `useradd` creates homes by default, hashes start with `$6$`, home directories are mode 700, the full-admin group is `wheel`, and the service-account UID comes from Rocky's system range.

## Validation

- [ ] `bash check.sh` ends with `RESULT: all checks passed` on ubu1 (and on rocky1).
- [ ] You logged in as Asha, changed the password, and saw one allowed and one refused sudo command.
- [ ] Your notebook lists every command you ran, in order, so the onboarding can be repeated.

`check.sh` re-runs itself with sudo. It checks groups; for asha, ravi and lena: human UID, group, home ownership, bash shell, a password set, a forced change (`/etc/shadow` field 3 is 0) and that a session starts (`runuser`); that tom and `/home/tom` are gone; the `brewbase` account's UID, shell, home, password and refused `su`; the drop-in's owner and mode; `visudo -c`; and allowed and refused commands with `sudo -l -U <user> <command>`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL asha is not in ops` | `usermod -G` without `-a`, or created before the group | `sudo usermod -aG ops asha` |
| `FAIL ... is not forced to change the password` | `chage -d 0` run before setting the password (setting a password resets field 3) | Run `sudo chage -d 0 user` after `passwd`/`chpasswd` |
| `FAIL asha may not restart brewbase-web.service` | Typo in the rule, a short `systemctl` path, or the file name contains a dot | `sudo -l -U asha`; `ls /etc/sudoers.d`; full path `/usr/bin/systemctl` |
| `FAIL asha may stop services (rule too wide)` | The rule lists `/usr/bin/systemctl` without arguments or with `*` | List the two exact restart commands |
| `FAIL brewbase uid ... is in the human range` | Created without `--system` | `sudo userdel -r brewbase` and recreate |
| `userdel: user tom is currently used by process ...` | Tom still has a session | `sudo pkill -u tom`, then retry |
| `sudo: parse error in /etc/sudoers.d/brewbase-ops` and sudo stops working | The file was written without `visudo` validation | In your spare root session: `rm /etc/sudoers.d/brewbase-ops`, then redo Step 3 |

## Cleanup

Later lessons (C02-L07, C02-L11) reuse `ops`, `asha`, `ravi` and `brewbase`; they recreate them if missing, so cleaning up is safe, but you may also keep them.

```bash
bash cleanup.sh
bash check.sh --cleaned
```

`cleanup.sh` removes the sudo drop-in and only the accounts and groups this lab created (names that existed before `setup.sh` are kept).

## Stretch goals

- Rewrite the rule with a `Cmnd_Alias` and confirm `sudo -l -U asha` is unchanged.
- Find every sudo use by Asha: `sudo journalctl _COMM=sudo | grep asha`.
- Write a one-line command that lists all human accounts with their groups: `getent passwd | awk -F: '$3>=1000 && $3<60000 {print $1}' | xargs -n1 id`.
- Give `ops` read access to the system log on Ubuntu without sudo (hint: which group owns `/var/log/syslog`?) and explain why that is better than a sudo rule for `less`.
