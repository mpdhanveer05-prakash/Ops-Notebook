# C02-LAB07 A shared directory that stays safe

> Lesson: [C02-L07 Permissions, ownership, special bits and ACLs](../../lessons/L07_Permissions_Ownership_Special_Bits_And_ACLs.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Build `/srv/brewbase-shared` on ubu1 from a written access policy, using ownership, the setgid and sticky bits and POSIX ACLs, then prove it with a script that performs 12 operations as four different users.

**The policy (from the ops team lead):**

| # | Requirement |
|---|---|
| P1 | Members of `ops` (asha, ravi) can create files and subdirectories and edit each other's files |
| P2 | Everything created inside stays in group `ops` |
| P3 | P1 holds whatever umask a person happens to have (test: `umask 022`) |
| P4 | Nobody except the owner (and root) can delete or rename a file |
| P5 | The auditor `meera` can list the directory and read every file, now and in future, but change nothing |
| P6 | Everyone else (test user `tom`) has no access at all |
| P7 | Nothing in the tree is world-writable, and `meera` and `tom` are not added to any group |

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) from C02-L02; free. The same steps work unchanged on rocky1 (Rocky Linux 9). You need your admin account with `sudo`. Take a snapshot first if you like (`before-lab07`); the lab only creates four test users, one group and one directory, and `cleanup.sh` removes them.

## Prerequisites

- C02-L07 read, especially sections 4.4, 4.7, 4.9 and 4.10.
- C02-L06 (users and groups).
- The course `labs` folder on ubu1, for example in `~/c02-labs` (copy it as you did in C02-LAB02, with `scp -r` or `git clone`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | Rocky Linux 9 also works |
| coreutils (`chmod`, `chown`, `install`, `stat`) | 9.4 (Ubuntu), 8.32 (Rocky) | |
| acl (`getfacl`, `setfacl`) | from the distribution | `setup.sh` installs it if missing |
| util-linux (`runuser`) | from the distribution | Runs a command as another user (root only) |

## What you will build (sketch)

```text
/srv/brewbase-shared      owner root, group ops, mode 3770 (drwxrws--T+)
 ├─ access ACL            user:meera:r-x
 └─ default ACL           group::rwx, user:meera:r-x, other::---   (copied to every new entry)

asha, ravi  ──(group ops)──► create, edit, but delete only their own (sticky)
meera       ──(named ACL)──► list and read only
tom         ──(other)──────► nothing
```

## Steps

All commands run on ubu1 as your admin account. Example outputs show the parts that matter; dates and sizes differ.

### Step 1: set up the accounts

```bash
cd ~/c02-labs/LAB07_A_Shared_Directory_That_Stays_Safe
sudo bash setup.sh
```

```text
setup: ready. Accounts: asha and ravi (ops), meera (auditor), tom (outsider).
uid=1001(asha) gid=1001(asha) groups=1001(asha),1005(ops)
uid=1002(ravi) gid=1002(ravi) groups=1002(ravi),1005(ops)
uid=1003(meera) gid=1003(meera) groups=1003(meera)
uid=1004(tom) gid=1004(tom) groups=1004(tom)
Now build /srv/brewbase-shared as described in README.md, then run: sudo bash check.sh
```

**Why:** the check needs real accounts to test as. Accounts and the group that already exist (for example from C02-LAB06) are reused and left in place by cleanup; only the ones created here are recorded and removed later. If `/srv/brewbase-shared` already exists, setup moves it aside to a `.bak-` copy rather than deleting it. Your UIDs will differ.

### Step 2: see the check fail

```bash
sudo bash check.sh
```

```text
FAIL /srv/brewbase-shared does not exist: build it as described in README.md
```

### Step 3: plan before typing

On paper (or in `~/notes/lab07.txt`), map each policy line to a mechanism. Use lesson section 4.10. Decide the owner, the group, the four-digit mode, the access ACL entries and the default ACL entries. Only then continue.

### Step 4: create the directory with owner, group and special bits

```bash
sudo install -d -o root -g ops -m 3770 /srv/brewbase-shared
ls -ld /srv/brewbase-shared
```

```text
drwxrws--T 2 root ops 4096 Nov 12 10:05 /srv/brewbase-shared
```

**Why:** `install -d` creates the directory and sets owner, group and mode in one step (and fixes an existing one). `3770` = setgid (2) + sticky (1), then `rwx` for owner and group, nothing for others. The `s` and `T` show the special bits (lesson 4.7).

### Step 5: add the auditor and the defaults

```bash
sudo setfacl -m u:meera:rx /srv/brewbase-shared
sudo setfacl -d -m u::rwx,g::rwx,u:meera:rx,o::--- /srv/brewbase-shared
getfacl -p /srv/brewbase-shared
```

```text
# file: /srv/brewbase-shared
# owner: root
# group: ops
# flags: -st
user::rwx
user:meera:r-x
group::rwx
mask::rwx
other::---
default:user::rwx
default:user:meera:r-x
default:group::rwx
default:mask::rwx
default:other::---
```

**Why:** the access ACL lets Meera list and enter the directory now. The default ACL is the template for new files and subdirectories: it keeps them group-writable whatever the creator's umask (P3) and grants Meera read on them (P5). `-p` keeps the leading `/` in the output.

### Step 6: try it by hand before the script does

```bash
sudo runuser -u asha -- bash -c 'umask 022; echo "oat latte 3.40" > /srv/brewbase-shared/menu.txt'
ls -l /srv/brewbase-shared/menu.txt
getfacl -p /srv/brewbase-shared/menu.txt
sudo runuser -u ravi -- rm /srv/brewbase-shared/menu.txt
```

```text
-rw-rw----+ 1 asha ops 15 Nov 12 10:09 /srv/brewbase-shared/menu.txt
# file: /srv/brewbase-shared/menu.txt
# owner: asha
# group: ops
user::rw-
user:meera:r-x			#effective:r--
group::rwx			#effective:rw-
mask::rw-
other::---
rm: cannot remove '/srv/brewbase-shared/menu.txt': Operation not permitted
```

**Why:** read the effective permissions: the file's mask `rw-` comes from the mode the shell asked for (`666`), so Meera is limited to `r--` and the group to `rw-`. Ravi is refused by the sticky bit. Remove the test file as its owner: `sudo runuser -u asha -- rm /srv/brewbase-shared/menu.txt`.

### Step 7: run the check

```bash
sudo bash check.sh
```

```text
PASS /srv/brewbase-shared is owned by root
PASS /srv/brewbase-shared has group ops
PASS setgid bit is set
PASS sticky bit is set
PASS other class has no permissions
PASS access ACL gives meera r-x
PASS default ACL covers meera for new files
PASS  1 asha creates a file (allow)
PASS  2 the new file belongs to group ops
PASS  3 ravi edits asha's file (umask 022 was in force) (allow)
PASS  4 ravi deletes asha's file (deny)
PASS  5 asha creates a subdirectory (allow)
PASS  5b the subdirectory has group ops and setgid
PASS  6 meera lists the directory (allow)
PASS  7 meera reads asha's new file (allow)
PASS  8 meera changes asha's file (deny)
PASS  9 meera creates a file (deny)
PASS 10 tom lists the directory (deny)
PASS 11 tom reads asha's file by its full path (deny)
PASS 12 asha deletes her own file (allow)
PASS nothing under /srv/brewbase-shared is world-writable
All checks passed.
```

### Step 8 (Rocky): repeat on rocky1

Copy the lab folder to rocky1 and repeat steps 1 to 7. The commands and results are identical; `ls -l` shows `+` for files with ACLs and `.` for files with only an SELinux label.

## Validation

`sudo bash check.sh` performs the 12 operations with `runuser`, each with `umask 022`, so a solution that relies on people having a friendly umask fails operation 3. It also checks owner, group, both special bits, the ACL entries and that nothing is world-writable. It removes its own test files. Exit code 0 means every line passed.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Operation 3 fails (ravi cannot edit) | No default ACL, so asha's umask 022 made the file `rw-r--r--` | Add the default ACL `g::rwx` (step 5) |
| Operation 2 fails (file group is `asha`) | setgid bit missing | `sudo chmod g+s /srv/brewbase-shared` |
| Operation 4 fails (ravi could delete) | Sticky bit missing | `sudo chmod +t /srv/brewbase-shared` |
| Operation 7 fails (meera cannot read new files) | Access ACL set but no default ACL for meera | `sudo setfacl -d -m u:meera:rx /srv/brewbase-shared` |
| Operation 6 fails | The mask is lower than `r-x`, often after a `chmod` | `getfacl` and read `#effective`; re-apply `setfacl -m u:meera:rx` (recalculates the mask) |
| Operations 10 or 11 pass for tom | Other bits not zero, or tom is in `ops` | `sudo chmod o= ...`; `id tom` |
| You ran `chmod 3770` after `setfacl` and the mask changed | `chmod` on a directory with an ACL sets the mask from the group digit | Expected with `7`; with a lower group digit, re-run `setfacl` |
| `setfacl: command not found` | `acl` package missing | `sudo apt install acl` / `sudo dnf install acl` (setup does this) |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

```text
cleanup: done
PASS /srv/brewbase-shared is gone
PASS /var/lib/c02-lab07 is gone
```

Cleanup removes the directory and only the users and group that `setup.sh` created. A `.bak-` copy that setup made of an older directory is left for you to inspect and delete.

## Stretch goals

1. Add a `reports/` subdirectory where `ops` may read but only `asha` may write. Which entries change, and does the setgid bit still help?
2. Back up the tree with `tar --acls -cpf /tmp/shared.tar -C /srv brewbase-shared`, delete it, restore it and prove with `getfacl -R` that the ACLs survived. Repeat without `--acls` and compare.
3. Replace the `meera` entry with a named group `auditors`. When is a group the better choice (lesson 4.9)?
4. Write a one-line audit command that lists every file under `/srv` with an ACL (`getfacl -R -s -p /srv` prints only files with extended entries).
