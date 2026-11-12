---
id: C02-L07
course: C02
module: C02-M3
title: Permissions, ownership, special bits and ACLs
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C02-L06]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "coreutils 9.4 on Ubuntu 24.04, 8.32 on Rocky 9 (ls, chmod, chown, chgrp, stat)", "acl package (getfacl, setfacl)", "libcap2-bin on Ubuntu / libcap on Rocky (getcap, setcap)", "util-linux (runuser)"]
diagrams: [C02-D05]
labs: [C02-LAB07]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Permissions, ownership, special bits and ACLs

## 1. Lesson introduction

Brewbase's ops team shares one folder on ubu1 for shift notes, menu drafts and exported reports. In its first week three things went wrong. Asha saved a menu draft and Ravi could not edit it, because the file had arrived as `-rw-r--r--`, owned by Asha's own group. Ravi "fixed" that with `chmod -R 777`, and the next day a cleanup script running as another user deleted half the folder. Then the finance auditor asked for read access to the reports, and someone suggested adding her to the `ops` group, which would also have let her change and delete everything.

None of these problems needs a new tool. Linux has had the answers for decades: ownership and permission bits for the common case, the setgid bit so new files stay in the team's group, the sticky bit so nobody can delete a colleague's file, a default access control list so group write survives anyone's personal settings, and a named ACL entry that gives one auditor exactly read access and nothing more.

In C02-L06 you created the people and groups. This lesson decides what each of them may do to each file, which is what "least privilege" means on a Linux server. Every later lesson relies on it: services run as dedicated accounts that need exactly the right access to their data and logs (L11, L12), SSH refuses keys whose files are too open (L19), and "Permission denied" (L08) is the most common error you will diagnose.

**The problem this lesson solves:** without a precise model of how Linux checks access, permission problems get "solved" by widening access until the error goes away, which is how servers end up with world-writable folders. With the model, you can read any permission string, predict the result of any access, and grant exactly what a written requirement asks for.

## 2. Prerequisites

- You can create users and groups, add a user to a group with `usermod -aG`, and read `id` output ([C02-L06](L06_Users_Groups_And_Sudo.md)).
- You can navigate with absolute and relative paths and read a long listing with `ls -la` ([C02-L04](L04_The_Filesystem_Hierarchy_And_Navigation.md)).
- You have seen the ten-character permission string in outline ([C01-L07](../../01_IT_Fundamentals/lessons/L07_Files_And_Filesystems.md), section 4.7). This lesson teaches it properly.
- ubu1 and rocky1 from [C02-L02](L02_Build_A_Reproducible_Linux_Lab_Ubuntu_Server_And_Rocky_Linux.md), each with your admin account that can use `sudo`.

**Self-check:**
1. Which command shows the UID, primary group and all supplementary groups of a user?
2. After `sudo usermod -aG ops asha`, does a shell that Asha already has open see the new group?
3. In `-rw-r--r--`, who may change the file's content?

## 3. Learning objectives

After this lesson you will be able to:

1. **Read and set** permissions in symbolic and octal notation, and **explain** what `r`, `w` and `x` mean on a file compared with a directory.
2. **Set** ownership and a umask to meet a least-privilege specification.
3. **Use** setgid directories and the sticky bit to **build** a safe shared team directory.
4. **Grant** an extra user access with POSIX ACLs and **explain** when an ACL is preferable to a group.
5. **Recognise** setuid programs and file capabilities, and **explain** why `chmod 777` is never the fix.

## 4. Conceptual explanation

### 4.1 Who is asking: process credentials

Files never "belong to you" in the abstract. Every access is made by a **process**, and the kernel checks the process's **credentials**: its user ID (UID), its primary group ID (GID) and its list of **supplementary groups**. Your shell's credentials were set when you logged in, from `/etc/passwd` and `/etc/group` (C02-L06). Every program you start inherits them. A service started by systemd gets the credentials named in its unit file (C02-L11).

Two consequences matter every day:

- **Group changes need a new login.** Adding Asha to `ops` changes `/etc/group`, but her existing shell already has its group list. Only processes started after a fresh login (or after `newgrp ops`) carry the new group. C02-L08 turns this into a diagnostic step.
- **The name you see is looked up from the number.** The inode stores a UID and a GID, not names. If a user is deleted, `ls -l` shows the bare number, and a new user who later receives the same UID silently owns those files. That is why C02-L06 removes users with care.

### 4.2 Ownership: one user and one group per file

Every file and directory has exactly one **owning user** and one **owning group**, stored in its inode (C02-L04). A new file gets:

- the **UID of the process** that created it, and
- normally the **primary GID of that process**, unless the directory it is created in has the setgid bit (section 4.7), in which case it gets the **directory's group**.

Only root can give a file away to another user (`chown`). This rule exists so that nobody can dodge disk quotas or plant files that appear to be another user's. A file's owner may change its group, but only to a group the owner is a member of (`chgrp`).

```bash
# Ubuntu 24.04 and Rocky 9
sudo chown asha notes.txt            # new owner only
sudo chown asha:ops notes.txt        # owner and group
sudo chown :ops notes.txt            # group only (same as chgrp ops)
chgrp ops notes.txt                  # allowed for the owner if they are in ops
sudo chown -R brewbase:brewbase /srv/brewbase-data   # recursive: read section 9 first
```

### 4.3 The permission string decoded

`ls -l` prints ten characters before the link count:

```text
-rw-r-----  1 asha ops  1204 Nov 12 09:14 menu-draft.txt
drwxr-x---  2 root ops  4096 Nov 12 09:10 reports
```

| Position | `menu-draft.txt` | Meaning |
|---|---|---|
| 1 | `-` | Type: `-` regular file, `d` directory, `l` symbolic link, `c`/`b` device, `s` socket, `p` pipe (C02-L04) |
| 2-4 | `rw-` | **User class** (the owner, `asha`): read and write |
| 5-7 | `r--` | **Group class** (members of `ops`): read only |
| 8-10 | `---` | **Other class** (everyone else): nothing |
| 11 | (space, `.` or `+`) | `+` means the file has an ACL (section 4.9); `.` on Rocky means an SELinux label is present and no ACL |

Each class has three bits: **r** (read), **w** (write), **x** (execute). A dash means the bit is off. A special bit, when set, replaces the `x` position with `s`, `S`, `t` or `T` (section 4.7).

### 4.4 r, w and x mean different things on files and directories

This table is the single most useful thing in the lesson. Most permission puzzles are solved by remembering that a directory is a file containing a list of names (C02-L04), and its bits control that list.

| Bit | On a regular file | On a directory |
|---|---|---|
| `r` | Read the content (`cat`, `cp` from it) | **List** the names in it (`ls`) |
| `w` | Change the content (edit, truncate, append) | **Create, delete and rename** entries in it, whatever the files' own permissions |
| `x` | Run it as a program or script | **Search (traverse)**: use the directory in a path, `cd` into it, reach anything below it by name, read entries' metadata |

Consequences that surprise people:

- **Deleting a file is a change to the directory, not to the file.** If you have `w` and `x` on a directory, you can delete a read-only file in it that belongs to someone else (unless the sticky bit is set). Conversely, `rw-` on a file does not let you delete it if the directory is not writable for you.
- **`x` on every directory in the path is required to reach a file.** To read `/srv/brewbase/menu/today.txt` you need `x` on `/`, `/srv`, `/srv/brewbase` and `/srv/brewbase/menu`, plus `r` on the file. One missing `x` anywhere gives `Permission denied` even if the file is `-rw-r--r--`. This is the first check in C02-L08.
- **`r` without `x` on a directory** lets you see names but not open anything or see sizes (`ls -l` prints `?` marks). **`x` without `r`** lets you open a file whose exact name you know but not list the directory. Home directories with `711` used this to publish one known path.
- **A script needs `r` as well as `x`**, because the interpreter has to read it. A compiled binary needs only `x`.

### 4.5 Changing permissions: symbolic and octal notation

`chmod` changes the mode. Only the owner (or root) may change a file's mode.

**Symbolic notation** says who, how and what:

| Part | Values |
|---|---|
| Who | `u` user (owner), `g` group, `o` other, `a` all three |
| How | `+` add, `-` remove, `=` set exactly (anything not listed becomes off) |
| What | `r`, `w`, `x`; `X` (execute only for directories, or files that already have an x somewhere); `s` (setuid/setgid); `t` (sticky) |

```bash
chmod u+x deploy.sh          # owner may run it
chmod g-w report.csv         # group may no longer change it
chmod o= secrets.env         # other gets nothing (o= with nothing after it)
chmod u=rw,g=r,o= menu.txt   # exactly rw-r-----
chmod -R g+rwX shared/       # group can read and write everything, and enter directories,
                             # without making ordinary files executable
```

**Octal notation** writes each class as one digit, the sum of r = 4, w = 2, x = 1:

| Digits | String | Typical use |
|---|---|---|
| `600` | `rw-------` | Private file: SSH private key, password file |
| `640` | `rw-r-----` | Config readable by a service's group, nobody else |
| `644` | `rw-r--r--` | Ordinary public file |
| `700` | `rwx------` | Private directory or script |
| `750` | `rwxr-x---` | Application directory for owner and group only |
| `755` | `rwxr-xr-x` | Programs and public directories |

Worked example: `rwxr-x---` is owner 4+2+1 = 7, group 4+0+1 = 5, other 0 → `750`. And `640` is 6 = 4+2 (`rw-`), 4 (`r--`), 0 (`---`).

A **fourth leading digit** holds the special bits: setuid = 4, setgid = 2, sticky = 1. So `2770` is setgid plus `rwxrwx---`, and `1777` is sticky plus `rwxrwxrwx` (the mode of `/tmp`). One trap: on a directory, GNU `chmod` with a numeric mode such as `770` or even `0770` keeps an existing setuid or setgid bit. To clear it, use `chmod g-s DIR` or a five-digit mode such as `00770`.

Use octal when you set a complete, known mode (`chmod 640 app.conf`); use symbolic when you change one thing and want to keep the rest (`chmod g+w`).

### 4.6 The umask: default permissions for new files

When a program creates a file, it asks for a mode: usually `666` (`rw-rw-rw-`) for files and `777` for directories. The process's **umask** then removes bits: the result is *requested mode AND NOT umask*.

| umask | New file (666 minus) | New directory (777 minus) | Who uses it |
|---|---|---|---|
| `022` | `644` `rw-r--r--` | `755` `rwxr-xr-x` | root on both distributions; systemd services by default |
| `002` | `664` `rw-rw-r--` | `775` `rwxrwxr-x` | normal users on Ubuntu 24.04 and Rocky 9, whose primary group is a private group of their own name |
| `027` | `640` `rw-r-----` | `750` `rwxr-x---` | Hardened servers and many service units |
| `077` | `600` `rw-------` | `700` `rwx------` | Scripts that create secrets |

The arithmetic is a bitwise AND with the inverse, not subtraction: a umask of `033` on a requested `666` gives `644` (because `666` has no x bits to remove), not `633`.

The umask belongs to the process and is inherited. `umask` shows yours, `umask 027` changes it for the current shell and its children. The defaults come from `/etc/login.defs` and PAM on Ubuntu, and from `/etc/login.defs` plus `/etc/bashrc`/`/etc/profile` on Rocky; both give normal users `0002` thanks to the "user private group" scheme (each user's primary group contains only them, so group bits are harmless). A systemd service uses `UMask=` from its unit, `0022` if unset.

**Why it matters for teams:** Asha's file arrived as `rw-r--r--` with group `asha` because it was created in a normal directory with her personal settings. Fixing that by asking every person to change their umask is fragile. Section 4.7 and 4.10 fix it in the directory instead.

### 4.7 The special bits: setuid, setgid and sticky

| Bit | Octal | On an executable file | On a directory | Shown as |
|---|---|---|---|---|
| **setuid** | 4000 | The program runs with the **file owner's** UID (its effective UID), not the caller's | No effect on Linux | `s` in the user x position (`S` if the owner has no x) |
| **setgid** | 2000 | The program runs with the file's group | New entries inherit the **directory's group**; new subdirectories inherit the setgid bit too | `s` in the group x position (`S` if no group x) |
| **sticky** | 1000 | No effect on Linux | Only a file's owner, the directory's owner or root may **delete or rename** entries | `t` in the other x position (`T` if no other x) |

**setuid, by example.** `passwd` must write `/etc/shadow`, which only root can change, yet any user can change their own password:

```text
-rwsr-xr-x 1 root root ... /usr/bin/passwd
-rw-r----- 1 root shadow ... /etc/shadow
```

The `s` means `passwd` runs with effective UID 0 whoever starts it; the program itself enforces that you can change only your own password. A setuid-root program is therefore a security boundary, and any bug in it is a route to root. Never set it on scripts (Linux ignores setuid on scripts anyway) or on your own programs; audit the existing ones with `find / -xdev -perm -4000`.

**setgid on a directory, by example.** With `chmod g+s /srv/brewbase-shared` and group `ops`, a file Asha creates there belongs to group `ops`, not `asha`. This is what keeps a team folder's files in the team's group.

**sticky on a directory, by example.** `/tmp` is `drwxrwxrwt` (`1777`): everyone may create files, but only the owner of a file may delete it. Without the `t`, any user could delete or replace other users' temporary files. The same bit makes a team folder safe from "my colleague's cleanup deleted my work".

### 4.8 Why 777 is never the fix

`chmod 777` (or `chmod -R 777`) gives every account on the machine, including every compromised service account and every web application bug, the right to change, replace or delete the file, and on a directory the right to plant new files and delete existing ones. A world-writable script or binary is a straight path to running code as whoever runs it next, often root. It also hides the real cause: the error said that one identity lacked one bit on one path component, and 777 answers a question nobody asked.

The professional sequence is always: which **process identity** needs which **access** to which **path**? Then grant that, by ownership, group, mode or ACL, and verify that nothing else gained access. C02-L08 practises this routine, and the course's skill validations fail any solution that leaves a world-writable path.

### 4.9 POSIX ACLs: rights for more than one user and one group

The classic model has exactly three classes. When a requirement says "the ops group can edit, and **also** Meera from finance can read", there is no fourth class for Meera. Options without ACLs are poor: put her in `ops` (too much), make files readable by other (far too much), or create a new group for every combination (unmanageable).

A **POSIX access control list (ACL)** adds named entries to a file or directory:

| Entry | Meaning |
|---|---|
| `user::rwx` | The owner (same as the user class bits) |
| `user:meera:r-x` | A **named user** entry |
| `group::rwx` | The owning group |
| `group:auditors:r-x` | A **named group** entry |
| `mask::rwx` | The **upper limit** for named users, the owning group and named groups |
| `other::---` | Everyone else (same as the other class bits) |

`setfacl -m u:meera:rx dir` adds an entry, `setfacl -x u:meera dir` removes it, `setfacl -b dir` removes all extended entries, and `getfacl dir` prints the list. ACLs are supported by ext4 and XFS, the default filesystems of Ubuntu and Rocky, with no mount option needed. The tools are in the `acl` package.

**The mask.** When a file has an ACL, the **group bits in `ls -l` show the mask**, not the owning group's permissions. The mask caps every entry except the owner and other: if the mask is `r--`, a named user with `rwx` is effectively limited to `r--`, and `getfacl` prints `#effective:r--` next to it. `chmod g-w` on a file with an ACL lowers the mask, which quietly takes write away from every named entry. `setfacl -m` recalculates the mask to the union of the entries unless you pass `-n`.

**Default ACLs** exist only on directories. They are not used for access checks on the directory itself; they are a template copied onto every new file and subdirectory created inside it. A new subdirectory gets them as its own default ACL as well, so the policy flows down the tree. When a directory has a default ACL, **the umask is ignored** for new entries: their permissions come from the default ACL, limited by the mode the program asked for (`666` for normal files). This is the reliable way to make a team folder's new files group-writable whatever each person's umask is.

```bash
setfacl -m u:meera:rx /srv/brewbase-shared          # access ACL: Meera may list and enter
setfacl -d -m u:meera:rx /srv/brewbase-shared       # default ACL: new files will grant her read
setfacl -d -m g::rwx /srv/brewbase-shared           # default: owning group (ops) gets rw on new files
```

**ACL or group?** Prefer a **group** when a role applies to several people or will apply to future people (the ops team, the deployers): one membership change grants or removes everything, and `id` shows it. Prefer an **ACL** for a small, specific exception on one tree (one auditor, one integration account, one directory a service must read) where a new group would be overkill. Too many ACLs make access hard to audit, because `ls -l` shows only a `+`.

**Copying and archiving.** `cp` without `-a` (or `--preserve=all`) drops ACLs; `tar` needs `--acls`; some backup tools ignore them. After restoring a tree, check with `getfacl -R`.

### 4.10 Putting it together: a safe shared directory

The requirement from section 1, with the mechanism for each line:

| Requirement | Mechanism |
|---|---|
| Ops members can create and edit files | Directory group `ops` with `rwx`; files group-writable |
| Files stay owned by the `ops` group | **setgid** on the directory |
| Files are group-writable whatever a person's umask is | **Default ACL** `g::rwx` |
| Nobody can delete another person's file | **Sticky** bit on the directory |
| One auditor may read, not change | **Named-user ACL** `u:meera:rx`, access and default |
| Everyone else: no access | Other class `---`, and no default other bits |

The resulting directory: owner `root`, group `ops`, mode `3770` (setgid + sticky + `rwxrwx---`), plus ACL entries. You build exactly this in the lab and the check script tries twelve operations as four different users.

### 4.11 File capabilities in outline

Root's power is split into about forty **capabilities** such as `CAP_NET_BIND_SERVICE` (listen on ports below 1024), `CAP_NET_RAW` (raw sockets, used by `ping` on some systems), `CAP_DAC_OVERRIDE` (bypass file permission checks) and `CAP_CHOWN`. A **file capability** grants a program one of these when it runs, instead of making it setuid root:

```bash
getcap /usr/bin/ping            # may print "/usr/bin/ping cap_net_raw=ep", or nothing (see 7.6)
getcap -r /usr 2>/dev/null      # list every file with capabilities
```

`=ep` means the capability is **e**ffective and **p**ermitted when the program runs. This is far safer than setuid root, because a bug gives an attacker one narrow power. Capabilities are also how systemd lets a service bind port 80 without being root (`AmbientCapabilities=`, C02-L11) and how containers drop root powers (C12). Audit file capabilities as you audit setuid files.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Credentials | A process's UID, GID and supplementary groups | The user's password |
| Owning user / group | The UID and GID stored in a file's inode | The person who last edited it |
| Mode | The 12 permission bits: setuid, setgid, sticky, and rwx for user, group, other | The file type |
| Search (x) on a directory | Permission to use the directory in a path | Permission to list it (r) |
| umask | Bits removed from the mode a program requests when creating a file | The mode itself |
| setuid / setgid | Run a program as its file's owner / group; setgid on a directory makes new entries inherit its group | Sudo |
| Sticky bit | On a directory: only an entry's owner may delete or rename it | Setgid |
| ACL | Extra named-user and named-group entries on a file or directory | Windows ACLs (similar idea, different model) |
| Mask | Upper limit for named entries and the owning group in an ACL | The umask |
| Default ACL | Template ACL on a directory, copied to new entries | The directory's own access ACL |
| File capability | One root power granted to a program when it runs | setuid root |

## 5. Architecture and working principles

```mermaid
%% C02-D05 How Linux decides whether an access is allowed
flowchart TD
    REQ["Process asks for an access<br/>open /srv/brewbase-shared/menu.txt for writing<br/>credentials: UID, GID, supplementary groups"]
    WALK{"1. Path walk<br/>x (search) on every directory<br/>/ → srv → brewbase-shared?"}
    MOUNT{"2. Filesystem and attributes<br/>read-only or noexec mount?<br/>immutable or append-only file?"}
    ROOT{"3. Is the process root<br/>(capability CAP_DAC_OVERRIDE)?"}
    OWNER{"4. Is the process UID<br/>the file's owner?"}
    NAMED{"5. Is there an ACL entry<br/>user:UID?"}
    GROUP{"6. Does any of the process's groups<br/>match the owning group or<br/>an ACL group entry?"}
    USEOWN["Use the owner bits (rwx)"]
    USENAMED["Use that entry, limited by the mask"]
    USEGROUP["Use the group or ACL group entries,<br/>limited by the mask"]
    USEOTHER["Use the other bits"]
    BITS{"Do the chosen bits include<br/>the requested r / w / x?"}
    MAC{"7. Security module<br/>SELinux (Rocky) or AppArmor (Ubuntu)<br/>allows this type or profile?"}
    OK["Access allowed"]
    DENY["Denied: EACCES<br/>Permission denied"]
    DENYP["Denied: EROFS or EPERM<br/>Read-only file system /<br/>Operation not permitted"]
    REQ --> WALK
    WALK -->|"missing x on a directory"| DENY
    WALK -->|"all directories searchable"| MOUNT
    MOUNT -->|"write to ro mount, or<br/>change to an immutable file"| DENYP
    MOUNT -->|"no restriction"| ROOT
    ROOT -->|"yes: skip 4-6<br/>(execute still needs one x bit)"| MAC
    ROOT -->|"no"| OWNER
    OWNER -->|"yes"| USEOWN
    OWNER -->|"no"| NAMED
    NAMED -->|"yes"| USENAMED
    NAMED -->|"no"| GROUP
    GROUP -->|"yes"| USEGROUP
    GROUP -->|"no"| USEOTHER
    USEOWN --> BITS
    USENAMED --> BITS
    USEGROUP --> BITS
    USEOTHER --> BITS
    BITS -->|"no"| DENY
    BITS -->|"yes"| MAC
    MAC -->|"denied by policy"| DENY
    MAC -->|"allowed"| OK
```

*Figure C02-D05: how the kernel decides whether a process may perform an access. The same picture is the diagnosis routine of C02-L08.*

1. **Path walk.** The kernel resolves the path one component at a time and needs search (`x`) permission on every directory it passes through, checked with the same owner/group/other logic below. A single missing `x` stops it with `Permission denied`.
2. **Filesystem and attributes.** Writes to a filesystem mounted read-only fail with `Read-only file system`; changes to a file with the immutable attribute fail with `Operation not permitted`, even for root. Executing from a `noexec` mount fails too (C02-L08).
3. **Root.** A process with root's capabilities skips the permission bits for reading and writing. For executing, at least one `x` bit must be set somewhere in the mode.
4. **Owner.** If the process's UID is the owner, only the owner bits count, even if they are weaker than the group's. A file `----rwx---` owned by Asha is unusable by Asha but usable by her group.
5. **Named user.** If an ACL names the process's UID, that entry is used, limited by the mask.
6. **Groups.** If the owning group or any named-group entry matches **any** of the process's groups, the union of the matching group entries is used, limited by the mask. If groups match but none grants the access, the answer is no: the kernel does **not** fall through to other.
7. **Other.** Only if nothing above matched.
8. **Security module.** If the permission bits allow the access, the Linux Security Module (SELinux on Rocky, AppArmor on Ubuntu) gets the final say and can still refuse. It can never grant what the bits refused. C02-L08 covers both.

The checks stop at the **first class that matches**. That is why a user can have less access than "other" (a file `---r--r--` owned by you is unreadable by you), and why "but everyone else can read it" is not evidence that a specific user can.

*Alt text: A decision flow. A process asks to open a path; the kernel first needs execute permission on every directory along the path, then refuses writes on read-only mounts or immutable files, then applies the classic owner, named-user ACL, group and other checks in that order, using only the first class that matches, and finally asks the security module (SELinux or AppArmor), which can still deny an access the file permissions allowed.*

## 6. Real-world engineering examples

**The release directory that only root could deploy.** A team deployed their web app by `rsync` as root into `/srv/app/releases/` and then restarted the service, which ran as the `app` user. Every release came out `root:root` with mode `644` files and `755` directories, so the service could read but not write its `cache/` folder and crashed at the first cache write. Someone ran `chmod -R 777 /srv/app` "to unblock the release". A security review later found the web upload feature could now overwrite the application's own code. The fix was an ownership plan written down in the deploy script: code `root:app 750/640` (the service may read but never modify its code), and only `cache/` and `uploads/` owned by `app` with `750`. The 777 tree was replaced by redeploying, not by trying to remember what each file's mode used to be.

**An auditor and a group that grew too large.** A finance analyst needed to read exported sales reports in an operations share. The quick fix was to add her to `ops`, which also gave her write access to scripts and the right to restart services through a sudo rule granted to `ops`. An access review six months later flagged it. The replacement was a named-user ACL with a matching default ACL on the reports directory only: one `getfacl` line documents the exception, and removing it is one `setfacl -x`.

**A setuid backup helper.** A legacy server had a small C program, setuid root, that copied a database dump into a backup directory. A pen test found it took the destination path from an environment variable, so any user could make it overwrite `/etc/shadow`. The helper was removed: the dump job became a systemd service running as a dedicated account that owns the backup directory, and the auditors added `find / -xdev -perm -4000` to the monthly baseline check to catch new setuid files.

## 7. Technical demonstration

Run these on **ubu1** as your admin account unless the heading says otherwise. The commands are identical on **rocky1**; differences are noted. Your sizes, dates, UIDs and inode numbers will differ, shown as `...` where they do not matter.

### 7.1 Read a permission string and stat (Ubuntu 24.04)

```bash
mkdir -p ~/l07 && cd ~/l07
touch plan.txt && mkdir drafts
umask
ls -ld plan.txt drafts
stat -c '%A %a %U:%G %n' plan.txt drafts
```

```text
0002
-rw-rw-r-- 1 admin admin    0 Nov 12 09:30 plan.txt
drwxrwxr-x 2 admin admin 4096 Nov 12 09:30 drafts
-rw-rw-r-- 664 admin:admin plan.txt
drwxrwxr-x 775 admin:admin drafts
```

- `umask` prints `0002` for a normal user on both distributions (section 4.6); root's is `0022`.
- `ls -ld` lists the directory itself instead of its content.
- `stat -c` with `%A` (string), `%a` (octal), `%U:%G` (names) is the fastest way to compare modes in scripts. On Rocky the `ls` lines end with `.` after the mode (an SELinux label is present).

### 7.2 chmod in both notations (Ubuntu 24.04)

```bash
chmod u=rw,g=r,o= plan.txt; stat -c '%A %a' plan.txt
chmod 750 drafts;           stat -c '%A %a' drafts
chmod g+w,o+r plan.txt;     stat -c '%A %a' plan.txt
chmod a-w plan.txt;         stat -c '%A %a' plan.txt
echo hi > plan.txt; echo "exit: $?"
```

```text
-rw-r----- 640
drwxr-x--- 750
-rw-rw-r-- 664
-r--r--r-- 444
-bash: plan.txt: Permission denied
exit: 1
```

Even the owner cannot write when the owner `w` bit is off. The owner can always put it back (`chmod u+w plan.txt`), because changing the mode is a right of ownership, not of the `w` bit.

### 7.3 r, w and x on a directory (Ubuntu 24.04)

```bash
chmod u+w plan.txt; echo "draft one" > drafts/one.txt
chmod u=r drafts;  ls drafts; cat drafts/one.txt
chmod u=x drafts;  ls drafts; cat drafts/one.txt
chmod u=rx drafts; rm drafts/one.txt
chmod u=rwx drafts; rm drafts/one.txt && echo removed
```

```text
ls: cannot access 'drafts/one.txt': Permission denied
one.txt
cat: drafts/one.txt: Permission denied
ls: cannot open directory 'drafts': Permission denied
draft one
rm: cannot remove 'drafts/one.txt': Permission denied
removed
```

Read the pairs: with only `r`, `ls` prints the name (the warning appears because Ubuntu's `ls` alias colours its output and so tries to stat each entry) but `cat` fails; with only `x`, `ls` fails but `cat` of a known name works; with `rx` but no `w`, you cannot delete; with `w` you can. This is table 4.4 in action.

### 7.4 Ownership and the umask (Ubuntu 24.04)

```bash
sudo groupadd -f ops                         # -f: no error if it already exists (C02-L06)
sudo chown root:ops drafts && ls -ld drafts
(umask 027; touch private.txt; mkdir privdir; stat -c '%a %n' private.txt privdir)
```

```text
drwxr-x--- 2 root ops 4096 Nov 12 09:41 drafts
640 private.txt
750 privdir
```

`drafts` kept its `750` mode from 7.3; only the owner and group changed. The parentheses run the commands in a subshell, so the umask change ends with them. `chown` needs `sudo` because you are giving the directory away.

### 7.5 A shared directory with setgid, sticky bit and ACLs (Ubuntu 24.04, also Rocky 9)

This is the lab's target, built step by step on a test path. It assumes users `asha` and `ravi` in group `ops` and `meera` and `tom` outside it; the lab's `setup.sh` creates them. To try it now: `sudo useradd -m asha` and so on, then `sudo usermod -aG ops asha` and `sudo usermod -aG ops ravi`.

```bash
sudo mkdir /srv/l07-team
sudo chown root:ops /srv/l07-team
sudo chmod 3770 /srv/l07-team                       # setgid + sticky + rwxrwx---
sudo setfacl -m u:meera:rx /srv/l07-team             # access ACL for the auditor
sudo setfacl -d -m g::rwx,u:meera:rx,o::--- /srv/l07-team   # defaults for new entries
ls -ld /srv/l07-team
getfacl /srv/l07-team
```

```text
drwxrws--T+ 2 root ops 4096 Nov 12 09:50 /srv/l07-team
getfacl: Removing leading '/' from absolute path names
# file: srv/l07-team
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

- `s` in the group position is setgid (group has `x`); `T` in the other position is sticky with no other `x`; `+` shows the ACL.
- `# flags: -st` repeats the special bits: no setuid, setgid, sticky.
- The first `setfacl -d` created the default ACL by copying the base entries and then applied the changes; `o::---` makes sure new entries give others nothing.

Now test it as four users. `runuser -u NAME -- COMMAND` (root only, hence `sudo`) runs one command as another user, a cleaner tool for tests than `su`:

```bash
sudo runuser -u asha -- bash -c 'umask 022; echo "espresso 2.40" > /srv/l07-team/menu.txt'
ls -l /srv/l07-team/menu.txt
sudo runuser -u ravi -- bash -c 'echo "flat white 3.10" >> /srv/l07-team/menu.txt' && echo "ravi edited"
sudo runuser -u ravi -- rm /srv/l07-team/menu.txt
sudo runuser -u meera -- cat /srv/l07-team/menu.txt
sudo runuser -u meera -- bash -c 'echo x >> /srv/l07-team/menu.txt'
sudo runuser -u tom -- ls /srv/l07-team
```

```text
-rw-rw----+ 1 asha ops 14 Nov 12 09:52 /srv/l07-team/menu.txt
ravi edited
rm: cannot remove '/srv/l07-team/menu.txt': Operation not permitted
espresso 2.40
flat white 3.10
bash: line 1: /srv/l07-team/menu.txt: Permission denied
ls: cannot open directory '/srv/l07-team': Permission denied
```

- Asha's umask was `022`, which would normally give `rw-r--r--`; the default ACL made the file `rw-rw----` and setgid made its group `ops`.
- Ravi may edit (group write) but not delete (sticky bit: `Operation not permitted`, a different error from `Permission denied`).
- Meera reads through her ACL entry, cannot write; Tom (other) cannot even list.

Clean up the demo: `sudo rm -r /srv/l07-team`.

**Rocky 9:** identical commands and results. When an ACL is present, `ls` prints `+` after the mode; the `.` that marks an SELinux label appears only on files without an ACL.

### 7.6 setuid files and capabilities (Ubuntu 24.04)

```bash
ls -l /usr/bin/passwd /etc/shadow
find /usr/bin /usr/sbin -xdev -perm -4000 -printf '%M %u %p\n' 2>/dev/null | head -n 5
getcap /usr/bin/ping
cp /usr/bin/sleep /tmp/l07-sleep
sudo setcap cap_net_bind_service=ep /tmp/l07-sleep && getcap /tmp/l07-sleep
rm /tmp/l07-sleep
```

```text
-rwsr-xr-x 1 root root   ... /usr/bin/passwd
-rw-r----- 1 root shadow ... /etc/shadow
-rwsr-xr-x root /usr/bin/passwd
-rwsr-xr-x root /usr/bin/sudo
...
/tmp/l07-sleep cap_net_bind_service=ep
```

- `-perm -4000` matches files with at least the setuid bit; `-xdev` stays on one filesystem. Your list and its order will differ; expect `passwd`, `sudo`, `su`, `mount`, `umount`, `chsh`, `chfn`, `gpasswd` and `newgrp` among them.
- `getcap /usr/bin/ping` prints `cap_net_raw=ep` on systems where `ping` uses raw sockets, or nothing where it uses unprivileged "ping sockets" instead. Both are normal; this is why you check rather than assume.
- The copy of `sleep` shows the output format; it does not need the capability, so the copy is deleted.

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_A_Shared_Directory_That_Stays_Safe/README.md`](../labs/LAB07_A_Shared_Directory_That_Stays_Safe/README.md). Summary:

- **Objective:** build `/srv/brewbase-shared` from a written access policy: `ops` creates and edits files that stay group-owned, nobody deletes another person's file, auditor `meera` has read-only access through an ACL, everyone else has none.
- **Environment and cost:** ubu1 (and optionally rocky1); free; about 45 minutes; needs `sudo`.
- **Setup:** `sudo bash setup.sh` creates the test accounts and group (only those that do not exist yet) and installs the `acl` tools if missing.
- **Validation:** `sudo bash check.sh` performs 12 operations as `asha`, `ravi`, `meera` and `tom` and checks each one succeeds or fails exactly as the policy says, plus ownership, mode and "nothing world-writable".
- **Cleanup:** `sudo bash cleanup.sh`, then `sudo bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser Linux terminal with the same four users, where you can build the directory and run the same checks without a VM.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Permission denied` reading a file that is `-rw-r--r--` | A directory on the path lacks `x` for you | `namei -l /full/path` (C02-L08) to find it; add `x` for the right class only |
| A user added to a group still gets `Permission denied` | Their session predates the change | Log out and in, or `newgrp GROUP`; check with `id` in the same shell |
| Team members cannot edit each other's new files | Files created `644` under personal umask, or group is the creator's private group | setgid on the directory and a default ACL `g::rwx`; fix existing files with `chgrp -R` and `chmod -R g+rwX` |
| A colleague deleted your file in a shared folder | No sticky bit | `chmod +t DIR` |
| `chmod g+w` "did nothing" for a named ACL user | You changed the mask, or the mask was already lower | `getfacl FILE` and read `#effective:`; `setfacl -m m::rwx FILE` if the policy allows |
| An ACL user lost write after someone ran `chmod 640` | `chmod` on a file with an ACL sets the mask from the group digit | Re-apply with `setfacl -m`; prefer `setfacl` for files with ACLs |
| ACLs disappeared after copying or restoring | `cp` without `-a`, `tar` without `--acls`, or a tool that ignores them | Use `cp -a`, `tar --acls --xattrs`, `rsync -aAX`; verify with `getfacl -R` |
| `chown: changing ownership ... Operation not permitted` | Only root can give a file away | Use `sudo`, and ask whether the ownership change is really needed |
| `chmod -R 755` made every data file executable | Octal applied to files and directories alike | Use `chmod -R u=rwX,g=rX,o=` or `find -type d`/`-type f` with separate modes |
| `rm: ... Operation not permitted` for a file you can write | Sticky directory, and you are not the owner; or immutable attribute (C02-L08) | Ask the owner, or check `lsattr` |

**Recursive changes are dangerous.** `chown -R` and `chmod -R` follow no undo. Before running one: check the exact path (`ls -ld PATH`), never run them on `/`, `/etc`, `/usr` or a home directory "to see what happens", and prefer `find PATH -type d -exec chmod 750 {} +` / `-type f ... 640` so files and directories get different modes. A recursive `chown` of a path that contains a symbolic link to `/` was a classic way to break a server; GNU `chown -R` does not follow symlinks by default (`-P`), which is another reason not to add `-L`.

**Security mistakes to avoid:** 777 or `o+w` anywhere (section 4.8); setuid on your own programs; adding people to powerful groups (`sudo`, `wheel`, `adm`, `docker`) to solve a file-access problem; private keys or `.env` files more open than `600`/`640`.

## 10. Best practices

- **Write the policy first** as a table: identity, path, access. Then choose the mechanism per line (owner, group, setgid, sticky, ACL). The lab's README is an example.
- **Groups for roles, ACLs for exceptions.** Document every ACL exception and review it, because `ls -l` shows only `+`.
- **Services own only what they write.** Code and configuration belong to root (or a deploy account) and are readable by the service's group; only data, cache and log directories belong to the service account.
- **Set modes on creation** with `install -m 640 -o root -g app src dest` or `install -d -m 2770 -g ops DIR` instead of "create, then fix".
- **Restrictive defaults for services**: `UMask=0027` in unit files (C02-L11) and `027` for administrative scripts that create files.
- **Audit regularly**: `find / -xdev -perm -0002 -type f` (world-writable files), `-perm -4000` (setuid), `getcap -r /`, and `find /srv -nouser -o -nogroup` (orphaned files).
- **Verify by testing as the user**, not by reading modes: `sudo runuser -u NAME -- test -r FILE && echo yes`.

## 11. Knowledge check

1. **(Multiple choice)** A directory has mode `drwxr-x--x`, owner `root`, group `ops`. Tom is not in `ops`. What can Tom do?
   a) List the directory b) Create a file in it c) Open a file inside whose name he knows, if the file's own permissions allow d) Nothing at all
2. **(Output interpretation)** What does `-rwxr-s--- 1 root brewbase ... /opt/brewbase/bin/report` allow, and what is the `s`?
3. **(Conceptual)** Explain why a user who has `rw-` on a file may still be unable to delete it, and why another user with only `r--` on the same file may be able to delete it.
4. **(Practical)** Write the `chmod` command, in octal and in symbolic form, that sets a configuration file to: owner read and write, group read, others nothing.
5. **(Calculation)** A service runs with `UMask=0027` and creates a log file (requested mode `666`) and a directory (requested `777`). What modes do they get? Show the working.
6. **(Scenario)** In `/srv/brewbase-shared` (mode `3770`, group `ops`, default ACL `g::rwx`), Ravi complains that he cannot delete a stale file Asha created. Is the system working as intended? What should happen instead?
7. **(Conceptual)** A file shows `-rw-r-----+` and `getfacl` prints `user:meera:rw-   #effective:r--`. What limits Meera, and which command caused it most likely?
8. **(Scenario)** A contractor needs read access to `/srv/brewbase/exports` for three months. Would you use a group or an ACL, and how will you make sure files created next month are readable too?
9. **(Conceptual)** Why is `cap_net_bind_service=ep` on a program safer than making it setuid root?
10. **(Scenario)** A developer says "the web app could not write its cache, so I ran `chmod -R 777 /srv/app`". List three risks this created and the least-privilege fix.

Answers with explanations: [`../exercises/L07_answers.md`](../exercises/L07_answers.md)

## 12. Practical assignment

**Design and build access for the Brewbase reporting tree.** On ubu1, Brewbase needs `/srv/brewbase-reports` with this written policy:

| Identity | Access |
|---|---|
| Service account `brewbase` (C02-L06; create it with `useradd -r -s /usr/sbin/nologin brewbase` if missing) | Creates report files in `daily/`; must not be able to change `templates/` |
| Group `ops` | Reads everything; may edit files in `templates/`; may not delete files they do not own in `templates/` |
| User `meera` | Reads `daily/` only, including future reports; nothing in `templates/` |
| Everyone else | No access to anything under `/srv/brewbase-reports` |

**Deliverables:**

1. The commands you ran, in a script `reports-access.sh` that can be run again safely (use `install -d`, `chown`, `chmod`, `setfacl`).
2. A table, written by you, mapping each policy line to the mechanism you chose and why (group or ACL, which special bit).
3. Proof: the output of `ls -ld`, `getfacl` for both subdirectories, and at least eight `runuser` tests (four that must succeed, four that must fail) with their results.

**Acceptance criteria:**

- Every test matches the policy, including a report created by `brewbase` with `umask 077` being readable by `ops` and `meera`. (Hint: think about what a default ACL does to the umask.)
- No file or directory under `/srv/brewbase-reports` is accessible to others, and nothing is world-writable.
- `meera` is not added to any group; `brewbase` is not added to `ops`.
- Running the script twice gives the same result and no errors.

Hints (open only after a real attempt): [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Reference solution (open last): [`../exercises/L07_solution.md`](../exercises/L07_solution.md)

## 13. Lesson summary

- Every access is made by a **process** with a UID, a GID and supplementary groups; group changes reach a process only after a new login.
- `ls -l` shows type, then **user, group, other** triplets; on files `r`/`w`/`x` mean read, change, run; on directories they mean **list, create/delete entries, traverse**. Every directory on a path needs `x`.
- `chmod` takes **symbolic** (`g+w`, `o=`) or **octal** (`640`, `750`) modes; `chown user:group` changes ownership (root only); the **umask** removes bits from new files' modes.
- **setuid** runs a program as its owner (audit these); **setgid** on a directory keeps new files in the team's group; the **sticky** bit stops users deleting each other's files.
- **ACLs** add named users and groups, limited by the **mask**; **default ACLs** on a directory set new files' permissions and override the umask. Groups for roles, ACLs for exceptions.
- The kernel stops at the **first matching class** (owner, named user, groups, other), then lets SELinux or AppArmor veto.
- **777 is never the fix:** find which identity needs which access to which path, and grant exactly that. **File capabilities** grant one root power instead of all of them.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line](https://linuxcommand.org/) (William Shotts): the "Permissions" chapter is a gentle second explanation with more exercises.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "File permissions and attributes" and "Access Control Lists" pages are concise, distribution-neutral references.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the "Managing file system permissions" guide for RHEL 9 covers the same tools on the Rocky side.
- [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) (OverTheWire): several early levels are permission and ownership puzzles over SSH.
