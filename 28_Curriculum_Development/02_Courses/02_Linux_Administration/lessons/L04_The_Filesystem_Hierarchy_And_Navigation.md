---
id: C02-L04
course: C02
module: C02-M2
title: The filesystem hierarchy and navigation
level: beginner
type: hands-on
estimated_minutes: 90
prerequisites: [C02-L03, C01-L07]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02)", "rocky1: Rocky Linux 9 (C02-L02)", "coreutils 9.4 on Ubuntu, 8.32 on Rocky (ls, stat, df, pwd, readlink)", "util-linux (findmnt, lsblk)", "tree (installed in C02-LAB02)", "file"]
diagrams: [C02-D03]
labs: [C02-LAB04]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# The filesystem hierarchy and navigation

## 1. Lesson introduction

A ticket arrives: "brewbase-web stopped writing logs and the disk alert fired on ubu1". To act on it you need to know, without searching, where an application's logs go, where its configuration lives, which disk those directories are on, and whether "the disk" in the alert is the one holding them. On rocky1 the same service writes to different file names. And when you look for the process that holds the log open, the answer is in a directory, `/proc`, that does not exist on any disk at all.

Every Linux system arranges its files in one tree with agreed purposes for each top-level directory. Once you know the plan, you can predict where almost anything is on a server you have never seen, read a long listing at a glance, and tell which device or virtual filesystem a path really lives on. That is what this lesson teaches, on both families side by side.

**The problem this lesson solves:** without a mental map of the hierarchy, administrators waste time hunting for files, edit the wrong copy of a configuration, fill the wrong disk and misread what `ls -l` is telling them. With the map, location becomes something you predict and then confirm.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain files, directories, absolute and relative paths, hidden files, and that Linux has one tree with filesystems mounted into it | [C01-L07 Files and filesystems](../../01_IT_Fundamentals/lessons/L07_Files_And_Filesystems.md), sections 4.1-4.3, 4.6 and 4.8 |
| Read file metadata in outline (owner, size, timestamps, permissions) | C01-L07 section 4.7 |
| Work at the shell: command syntax, `man`, completion, history | [C02-L03](L03_The_Terminal_And_The_Shell.md) |

**Refresher (from C01-L07).** An **absolute path** starts at the root, `/`, and means the same thing wherever you are (`/etc/hostname`). A **relative path** starts from the current working directory (`../log/syslog`). `.` is the current directory, `..` its parent, and `~` is the shell's shorthand for your home directory. Linux has **one** directory tree; every disk, partition or virtual filesystem is attached to it at a **mount point**, rather than getting a drive letter.

**Self-check:**
1. From `/var/log`, what is the relative path to `/var/lib/dpkg`?
2. What does a leading dot in a file name do, and what does it not do?
3. What is a mount point?

Answers: (1) `../lib/dpkg`. (2) It hides the file from a plain `ls`; it gives no protection. (3) A directory where a filesystem is attached to the tree, so that its contents appear under that directory.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the purpose of the main directories of the Filesystem Hierarchy Standard and **predict** where a given kind of file will be found, on Ubuntu and on Rocky Linux.
2. **Navigate** with absolute and relative paths (`cd`, `cd -`, `cd ~`, `pwd`) and **read** long listings, including hidden files and the file-type character.
3. **Explain** inodes and the "everything is a file" model, including the virtual filesystems `/proc`, `/sys` and `/dev`, and **inspect** them with `ls -i` and `stat`.
4. **List** mounted filesystems and **identify** which device or filesystem holds a given directory with `findmnt` and `df`.

## 4. Conceptual explanation

### 4.1 One tree, with a plan: the Filesystem Hierarchy Standard

The **Filesystem Hierarchy Standard (FHS)**, maintained by the Linux Foundation (version 3.0, 2015), describes what each top-level directory is for. Distributions follow it closely, with small, documented differences. `man 7 hier` on your server describes the layout it uses. The directories you will use every week:

| Directory | Purpose | Typical contents | You go there to... |
|---|---|---|---|
| `/` | The root of the whole tree | Only the directories below | Start an absolute path |
| `/etc` | **Host-specific configuration**, plain text | `hostname`, `hosts`, `passwd`, `ssh/sshd_config`, `fstab`, `sudoers.d/` | Read or change how the system and its services behave |
| `/var` | **Variable data**: things that change while the system runs | `log/` (logs), `lib/` (application state, package databases), `cache/`, `spool/` (queues), `tmp/` | Read logs, find a database's files, free disk space |
| `/home` | Ordinary users' home directories | `/home/learner` | Keep your own files |
| `/root` | The root user's home directory (not inside `/home`, so it is available even if `/home` is a separate filesystem that failed to mount) | root's shell history and files | Rarely: you use `sudo` instead |
| `/usr` | **Installed software and read-only data**, shared by all users | `bin/` (commands), `sbin/` (admin commands), `lib/` (libraries), `share/` (documentation, man pages), `local/` | Find programs and their documentation |
| `/usr/local` | Software installed **by the local administrator**, outside the package manager | `/usr/local/bin/backup-tool` | Install your own scripts and tools |
| `/opt` | Self-contained **add-on software** packages, often from vendors | `/opt/vendor-agent/` | Find third-party applications that bring their own directory tree |
| `/srv` | **Data served by this system** (web content, files, repositories) | `/srv/brewbase-web/` (C02-LAB05) | Keep a site's or service's data |
| `/tmp` | Temporary files for any user; may be emptied at boot or after some days | Short-lived scratch files | Nothing you need to keep |
| `/boot` | Files needed to **start** the system: kernel, initial RAM disk, boot loader configuration | `vmlinuz-6.8.0-87-generic`, `initrd.img-...`, `grub/` | Check installed kernels (C02-L23) |
| `/run` | **Runtime state** since this boot, in memory (`tmpfs`), lost at shutdown | PID files, sockets, `/run/user/1000` | Find sockets and lock files of running services |
| `/mnt`, `/media` | Mount points: `/mnt` for temporary manual mounts, `/media` for removable media | `/media/learner/USBSTICK` | Attach a disk by hand (C02-L14) |
| `/dev` | **Device files**: the kernel's devices as files | `sda`, `null`, `tty1`, `urandom` | Name a disk or terminal |
| `/proc` | **Virtual**: processes and kernel state, generated on the fly | `/proc/1/`, `/proc/meminfo`, `/proc/cpuinfo` | Inspect processes and kernel settings |
| `/sys` | **Virtual**: devices, drivers and kernel objects | `/sys/class/net/`, `/sys/block/` | Inspect hardware and driver settings |

Two useful ways to think about the plan:

- **Static versus variable.** `/usr` and `/boot` change only when software is installed or updated; `/var`, `/tmp` and `/run` change constantly. That is why `/var` (or `/var/log`) is often a separate filesystem on production servers: a runaway log can fill `/var` without stopping the whole system.
- **Configuration versus code versus data.** A service's program is in `/usr/bin` or `/usr/sbin`, its configuration in `/etc/<service>/`, its state in `/var/lib/<service>/`, its logs in `/var/log/` and its runtime files in `/run/<service>/`. Once you know this pattern you can guess the paths of a service you have never used, then confirm them.

### 4.2 The `/usr` merge: why `/bin` is a link

Historically `/bin`, `/sbin` and `/lib` held the minimum needed to boot, separate from the rest of the software in `/usr`, so that `/usr` could live on another disk mounted later. Modern systems mount everything early, and the split caused more problems than it solved. Both course distributions have completed the **`/usr` merge**: `/bin`, `/sbin`, `/lib` and `/lib64` are **symbolic links** into `/usr`.

```text
/bin   -> usr/bin        /sbin  -> usr/sbin
/lib   -> usr/lib        /lib64 -> usr/lib64
```

So `/bin/bash` and `/usr/bin/bash` are the same file reached by two paths, and `/etc/shells` lists both. RHEL (and therefore Rocky) merged in RHEL 7; Ubuntu installs have been merged for several releases, and on Ubuntu 24.04 you will also see empty marker directories such as `bin.usr-is-merged` in `/`, left by the transition. When an old script or tutorial says `/sbin/ip`, it still works through the link.

### 4.3 Everything is a file (almost)

Linux presents many things that are not stored data through the same interface as files: you open them, read and write bytes, and close them, with the same tools and the same permission checks. The kernel distinguishes seven **file types**, and `ls -l` shows the type as the first character of each line:

| Character | Type | Example | What it is |
|---|---|---|---|
| `-` | Regular file | `/etc/hostname` | Ordinary data: text, programs, images |
| `d` | Directory | `/etc` | A list of names, each pointing to an inode (section 4.5) |
| `l` | Symbolic link | `/bin -> usr/bin` | A small file containing a path to another file |
| `b` | Block device | `/dev/sda`, `/dev/dm-0` | A device read and written in blocks: disks and volumes |
| `c` | Character device | `/dev/null`, `/dev/tty1`, `/dev/urandom` | A device that streams bytes: terminals, random numbers, the "black hole" |
| `s` | Socket | `/run/systemd/journal/socket` | An endpoint processes on the same machine use to talk to each other |
| `p` | Named pipe (FIFO) | (rare; made with `mkfifo`) | A one-way channel: one process writes, another reads |

The **virtual filesystems** take the idea furthest. Their "files" are not on any disk; the kernel generates their contents when you read them:

- **`/proc`** (the `proc` filesystem) has one directory per running process, named by PID: `/proc/1342/status` describes process 1342, `/proc/1342/cmdline` its command line. `/proc/self` is a link that always points to the directory of *the process reading it*. Kernel-wide information sits beside them: `/proc/meminfo`, `/proc/cpuinfo`, `/proc/uptime`. Tools such as `ps`, `top` and `free` simply read these files (C02-L10, C02-L16).
- **`/sys`** (the `sysfs` filesystem) describes devices and drivers: `/sys/class/net/` has one entry per network interface, `/sys/block/` one per block device.
- **`/dev`** (the `devtmpfs` filesystem, managed by `udev`) holds the device files. `/dev/null` discards everything written to it and returns nothing when read; `/dev/zero` returns endless zero bytes; `/dev/urandom` returns random bytes.

Because these are files, ordinary tools work on them: `cat /proc/uptime`, `ls /sys/class/net`, `echo test > /dev/null`. Sizes reported for `/proc` files are usually 0, because the content does not exist until it is read.


### 4.4 Moving around: `pwd`, `cd` and `ls`

| Command | Effect |
|---|---|
| `pwd` | Print the working directory (absolute path) |
| `cd /var/log` | Go to an absolute path |
| `cd ../lib` | Go to a relative path (up one, then into `lib`) |
| `cd` or `cd ~` | Go to your home directory |
| `cd -` | Go back to the **previous** directory (and print it); press again to toggle between two places |
| `cd ~asha` | Go to user `asha`'s home directory (if you are allowed to enter it) |

`ls` lists a directory. The options you will use daily:

| Option | Meaning |
|---|---|
| `-l` | Long listing: one line per entry with type, permissions, links, owner, group, size, time, name |
| `-a` | All entries, including hidden ones (names starting with `.`) and `.` and `..` themselves; `-A` is the same without `.` and `..` |
| `-h` | Human-readable sizes (`4.0K`, `12M`) with `-l` |
| `-d` | List a directory itself, not its contents (`ls -ld /tmp`) |
| `-i` | Show each entry's inode number (section 4.6) |
| `-t`, `-S`, `-r` | Sort by time or size; reverse the order |
| `-R` | Recurse into subdirectories (prefer `tree` or `find`) |
| `-F` | Append a marker showing the type: `/` directory, `@` link, `*` executable, `=` socket, `\|` pipe |

`tree` draws the hierarchy: `tree -L 2 /etc/ssh` (two levels deep), `tree -d` (directories only), `tree -a` (include hidden). It is not installed by default on either distribution; C02-LAB02 added it.

### 4.5 Reading a long listing

```text
-rw-r--r--  1 root    root      5 Nov 12 08:55 /etc/hostname
drwxr-xr-x  4 root    root   4096 Nov 12 08:57 /etc/ssh
lrwxrwxrwx  1 root    root     21 Apr 22  2024 /etc/os-release -> ../usr/lib/os-release
-rw-r-----  1 syslog  adm  148213 Nov 12 09:30 /var/log/syslog
crw-rw-rw-  1 root    root   1, 3 Nov 12 08:54 /dev/null
brw-rw----  1 root    disk   8, 0 Nov 12 08:54 /dev/sda
│└──┬────┘  │ │       │       │    │            └ name (and -> target for a link)
│   │       │ owner   group   size  modification time
│   │       └ link count (for a directory: how many names refer to it)
│   └ permissions: user, group, others (C02-L07)
└ file type (section 4.3)
```

- For **devices** the size column shows two numbers, the **major** and **minor** device numbers (`1, 3`), which tell the kernel which driver and which device the file stands for.
- For **symbolic links** the size is the length of the target path (`../usr/lib/os-release` is 21 characters), and the permissions shown (`rwxrwxrwx`) are not used; the target's permissions apply.
- Times older than about six months are shown with the year instead of the time of day (`Apr 22  2024`).
- **Directories** show 4096 on ext4 (one block holding the list of names), not the size of their contents; `du -sh dir` measures contents (C02-L17).

`stat` shows the same metadata in full, including all three timestamps (access, modify, change) and the inode number.

### 4.6 Inodes: where a file's metadata lives

On Linux filesystems such as ext4 and XFS, every file and directory has an **inode** (index node): a record holding the file's **type, permissions, owner and group, size, timestamps, link count and the locations of its data blocks**. What the inode does **not** hold is the file's **name**. Names live in **directories**: a directory is a list of entries, each pairing a name with an inode number.

```text
directory /etc        inode 1179923
  hostname → 1179923  ─────────────►  type: regular, mode 0644, owner root:root,
  hosts    → 1179925                  size 5, mtime ..., link count 1, data blocks → "ubu1\n"
```

Consequences you will rely on:

- **Renaming or moving a file within one filesystem only changes a directory entry**: the inode, data and inode number stay the same. That is why `mv` of a 10 GB file inside one filesystem is instant (C01-L07 showed this with `ls -i`).
- **One inode can have several names** (hard links, C02-L05). The link count in `ls -l` says how many. The data is freed only when the last name is removed *and* no process still has the file open, which is why deleting a log that a service is writing does not free space until the service closes it (C02-L17).
- **A filesystem can run out of inodes before it runs out of space.** Millions of tiny files (session files, mail queues, cache entries) use up the inode table: `df -i` shows inode use, and "No space left on device" with free space in `df -h` is the classic symptom (C02-L17).
- **Inode numbers are unique only within one filesystem.** The same number on two filesystems refers to two different files; `stat` shows the *device* next to the inode for that reason.

### 4.7 Which filesystem is this path on? `findmnt` and `df`

Every path belongs to exactly one mounted filesystem: the one mounted at the **longest matching mount point** above it. If `/var/log` is a separate mount, `/var/log/syslog` is on it; if not, it is on whatever holds `/var`, or finally `/`.

- **`findmnt`** prints the mount table as a tree: target (mount point), source (device), filesystem type and options. `findmnt /` shows just the root; **`findmnt -T /var/log`** (`--target`) shows the filesystem that *contains* a path, even if the path is not itself a mount point. `findmnt -t ext4,xfs` lists only real disk filesystems, hiding the dozens of virtual ones.
- **`df -hT path`** shows the filesystem holding `path`, its type and its size, used and available space in human-readable units. With no path it lists every mounted filesystem; `df -hT -x tmpfs -x devtmpfs` hides the in-memory ones.
- **`lsblk`** (C02-L02, and fully in C02-L14) shows the disk side: disks, partitions and LVM volumes, and where each is mounted.

On ubu1, `/` comes from `/dev/mapper/ubuntu--vg-ubuntu--lv` (ext4, the LVM volume from C02-L02) and `/boot` from `/dev/sda2`. On rocky1, `/` comes from `/dev/mapper/rl-root` (XFS) and `/boot` from `/dev/sda1`. `/proc`, `/sys`, `/dev` and `/run` come from no disk at all: their source is the name of the virtual filesystem (`proc`, `sysfs`, `udev` or `devtmpfs`, `tmpfs`).

### 4.8 The same plan, two families: Ubuntu and Rocky differences

The FHS is shared; distributions fill it slightly differently. The differences that matter most in this course:

| What | Ubuntu 24.04 (ubu1) | Rocky Linux 9 (rocky1) |
|---|---|---|
| General system log (text) | `/var/log/syslog` (owner `syslog`, group `adm`) | `/var/log/messages` (owner `root`) |
| Authentication log | `/var/log/auth.log` | `/var/log/secure` |
| Journal (both also keep it) | `/var/log/journal/` | `/var/log/journal/` (C02-L12) |
| Package cache and database | `/var/cache/apt/`, `/var/lib/dpkg/` | `/var/cache/dnf/`, `/var/lib/rpm/` |
| Network configuration | `/etc/netplan/*.yaml` | `/etc/NetworkManager/system-connections/` |
| Service defaults files | `/etc/default/<name>` | `/etc/sysconfig/<name>` |
| Apache web server configuration | `/etc/apache2/` | `/etc/httpd/` |
| Mandatory access control | AppArmor, `/etc/apparmor.d/` | SELinux, `/etc/selinux/` |
| Root filesystem type | ext4 | XFS |
| Extra top-level entries | `/snap` (snap packages), `/swap.img` (swap file), `*.usr-is-merged` markers | `/afs` (an empty, historical mount point) |

When a tutorial names a path that does not exist on your server, check this table first: it is usually a family difference, not a missing package.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| FHS | The standard describing what each top-level directory is for | A filesystem type such as ext4 |
| `/etc` | Host-specific configuration | `/usr/share` (shared, read-only data that ships with packages) |
| `/var` | Data that changes while the system runs: logs, state, caches, queues | `/tmp` (scratch space that may be deleted) |
| `/usr` merge | `/bin`, `/sbin`, `/lib` are links into `/usr` | Two separate copies of each command |
| Inode | Record of a file's metadata and data location, identified by a number | The file's name (stored in the directory) |
| Device file | A file in `/dev` through which programs talk to a device | The device itself |
| Virtual filesystem | A filesystem whose content the kernel generates (`proc`, `sysfs`, `tmpfs`) | A disk filesystem |
| Mount point | Directory where a filesystem is attached | The device that holds the filesystem |
| Symbolic link | A file containing a path to another file | A hard link (another name for the same inode, C02-L05) |
| Working directory | The directory relative paths start from (`pwd`) | Your home directory |

## 5. Architecture and working principles

```mermaid
%% C02-D03 The Linux filesystem hierarchy with purposes
flowchart TB
    ROOT["/ (root of the single tree)"]
    subgraph CFG["Configuration"]
      ETC["/etc<br/>host configuration, text files"]
    end
    subgraph SW["Installed software (static)"]
      USR["/usr<br/>bin, sbin, lib, share"]
      LOCAL["/usr/local<br/>admin-installed tools"]
      OPT["/opt<br/>self-contained add-ons"]
      BOOT["/boot<br/>kernel, initramfs, GRUB"]
      LINKS["/bin /sbin /lib /lib64<br/>symlinks into /usr"]
    end
    subgraph DATA["Data that changes (variable)"]
      VAR["/var<br/>log, lib, cache, spool"]
      SRV["/srv<br/>data this server serves"]
      HOME["/home and /root<br/>users' files"]
      TMP["/tmp<br/>scratch, may be cleaned"]
    end
    subgraph VIRT["Virtual: made by the kernel, not on disk"]
      PROC["/proc<br/>processes, kernel state"]
      SYS["/sys<br/>devices, drivers"]
      DEV["/dev<br/>device files"]
      RUN["/run<br/>runtime state, tmpfs"]
    end
    MNT["/mnt and /media<br/>mount points for other filesystems"]
    ROOT --> ETC
    ROOT --> USR
    USR --> LOCAL
    ROOT --> OPT
    ROOT --> BOOT
    ROOT -.-> LINKS
    LINKS -.-> USR
    ROOT --> VAR
    ROOT --> SRV
    ROOT --> HOME
    ROOT --> TMP
    ROOT --> PROC
    ROOT --> SYS
    ROOT --> DEV
    ROOT --> RUN
    ROOT --> MNT
```

*Figure C02-D03: the Linux filesystem hierarchy, grouped by purpose. Solid arrows are real directories; dotted arrows show the `/usr`-merge links.*

1. Everything hangs from one root, `/`. Each top-level directory has one job, and the jobs fall into four groups.
2. **Configuration** lives in `/etc`: small text files you edit (and back up before editing).
3. **Installed software** lives under `/usr` (from packages), `/usr/local` and `/opt` (installed by hand or by vendors), plus `/boot` for what starts the system. The old top-level `/bin`, `/sbin` and `/lib` are now only links into `/usr`.
4. **Changing data** lives in `/var` (logs, state, caches), `/srv` (what the server serves), `/home` and `/root` (people's files) and `/tmp` (scratch). These are the directories that grow and fill disks.
5. **Virtual filesystems** (`/proc`, `/sys`, `/dev`, `/run`) are created by the kernel and systemd at boot. They take no disk space and vanish at shutdown, but you read them like ordinary files.
6. `/mnt` and `/media` are where you attach other filesystems by hand or for removable media.

*Alt text: A tree diagram. The root directory branches into four groups: configuration (/etc); installed software (/usr with /usr/local, /opt, /boot, and the symlinks /bin, /sbin, /lib and /lib64 pointing into /usr); changing data (/var, /srv, /home and /root, /tmp); and virtual filesystems made by the kernel (/proc, /sys, /dev, /run). /mnt and /media are mount points for other filesystems.*

**How a path is resolved.** When a program opens `/var/log/syslog`, the kernel starts at the root directory's inode, looks up `var` in it, follows that entry to the `var` directory's inode, looks up `log`, and so on until it reaches the inode for `syslog`. At each step it checks that the process may *search* that directory (the `x` permission on directories, C02-L07). If an intermediate directory is a **mount point**, the lookup continues in the root directory of the filesystem mounted there. If a component is a **symbolic link**, the kernel reads the path stored in the link and continues from there (`/bin/bash` → `/usr/bin/bash`). If any component is missing, the result is `No such file or directory`; if a search is refused, `Permission denied`.

**Why the layout matters operationally.** Because purposes are grouped, so are risks: a full `/var` stops logging and databases but leaves the system bootable; a corrupted `/etc` file can stop a service from starting; anything in `/run` or `/tmp` may disappear at reboot. Experienced administrators back up `/etc` and the important parts of `/var/lib` and `/srv`, monitor free space on whatever holds `/var`, and never keep anything important in `/tmp`.

## 6. Real-world engineering examples

**The configuration nobody could find.** A team inherits a server running a reporting tool. The documentation is lost. Using the pattern from section 4.1, an engineer checks `/etc/reporting/` (nothing), then lists the running process's command line in `/proc/<pid>/cmdline`, which shows `--config /opt/reporting/conf/app.ini`. The vendor installed everything under `/opt`, as the FHS intends for self-contained add-ons. Five minutes, no guessing.

**The "full disk" that was the wrong disk.** An alert says `/` is 92% full on a Rocky server. Someone starts deleting old files in `/home`. A colleague runs `findmnt -T /var/log` and `df -hT /var/log`: on this server `/var` is a separate XFS filesystem, and the alert came from the root filesystem only because a misconfigured application wrote its cache to `/opt/app/cache` instead of `/var/cache/app`. Knowing which filesystem holds a path turned a random clean-up into a precise fix.

**Two families, one runbook.** An operations team writes a runbook step "check the system log for errors after the change". On its Ubuntu servers that is `/var/log/syslog`; on its RHEL servers `/var/log/messages`; on both, `journalctl` works. The runbook now says `journalctl -p err --since "-10 min"` (C02-L12) and lists both file names as fallbacks: a small example of writing instructions that work across families.

## 7. Technical demonstration

Run these on **ubu1** as `learner`, then repeat the marked ones on **rocky1**. Nothing here changes the system. Inode numbers, times, sizes and PIDs on your servers will differ.

### 7.1 The top of the tree and the `/usr` merge

```bash
# ubu1
ls -ld /bin /sbin /lib /usr/bin /tmp /proc /run
readlink -f /bin/bash
```

```text
lrwxrwxrwx   1 root root     7 Apr 22  2024 /bin -> usr/bin
lrwxrwxrwx   1 root root     7 Apr 22  2024 /lib -> usr/lib
dr-xr-xr-x 191 root root     0 Nov 12 08:54 /proc
drwxr-xr-x  29 root root   900 Nov 12 09:02 /run
lrwxrwxrwx   1 root root     8 Apr 22  2024 /sbin -> usr/sbin
drwxrwxrwt  12 root root  4096 Nov 12 09:10 /tmp
drwxr-xr-x   2 root root 36864 Nov 12 08:57 /usr/bin
/usr/bin/bash
```

- `ls -d` lists the directories themselves; `ls` sorts its arguments by name.
- `/bin`, `/lib` and `/sbin` are links (`l`), with their targets after `->`. `readlink -f` follows every link and prints the final real path.
- `/proc` has size 0 and a link count that grows with the number of processes; `/run` reports its size from `tmpfs`; `/tmp`'s permissions end in `t`, the sticky bit that stops users deleting each other's files (C02-L07).

```bash
ls /
```

On ubu1 you also see `snap`, `swap.img`, `lost+found` and the three `*.usr-is-merged` directories; on rocky1 you see `afs` and no `snap` or swap file (Rocky's swap is an LVM volume).

### 7.2 Moving around

```bash
cd /var/log
pwd
cd ../lib/apt
pwd
cd -
cd
pwd
tree -L 1 /etc/ssh
```

```text
/var/log
/var/lib/apt
/var/log
/home/learner
/etc/ssh
├── moduli
├── ssh_config
├── ssh_config.d
├── ssh_host_ecdsa_key
├── ssh_host_ecdsa_key.pub
├── ssh_host_ed25519_key
├── ssh_host_ed25519_key.pub
├── ssh_host_rsa_key
├── ssh_host_rsa_key.pub
├── ssh_import_id
├── sshd_config
└── sshd_config.d

2 directories, 10 files
```

`cd -` printed `/var/log` because it returns to the previous directory and tells you where you are. `cd` alone went home. The `tree` output shows the SSH client configuration (`ssh_config`), the server configuration (`sshd_config`), drop-in directories (`*.d`, C02-L06 uses the same idea for sudo) and the server's host keys, which you met as the fingerprint in C02-L02, and Ubuntu's `ssh_import_id` settings for importing keys from GitHub or Launchpad. (On Rocky, `/var/lib/apt` does not exist; try `/var/lib/rpm`.)

### 7.3 Inodes and `stat`

```bash
ls -li /etc/hostname /etc/hosts
stat /etc/hostname
df -i /
```

```text
1179923 -rw-r--r-- 1 root root   5 Nov 12 08:55 /etc/hostname
1179925 -rw-r--r-- 1 root root 221 Nov 12 08:55 /etc/hosts
  File: /etc/hostname
  Size: 5         	Blocks: 8          IO Block: 4096   regular file
Device: 252,0	Inode: 1179923     Links: 1
Access: (0644/-rw-r--r--)  Uid: (    0/    root)   Gid: (    0/    root)
Access: 2026-11-12 09:14:02.118306455 +0000
Modify: 2026-11-12 08:55:41.312094117 +0000
Change: 2026-11-12 08:55:41.312094117 +0000
 Birth: 2026-11-12 08:55:41.312094117 +0000
Filesystem                        Inodes IUsed  IFree IUse% Mounted on
/dev/mapper/ubuntu--vg-ubuntu--lv 753664 98522 655142   14% /
```

- The first column of `ls -i` is the inode number; `stat` shows it with everything else the inode stores. `/etc/hostname` holds 5 bytes (`ubu1` plus a newline) but occupies 8 blocks of 512 bytes (one 4 KiB filesystem block).
- `Device: 252,0` is the major and minor number of the device holding the file: 252 is device-mapper, so this is the LVM volume.
- The four times: **Access** (last read), **Modify** (content changed), **Change** (metadata changed: permissions, owner, name, link count) and **Birth** (created; ext4 and XFS record it).
- `df -i` counts inodes instead of bytes: 14% used.

### 7.4 "Everything is a file": devices, sockets and `/proc`

```bash
ls -l /dev/null /dev/sda /dev/tty2 /dev/mapper/ubuntu--vg-ubuntu--lv
ls -l /run/systemd/journal/stdout
head -n 6 /proc/self/status
cat /proc/uptime
ls /sys/class/net
```

```text
lrwxrwxrwx 1 root root       7 Nov 12 08:54 /dev/mapper/ubuntu--vg-ubuntu--lv -> ../dm-0
crw-rw-rw- 1 root root    1, 3 Nov 12 08:54 /dev/null
brw-rw---- 1 root disk    8, 0 Nov 12 08:54 /dev/sda
crw--w---- 1 root tty     4, 2 Nov 12 08:54 /dev/tty2
srw-rw-rw- 1 root root       0 Nov 12 08:54 /run/systemd/journal/stdout
Name:	head
Umask:	0002
State:	R (running)
Tgid:	2481
Ngid:	0
Pid:	2481
4127.53 7980.11
enp0s3  enp0s8  lo
```

- Four file types in one listing: `l` (the LVM name is a link to the real block device `dm-0`), `c`, `b`, and `s` for the journal's socket.
- `/proc/self/status` describes **`head` itself**: `self` points to whichever process reads it. Its PID is 2481 and its parent (`PPid`, not shown) is your shell.
- `/proc/uptime` is two numbers: seconds since boot, and total idle seconds summed over all CPUs. `/sys/class/net` lists the interfaces from C02-L02.

To see which processes exist, list the numeric directories: `ls -d /proc/[0-9]* | head`. C02-L10 builds on this.

### 7.5 Which filesystem holds this path?

```bash
findmnt -t ext4,xfs,vfat
findmnt -T /var/log
df -hT /var/log /boot /run
```

```text
TARGET SOURCE                            FSTYPE OPTIONS
/      /dev/mapper/ubuntu--vg-ubuntu--lv ext4   rw,relatime
└─/boot
       /dev/sda2                         ext4   rw,relatime
TARGET SOURCE                            FSTYPE OPTIONS
/      /dev/mapper/ubuntu--vg-ubuntu--lv ext4   rw,relatime
Filesystem                        Type   Size  Used Avail Use% Mounted on
/dev/mapper/ubuntu--vg-ubuntu--lv ext4    12G  4.9G  6.0G  46% /
/dev/sda2                         ext4   2.0G  186M  1.6G  11% /boot
tmpfs                             tmpfs  197M  1.1M  196M   1% /run
```

`findmnt -T /var/log` answers "which filesystem contains this path?": here the root filesystem, because ubu1 has no separate `/var`. `df` agrees and adds sizes. `/run` is a `tmpfs` in RAM (by default sized at 10% of memory on Ubuntu). On rocky1 the same commands show `/dev/mapper/rl-root` with type `xfs` for `/`, and `/dev/sda1` (`xfs`) for `/boot`.

**Common errors.** `bash: cd: /var/log/journal: Permission denied` on some systems: you may not search that directory as an ordinary user; that is a permission, not a missing path (C02-L08). `findmnt: command not found` happens only in minimal containers (`util-linux`). `stat: cannot statx '/etc/hostnme': No such file or directory`: a typo; Tab completion prevents it.

## 8. Hands-on lab

The full lab is in [`../labs/LAB04_Map_The_Filesystem_Of_Two_Distributions/README.md`](../labs/LAB04_Map_The_Filesystem_Of_Two_Distributions/README.md). Summary:

- **Objective:** on ubu1 and on rocky1, locate 12 items (the SSH server configuration, the system log, the running kernel, the current process's status in `/proc`, the device holding `/`, installed documentation and more) and record path, type and owner of each; note where the two families differ.
- **Environment and cost:** ubu1 and rocky1 (C02-L02); free; about 40 minutes. No sudo needed.
- **You will:** run `setup.sh` on each server to get a map template; find each item with `ls -l`, `stat`, `readlink`, `findmnt` and `find`; fill in `key=PATH|TYPE|OWNER` lines; run the checker; write a short differences table.
- **Validation:** `bash check.sh` on each server ends with `RESULT: all checks passed`.

**Browser practice:** this lesson's page has a Linux terminal in the browser for navigation practice and for finding files by name, size and time. Its tree is smaller than a server's and has no `/boot` kernel, so use it for practice and do the real lab on ubu1 and rocky1.

## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| `No such file or directory` for a path a tutorial gave | Family difference (`/var/log/syslog` vs `/var/log/messages`, `/etc/apache2` vs `/etc/httpd`) or a typo | Section 4.8's table; Tab completion |
| Editing a file in `/usr/share/...` and the change is lost after an update | `/usr` belongs to the package manager | Put local configuration in `/etc` (often in a `.d` drop-in directory) |
| A script under `/tmp` disappeared after reboot | `/tmp` is scratch space and may be cleaned | Keep scripts in your home directory or `/usr/local/bin` |
| `ls -l` shows a size of 0 for `/proc/meminfo` | Virtual file: content is generated when read | `cat` it; ignore the size |
| "Disk full" but `df -h /` has free space | The path is on a different filesystem, or inodes are exhausted | `df -hT path`, `findmnt -T path`, `df -i path` |
| Confusing `/root` and `/` | Both are called "root" | `/` is the top of the tree; `/root` is the root *user's* home |
| `cd` into a directory fails with `Permission denied` | You lack search (`x`) permission on it | Read permissions with `ls -ld` (C02-L07); use `sudo ls` if you are allowed to |
| A link's permissions look wide open (`lrwxrwxrwx`) | Link permissions are not used | Check the target: `ls -lL` or `stat -L` |
| `ls -l /dev/sda` shows `8, 0` instead of a size | Device files show major/minor numbers | `lsblk` or `blockdev --getsize64` for sizes (C02-L14) |

**Debugging procedure for "where is it?":** (1) predict from the FHS pattern (configuration in `/etc/<name>`, state in `/var/lib/<name>`, logs in `/var/log`); (2) ask the package manager what files a package installed (`dpkg -L name` on Ubuntu, `rpm -ql name` on Rocky, C02-L09); (3) look at the running process: `/proc/<pid>/cmdline` and `ls -l /proc/<pid>/cwd`; (4) search: `find / -name 'name*' 2>/dev/null` (C02-L05).

**Security mistakes.** Storing secrets in world-readable places such as `/tmp` or `/opt/app/config` with default permissions; treating a hidden directory as protected; writing your own files into `/usr/bin`, where a package update can overwrite or be confused by them (use `/usr/local/bin`).

## 10. Best practices

- **Follow the FHS when you add things**: your scripts in `/usr/local/bin`, configuration in `/etc/<app>/`, state in `/var/lib/<app>/`, logs in `/var/log/<app>/`, served data in `/srv/<app>/`. Other administrators will find them without asking.
- **Use absolute paths in scripts, configuration and documentation**; relative paths depend on a working directory that changes (C01-L07 section 4.3).
- **Check where a path lives before acting on disk space**: `df -hT path` and `findmnt -T path`, every time.
- **Consider a separate filesystem for `/var` (or `/var/log`) on production servers**, so that runaway logs cannot fill `/` (C02-L15 shows how with LVM).
- **Back up `/etc` before changes** and keep a copy of important `/var/lib` and `/srv` data; nothing in `/run` or `/tmp` needs backing up.
- **Write family-neutral instructions** where you can (`journalctl` instead of a log file name), and list both paths when you cannot.
- **Read metadata with `stat` when it matters**: it shows exactly what the inode says, including all timestamps.

## 11. Knowledge check

1. **(Multiple choice)** Where should a team put a small shell script they wrote for all administrators to use?
   a) `/usr/bin` b) `/usr/local/bin` c) `/tmp` d) `/root`
2. **(Multiple choice)** On Rocky Linux 9, which file holds the general text system log?
   a) `/var/log/syslog` b) `/var/log/system.log` c) `/var/log/messages` d) `/var/log/kern`
3. **(Output interpretation)** Explain every field of this line: `brw-rw---- 1 root disk 8, 16 Nov 12 08:54 /dev/sdb`
4. **(Conceptual)** Why does renaming a 20 GB file with `mv` inside the same filesystem take no time, while moving it to another filesystem takes minutes?
5. **(Practical)** Which command tells you which filesystem contains `/var/lib/postgresql`, even if that directory is not itself a mount point?
6. **(Conceptual)** What is `/proc/self`, and why does `head -n 1 /proc/self/status` print `Name: head`?
7. **(Scenario)** A colleague says the server has two copies of every command, one in `/bin` and one in `/usr/bin`, and wants to delete one set to save space. What do you tell them?
8. **(Scenario)** An application writes "No space left on device", but `df -h` shows 40% free on that filesystem. What is the most likely cause, and which command confirms it?
9. **(Practical)** You are in `/etc/ssh`. Write a relative path to `/var/log/auth.log`, and the command that takes you back to `/etc/ssh` after you `cd` there.

Answers with explanations: [`../exercises/L04_answers.md`](../exercises/L04_answers.md)

## 12. Practical assignment

**Where does it live? A service location sheet.** Brewbase's runbooks need a one-page "where things are" sheet for the OpenSSH server on both families. On **ubu1** and **rocky1**, find and record, for the SSH server:

1. The program file that runs as the service (full path, after following links) and the package that owns it (`dpkg -S path` on Ubuntu, `rpm -qf path` on Rocky).
2. Its main configuration file and its drop-in directory, with owner and permissions from `ls -ld`.
3. The host key files, and which of them are readable by everyone and which only by root.
4. The log file where its login messages go as text, on each family.
5. Its runtime files under `/run` (a PID file or directory), found while the service runs.
6. The filesystem (device and type) that holds its configuration and the one that holds its runtime files.
7. One sentence per item on why it is in that directory, using the FHS purposes.

**Acceptance criteria:**
- Every path is absolute and exists on the named server; links are shown with their targets.
- Both families are covered and the differences (at least the log file and the program's service name or package name) are explicit.
- Item 6 uses `findmnt -T` or `df -hT` output and correctly distinguishes a disk filesystem from `tmpfs`.
- The private host keys are correctly identified as readable only by root.

Hints (open only after a real attempt): [`../exercises/L04_hints.md`](../exercises/L04_hints.md) · Reference solution (open last): [`../exercises/L04_solution.md`](../exercises/L04_solution.md)

## 13. Lesson summary

- Linux has **one tree**; the **FHS** gives each top-level directory a job: `/etc` configuration, `/usr` installed software, `/var` changing data, `/home` and `/root` users, `/srv` served data, `/opt` and `/usr/local` add-ons, `/boot` start-up, `/tmp` scratch.
- After the **`/usr` merge**, `/bin`, `/sbin`, `/lib` and `/lib64` are links into `/usr`.
- **Everything is a file**: regular, directory, link, block and character devices, sockets and pipes, shown by the first character of `ls -l`.
- **`/proc`, `/sys`, `/dev` and `/run` are virtual**: generated by the kernel or kept in RAM, never on disk.
- Navigate with `pwd`, `cd` (`cd -`, `cd ~`), `ls -la`, `ls -lh`, `tree`; read long listings field by field.
- An **inode** holds a file's metadata and data location; names live in directories. `ls -i`, `stat` and `df -i` show inode information.
- **`findmnt -T path`** and **`df -hT path`** tell you which filesystem holds a path.
- **Families differ** in details: `/var/log/syslog` vs `/var/log/messages`, `auth.log` vs `secure`, ext4 vs XFS, netplan vs NetworkManager.

## 14. Further learning

Optional. This lesson is complete without these.

- [Linux Journey](https://labex.io/linuxjourney) (LabEx, originally by Cindy Quach): short interactive lessons on the filesystem and devices, a good second explanation.
- [The Linux Command Line](https://linuxcommand.org/) (William Shotts): chapters on navigation and exploring the system.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): search for *File systems* and *Device file* for clear notes that apply to every distribution.
