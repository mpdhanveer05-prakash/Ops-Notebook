---
id: C01-L07
course: C01
module: C01-M3
title: Files and filesystems
level: foundation
type: mixed
estimated_minutes: 105
prerequisites: [C01-L05]
environment: local-vm
cost: "Free"
tools: ["The course VM c01-ubuntu (Ubuntu 24.04 LTS Desktop) with Terminal and Files", "Ubuntu commands pwd, ls, cd, file, stat, df, lsblk (installed by default)", "Windows 11: File Explorer and PowerShell 5.1 or later; or macOS: Finder and Terminal", "Python 3 (optional, section 7.4)"]
diagrams: [C01-D06]
labs: [C01-LAB07]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Files and filesystems

## 1. Lesson introduction

A colleague at Brewbase sends you a message: "The supplier's price list won't open. It's called `prices.pdf` but the PDF reader says the file is damaged." Another asks why a script that worked on her laptop fails on the server with `No such file or directory`, even though she can see the file right there. A third copied a 6 GB video onto a brand-new USB stick and got "The file is too large for the destination file system", although the stick has 60 GB free.

All three problems have the same root: people think of files as icons with names, while computers store them as sequences of bytes, organised by a **filesystem**, reached through a **path**. The price list is plain text with a `.pdf` name. The script used a relative path that meant something different on the server. The USB stick was formatted with an old filesystem that cannot hold a file of 4 GiB or more.

Almost everything you do in the rest of this programme involves files: configuration files on Linux servers, log files you search during incidents, scripts, container images, the files a database keeps on disk. Engineers move around file trees with the command line all day, so this lesson also gives you your first terminal commands, in the Ubuntu VM you built in C01-L05.

**The problem this lesson solves:** without a clear picture of files, paths and filesystems, you cannot reliably find a file on a server, tell what a file really contains, or understand why a disk, a USB stick or a copy behaves the way it does. With it, the "mysterious" errors above become quick checks.

## 2. Prerequisites

- You have a working Ubuntu 24.04 VM called `c01-ubuntu` and can log in to its desktop ([C01-L05](L05_Install_And_Configure_Your_First_Virtual_Machine.md)).
- You know that a file's size is a number of bytes, and why "size" and "size on disk" differ ([C01-L01](L01_What_A_Computer_Does_With_Data_And_Instructions.md)).
- You know that the kernel checks permissions on every file access and that every process runs as a user ([C01-L03](L03_Operating_Systems_The_Software_In_Charge.md)).

**Self-check:**
1. On your computer, where does a file go when you click "Save" without choosing a folder?
2. If you rename `photo.jpg` to `photo.txt`, do you think the picture inside changes?
3. What do you think the difference is between a disk and a drive letter such as `C:`?

You will be able to answer all three precisely by the end of the lesson.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** files, directories and paths, and **write** absolute and relative paths on Windows and Linux, including `.` and `..`.
2. **Distinguish** a file's name and extension from its actual content type, and **prove** the content type with the `file` command or by reading its first bytes.
3. **Compare** common filesystems (NTFS, APFS, ext4, XFS, FAT32, exFAT), and **explain** what partitioning, formatting and mounting do.
4. **Inspect** file metadata (size, owner, timestamps, permissions) and hidden files in a graphical file manager and with `pwd`, `ls`, `cd`, `file`, `stat` and `df`.

## 4. Conceptual explanation

### 4.1 Files and directories

A **file** is a named sequence of bytes that the operating system keeps for you on storage, together with information about it. Those bytes might be the characters of a text, the pixels of a compressed image or the instructions of a program; to the filesystem they are all just bytes (C01-L01). The information *about* the file (its size, owner, timestamps and permissions) is called its **metadata**.

A **directory** (Windows and macOS call it a **folder** in their graphical tools; the words mean the same thing) is a special file whose content is a list of names, each pointing to a file or to another directory. Because directories can contain directories, the whole arrangement forms a **directory tree**: one starting directory, the **root**, with branches below it. You have used this tree every day through File Explorer, Finder or Files; now you will learn its structure precisely.

On Linux, a directory entry is literally a pair: a **name** and a number called the **inode number**. The inode is the filesystem's record of the file itself: its metadata and where its bytes are on the disk. The name lives in the directory, not in the inode. That is why renaming a file is instant even when the file is gigabytes long: only the directory entry changes; the bytes do not move. (Windows' NTFS and macOS's APFS store the same kinds of information in their own structures.)

### 4.2 One tree or many: Windows drive letters and the Linux tree

**Windows** gives each storage **volume** (a formatted area of a disk, section 4.8) its own **drive letter** and its own separate tree. `C:` is normally the volume Windows is installed on; a USB stick might appear as `E:`; a network share can be given a letter too. Each tree's root is written `C:\`, `E:\` and so on. Windows separates directory names with a **backslash** `\`.

**Linux** (and macOS) has **one single tree**, whose root is written `/`. There are no drive letters. Every other filesystem, whether a second partition, a USB stick or a network share, is attached at some directory inside that one tree. Attaching a filesystem at a directory is called **mounting**, and the directory is its **mount point**. On Ubuntu Desktop a USB stick labelled `USBSTICK` appears at `/media/learner/USBSTICK`; on macOS at `/Volumes/USBSTICK`. Linux and macOS separate names with a **forward slash** `/`.

A few top-level directories you will meet on every Linux system (C02-L04 tours them properly):

| Directory | Holds |
|---|---|
| `/home` | One directory per user: `/home/learner` is yours |
| `/etc` | System-wide configuration files (text) |
| `/var` | Data that changes: logs in `/var/log`, databases, caches |
| `/usr` | Installed programs and libraries (`/bin` is a link to `/usr/bin` on Ubuntu) |
| `/tmp` | Temporary files, emptied at reboot |
| `/boot` | The kernel and boot loader files (C01-L03) |
| `/media`, `/mnt` | Mount points for removable and extra filesystems |
| `/dev`, `/proc`, `/sys` | Not files on a disk at all: the kernel's live view of devices, processes and hardware (you read `/proc/meminfo` in C01-L02) |

**Two more differences that cause real bugs:**

- **Case sensitivity.** On Linux, `Report.txt`, `report.txt` and `REPORT.TXT` are three different files that can sit side by side. Windows (NTFS) and macOS (APFS, by default) are **case-insensitive but case-preserving**: they remember how you typed the name, but treat all three as the same file. A program that opens `Config.json` works on a Windows laptop and fails on a Linux server if the file is actually called `config.json`.
- **Allowed characters.** Linux allows any character in a name except `/` and the invisible "null" byte. Windows forbids `\ / : * ? " < > |` in names. A name with spaces is allowed everywhere, but must be quoted on the command line (section 7.1).

### 4.3 Paths: absolute and relative

A **path** is the address of a file or directory in the tree: the names of the directories you pass through, separated by the separator character.

An **absolute path** starts at the root and is complete on its own. It means the same thing no matter where you are:

```text
Linux:    /home/learner/Documents/notes.txt
macOS:    /Users/learner/Documents/notes.txt
Windows:  C:\Users\learner\Documents\notes.txt
```

A Linux absolute path starts with `/`; a Windows one with a drive letter and `:\` (or with `\\server\share\` for a network share, a form called a UNC path).

A **relative path** starts from wherever you are now and does **not** begin with `/` or a drive letter. "Where you are now" is the **current working directory**: every process (every terminal, every running program) has one, and the kernel resolves relative paths from it.

Two special names exist in every directory:

- `.` (one dot) means **this directory**.
- `..` (two dots) means **the parent directory**, one level up.

Worked example on Linux. Suppose the tree is:

```text
/home/learner/
├── Documents/
│   └── notes.txt
└── shop/
    ├── menu/
    │   └── drinks.csv
    └── photos/
        └── latte.jpg
```

| You are in | Relative path | Leads to |
|---|---|---|
| `/home/learner/shop` | `menu/drinks.csv` | `/home/learner/shop/menu/drinks.csv` |
| `/home/learner/shop/menu` | `../photos/latte.jpg` | `/home/learner/shop/photos/latte.jpg` |
| `/home/learner/shop/menu` | `../../Documents/notes.txt` | `/home/learner/Documents/notes.txt` |
| `/home/learner/shop/menu` | `./drinks.csv` | `/home/learner/shop/menu/drinks.csv` (same as `drinks.csv`) |
| `/home/learner` | `shop/menu/..` | `/home/learner/shop` |

How to work out a relative path by hand: from where you are, write `..` once for each step **up** until you reach a directory the target is inside, then write the names **down** to the target.

**The home shortcut `~`.** In a Linux or macOS terminal, `~` means your home directory (`/home/learner`), so `~/Documents` is a short way to write an absolute path. It is a feature of the **shell** (the program reading your commands, C02-L03), not of the filesystem: a configuration file that contains `~/data` may not understand it. PowerShell accepts `~` too.

**Why relative paths cause bugs.** A script that opens `data/prices.csv` works when you run it from the directory that contains `data/`, and fails with "No such file or directory" when the server runs it from somewhere else, for example from `/` at boot. That is the second Brewbase problem from the introduction. Rule of thumb: people use relative paths to save typing; programs and configuration files should use absolute paths, or build paths from a known starting point.

**Windows details.** Windows also has a current directory per drive and accepts `.` and `..` the same way (`..\Pictures`). PowerShell and most Windows programs accept `/` as a separator too, but Command Prompt commands and some older programs do not, so write `\` on Windows. Traditional Windows programs also limit a full path to 260 characters unless long-path support is switched on; deep folder trees copied from Linux sometimes hit this.

### 4.4 Names, extensions and what a file really is

The part of a name after the last dot (`.jpg`, `.pdf`, `.txt`) is the **extension**. On Windows and macOS, the extension decides which application opens the file when you double-click it and which icon it gets. Windows File Explorer even hides known extensions by default, so `report.pdf.exe` shows as `report.pdf`, which is a classic trick in malicious email attachments.

**The extension is only part of the name.** Renaming `latte.jpg` to `latte.txt` changes one directory entry; every byte of the picture stays exactly as it was. A text editor will then show gibberish, and an image viewer may refuse to open it because it trusts the name, but the content is still a JPEG image.

How do you find out what a file really is? Most file formats begin with a fixed pattern of bytes, a **magic number** (or *file signature*), written at the start by the program that created the file:

| Format | First bytes (hex) | As characters |
|---|---|---|
| JPEG image | `FF D8 FF` | (not printable) |
| PNG image | `89 50 4E 47 0D 0A 1A 0A` | `.PNG....` |
| PDF document | `25 50 44 46 2D` | `%PDF-` |
| ZIP archive (also `.docx`, `.xlsx`, `.jar`) | `50 4B 03 04` | `PK..` |
| Linux program (ELF) | `7F 45 4C 46` | `.ELF` |
| Windows program (`.exe`, `.dll`) | `4D 5A` | `MZ` |

Plain text has no magic number; it is recognised by the absence of anything except printable characters and line endings.

On Linux and macOS, the **`file`** command reads a file's first bytes (and more), compares them with a large database of signatures, and tells you what the content is, ignoring the name. Web servers and browsers use the same idea: a server sends a **content type** (also called a MIME type, such as `image/jpeg` or `application/json`) with each response, and well-behaved software trusts that, or the content, rather than the extension (C01-L10).

Linux itself does not care about extensions at all. A program can be called `backup` with no extension; a configuration file can be called `config`. What decides whether Linux will run a file as a program is its *permission* to be executed and its content, not its name.

### 4.5 Text files and binary files

Every file is bytes, but engineers divide files into two practical groups:

- **Text files** contain only bytes that represent characters (in an encoding such as UTF-8, C01-L01) and line endings. You can open them in any text editor, read them, search them with simple tools and see changes line by line. Configuration files (`.conf`, `.yaml`, `.json`, `.ini`), source code, scripts, CSV data and most log files are text. DevOps work is mostly text work for this reason.
- **Binary files** contain bytes that are not meant to be read as characters: images, audio, compressed archives, databases, office documents and compiled programs. You need the right program to make sense of them. Opening one in a text editor shows nonsense and, if you save it, can corrupt it.

Text files have one hidden difference between systems: the **line ending**. Linux and macOS end each line with one byte, LF (`0A`); Windows traditionally uses two, CR LF (`0D 0A`). That is why the same short note can be a byte longer per line on Windows (you will see the 7-byte `hello` file in section 7.2), and why a Windows-edited script sometimes fails on Linux. C01-L13 covers line endings and encodings.

### 4.6 Hidden files and dotfiles

Some files are hidden from normal directory listings so that everyday users are not distracted, or tempted to delete them.

- **Linux and macOS:** any file or directory whose name **starts with a dot** is hidden by convention: `.bashrc`, `.ssh`, `.config`, `.git`. These are called **dotfiles**. Nothing protects them; they are simply left out by `ls` and by file managers unless you ask. `ls -a` shows them, and in Ubuntu's Files app **Ctrl+H** toggles them. Most programs store your personal settings as dotfiles in your home directory, and engineers keep theirs in version control.
- **Windows:** hiding is a separate **attribute** (a flag in the file's metadata), not part of the name. File Explorer shows hidden files when you choose **View → Show → Hidden items**; PowerShell's `Get-ChildItem -Force` lists them. A Windows file called `.env` is *not* hidden unless the attribute is set.
- **macOS Finder:** **Cmd+Shift+.** (dot) toggles hidden files.

Hidden is not secret. Anyone who can read the directory can list hidden files with one option. Protection comes from **permissions** (section 4.7), not from hiding.

### 4.7 Metadata: size, owner, timestamps and permissions

Every filesystem keeps metadata for each file. The most useful items:

**Size.** The length of the content in bytes. Separately, **size on disk** (Windows) or **blocks** (Linux) is the space actually allocated. Filesystems hand out space in fixed units called **blocks** or **clusters**, most often 4 KiB, so a 76-byte file still occupies 4,096 bytes on disk (C01-L01).

**Owner and group.** On Linux and macOS, each file belongs to one **user** (its owner) and one **group**. A file you create belongs to you. On Windows, files have an owner too, and access is controlled by a longer list of rules called an **access control list (ACL)**, which you see on the **Security** tab of a file's Properties.

**Timestamps.** Linux records several:

| Timestamp | Changes when | Shown by |
|---|---|---|
| **Modify** (mtime) | The content changes | `ls -l` (default), `stat` |
| **Change** (ctime) | The metadata changes (rename, permissions, owner) or the content changes | `stat` |
| **Access** (atime) | The file is read (updated lazily on modern systems to save disk writes) | `stat` |
| **Birth** | The file was created (on filesystems that record it, such as ext4) | `stat` |

Windows shows **Created**, **Modified** and **Accessed** in a file's Properties. Note that Linux's "ctime" is *change* time, not creation time, a frequent misunderstanding. Timestamps matter in operations: "which configuration file changed just before the outage?" is often answered by sorting files by modification time.

**Permissions.** On Linux, `ls -l` shows a ten-character string at the start of each line:

```text
-rw-rw-r--  1 learner learner   76 Nov 12 10:15 drinks.csv
drwxrwxr-x  2 learner learner 4096 Nov 12 10:15 menu
```

- The first character is the **type**: `-` a regular file, `d` a directory, `l` a symbolic link.
- The next nine are three groups of three: what the **owner** may do, what members of the file's **group** may do, and what **everyone else** may do. In each group, `r` means read, `w` write and `x` execute (for a directory, "enter"); `-` means not allowed.
- So `-rw-rw-r--` is a file the owner and group may read and change and everyone else may only read.

The kernel checks these on every access (C01-L03), which is how one user is kept out of another's files on a shared server. C02-L07 teaches Linux permissions properly, including how to change them.

### 4.8 Disks, partitions, volumes, formatting and mounting

How does a raw disk become a tree of named files? In layers, from the bottom:

1. **The disk.** An SSD or hard disk (or a virtual disk file, C01-L04) offers one long row of numbered blocks and nothing else. It has no idea what a file is.
2. **The partition table.** The disk is divided into one or more **partitions**: contiguous slices of the disk, each of which can be used separately. The table describing them sits at the start of the disk. Modern systems use **GPT** (GUID Partition Table), which goes with UEFI firmware; older systems used **MBR**, which is limited to disks of 2 TiB and four main partitions. **Partitioning** means creating or changing that table.
3. **The filesystem.** **Formatting** a partition means writing an empty filesystem into it: the structures that will record directories, names, metadata and which blocks are free. Formatting an existing partition makes its old files unreachable (and, on SSDs, usually unrecoverable), which is why formatting tools ask you to confirm.
4. **The volume.** A formatted, usable storage area is called a **volume**. Usually one partition holds one volume, but advanced systems can combine several disks into one volume or split one partition into several volumes (Linux LVM in C02-L15, APFS on Macs).
5. **Mounting.** Before programs can use a volume, the OS must **mount** it: attach it to the directory tree (Linux and macOS: at a mount point directory) or give it a drive letter (Windows). Windows and desktop Linux mount most volumes automatically. Servers list what to mount at boot in a configuration file (`/etc/fstab` on Linux, C02-L15).

A typical Windows 11 laptop's disk has four partitions. These were read on the laptop used for this lesson (section 7.2): a 0.1 GB **EFI system partition** (the boot loader, C01-L03), a small **Microsoft reserved** partition, the large **C:** partition with NTFS, and a 1.1 GB **recovery** partition. Your Ubuntu VM's disk is simpler: one large ext4 partition for `/`, plus a small partition the boot process needs (on UEFI-based VMs, an EFI system partition mounted at `/boot/efi`).

**Growing a virtual disk does not grow the filesystem.** In C01-L06 you met this: enlarging the disk (layer 1) leaves the partition (layer 2) and the filesystem (layer 3) at their old size until you extend them too. The layers explain why.

### 4.9 Filesystems compared

A **filesystem** is the format and the kernel code that organise a volume into files and directories. Different systems use different ones:

| Filesystem | Where you meet it | Notes |
|---|---|---|
| **NTFS** | Windows system and data volumes | Journaling; ACL permissions, encryption, compression; file and volume limits far beyond any disk you will meet. macOS can read it but not write by default; Linux reads and writes it with the in-kernel `ntfs3` driver or the `ntfs-3g` tool |
| **APFS** | macOS (default since 2017), iPhone, iPad | Designed for SSDs; built-in snapshots, instant file copies (clones), encryption; several volumes share one container's free space |
| **ext4** | Default for Ubuntu and many Linux distributions | Journaling, mature and fast; maximum file 16 TiB (with the usual 4 KiB blocks); Windows and macOS cannot read it without extra software |
| **XFS** | Default on Red Hat Enterprise Linux and Rocky Linux (C02) | Very good with large files and many parallel writers; can grow but **cannot shrink** |
| **FAT32** | Old USB sticks, SD cards, the EFI system partition | Read and written by almost every device; **maximum file size 4 GiB minus 1 byte**; no permissions or journal |
| **exFAT** | Modern USB sticks and SDXC cards | FAT32's successor for removable flash: no practical file-size limit; readable and writable on Windows, macOS and Linux; still no permissions or journal |

**Journaling.** A **journal** is a log of intended changes that the filesystem writes *before* it changes its own structures. If the power fails half-way through, the filesystem replays or discards the journal at the next mount instead of being left inconsistent. NTFS, ext4 and XFS journal; APFS uses a related copy-on-write design; FAT32 and exFAT do neither, which is why you are told to "eject" a USB stick before pulling it out.

**The 4 GiB limit in numbers.** FAT32 stores each file's size in a 32-bit field, so the largest possible size is 2³² − 1 = 4,294,967,295 bytes. A 6 GB video is 6,000,000,000 bytes, which does not fit, whatever the free space. Reformatting the stick as exFAT (after copying anything you need off it) solves the third problem from the introduction.

**Choosing in practice:** you rarely choose a filesystem by hand on a desktop; the installer picks the default (NTFS, APFS, ext4). You *do* choose for removable media (exFAT if it must work everywhere) and for servers (C02 and C24), where the workload decides.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| File | Named sequence of bytes plus metadata | Its icon or its extension |
| Directory / folder | A file listing names that point to files and directories | A drive |
| Root | Top of a directory tree: `/` on Linux, `C:\` for a Windows volume | The `root` administrator account on Linux |
| Path | Address of a file in the tree, names separated by `/` or `\` | URL (which can contain a path) |
| Absolute path | Starts from the root (`/` or `C:\`) | Full name of the file |
| Relative path | Starts from the current working directory | A shortcut or link |
| Current working directory | The directory a process resolves relative paths from | The home directory |
| `.` and `..` | This directory, and its parent | Hidden files (names starting with a dot) |
| Extension | The part of a name after the last dot | The content type |
| Magic number | Fixed bytes at the start of a file identifying its format | A checksum |
| Dotfile | Linux/macOS file whose name starts with `.`, hidden from normal listings | A protected or secret file |
| Metadata | Information about a file: size, owner, timestamps, permissions | The file's content |
| Inode | Linux filesystem record holding a file's metadata and block locations | The file name |
| Partition | A slice of a disk, described in the partition table | A volume or a filesystem |
| Formatting | Writing an empty filesystem into a partition | Erasing securely |
| Mounting | Attaching a filesystem to the directory tree (or a drive letter) | Installing |
| Filesystem | The on-disk format that organises files (NTFS, ext4...) | The directory tree you see |
| Journaling | Writing intended changes to a log first, for crash safety | Backups |

## 5. Architecture and working principles

```mermaid
%% C01-D06 Windows drive letters vs the Linux directory tree
flowchart LR
    subgraph WIN["Windows: one tree per volume"]
      direction TB
      C["C:\ (NTFS, SSD partition 3)"] --> CW["Windows"]
      C --> CU["Users"]
      CU --> CUL["learner"]
      CUL --> CUD["Documents\notes.txt"]
      C --> CP["Program Files"]
      E["E:\ (exFAT, USB stick)"] --> EP["photos"]
    end
    subgraph LIN["Linux: one tree, filesystems mounted into it"]
      direction TB
      R["/ (ext4, root partition)"] --> RH["home"]
      RH --> RHL["learner"]
      RHL --> RHD["Documents/notes.txt"]
      R --> RE["etc"]
      R --> RB["boot"]
      RB --> RBE["efi (vfat, EFI partition mounted here)"]
      R --> RM["media"]
      RM --> RML["learner"]
      RML --> RMU["USBSTICK (exFAT, mounted here)"]
      RMU --> RMP["photos"]
    end
```

*Figure C01-D06: Windows gives each volume a drive letter and its own tree; Linux has one tree and mounts every filesystem at a directory inside it.*

1. On Windows, the system volume `C:\` is the root of one tree; `C:\Users\learner\Documents\notes.txt` is an absolute path in it.
2. Plugging in a USB stick on Windows creates a **second, separate** tree with its own letter, `E:\`. Nothing in `C:\` leads to it.
3. On Linux, the root filesystem (ext4) provides `/`; `/home/learner/Documents/notes.txt` is an absolute path in it.
4. Other filesystems join the same tree at mount points: the FAT-formatted EFI partition at `/boot/efi` (shown as `vfat`, Linux's name for the FAT family), a USB stick at `/media/learner/USBSTICK`. A path that crosses into `/media/learner/USBSTICK/photos` simply continues into the stick's filesystem.
5. That is why Linux paths never contain drive letters, and why "which disk is this file on?" is answered on Linux by looking at mount points (`df`, section 7.1), not at the path's first letter.

*Alt text: On Windows, each volume gets its own drive letter and its own tree, so C: holds Windows and Users and a USB stick appears separately as E:. On Linux there is one tree starting at /, and every filesystem, including the EFI partition and a USB stick, is attached (mounted) at a directory inside it.*

**What happens when a program opens `/home/learner/shop/menu/drinks.csv`.** The program makes an `open` system call with that path (C01-L03). The kernel:

1. Starts at the root directory `/` (for a relative path, at the process's current working directory).
2. Looks up the name `home` in the root directory's list, finds its inode, checks the process may enter it, and moves there.
3. Repeats for `learner`, `shop`, `menu`, checking permission at every step, and notices if one of them is a mount point, in which case it continues in the filesystem mounted there.
4. Finds `drinks.csv` in `menu`, reads its inode, checks the process may read the file, and returns a handle the program uses for later reads.
5. If any name is missing, the call fails with "No such file or directory"; if a permission check fails, with "Permission denied". Those two messages tell you exactly which kind of problem you have.

## 6. Real-world engineering examples

**The script that worked yesterday.** A Brewbase engineer writes a nightly job that reads `exports/orders.csv` and runs it by hand from the project directory, where it works. Scheduled to run at 02:00, it fails every night with "No such file or directory": the scheduler starts it with a different current working directory. The fix is one line: build the path from the script's own location, or use the absolute path `/srv/brewbase/exports/orders.csv`. Experienced engineers check the working directory first whenever "the file is right there" but the program cannot find it.

**An upload filter fooled by a name.** A web form accepts "images only" by checking that the uploaded file's name ends in `.jpg` or `.png`. An attacker uploads a script named `cat.jpg`. Because the extension is only part of the name, the check passes. Security guidance therefore says: check the content (its magic number and full structure), set the stored file's name and content type yourself, and never execute uploaded files. The `file` command and section 7.4's script apply the same principle by hand.

**A server disk that is "full" with nothing in it.** Monitoring reports `/var` at 100%, but listing the directory shows only a few small files. The engineer checks hidden entries with `ls -a`, then uses `du` to measure every subdirectory (C02), and finds a hidden `.cache` directory with 18 GB of old build artefacts written by a misconfigured job. Hidden files are counted against the disk like any others; when the numbers do not add up, look for dotfiles first.

## 7. Technical demonstration

### 7.1 First commands in the Ubuntu VM

Open a terminal in your `c01-ubuntu` VM with **Ctrl+Alt+T** (or Show Apps → Terminal). The line ending in `$` is the **prompt**: the shell is waiting for a command. Ubuntu's prompt shows `learner@c01-ubuntu:~$`, meaning user, computer name and current directory (`~` is your home). Type each command and press Enter.

These outputs show the format and could not be captured on Ubuntu while writing this lesson; names, sizes and dates on your VM will differ.

**Where am I? `pwd`** (print working directory) shows the absolute path of your current directory:

```bash
# Ubuntu 24.04 VM
pwd
```

```text
/home/learner
```

**What is here? `ls`** lists the current directory. Add **options** after a dash: `-l` (long format, with metadata), `-a` (all, including hidden), `-h` (human-readable sizes). Options can be combined: `-lah`.

```bash
ls
ls -la
```

```text
Desktop  Documents  Downloads  Music  Pictures  Public  snap  Templates  Videos
total 64
drwxr-x--- 15 learner learner 4096 Nov 12 10:02 .
drwxr-xr-x  3 root    root    4096 Nov 10 18:40 ..
-rw-------  1 learner learner  312 Nov 12 09:58 .bash_history
-rw-r--r--  1 learner learner  220 Nov 10 18:40 .bash_logout
-rw-r--r--  1 learner learner 3771 Nov 10 18:40 .bashrc
drwx------ 12 learner learner 4096 Nov 11 08:15 .cache
drwx------ 13 learner learner 4096 Nov 11 08:16 .config
drwxr-xr-x  2 learner learner 4096 Nov 10 18:52 Desktop
...
```

`ls -la` shows `.` and `..` and the dotfiles that plain `ls` hides. Read one line from left to right: type and permissions, number of links, owner, group, size in bytes, modification time, name.

**Move around: `cd`** (change directory) takes an absolute or relative path:

```bash
cd /etc            # absolute: go to /etc wherever you are
pwd
cd ..              # relative: up one level, to /
pwd
cd                 # no argument: back to your home directory
cd Documents       # relative: into Documents inside the current directory
cd ~/Pictures      # ~ is your home, so this works from anywhere
cd -               # back to the previous directory (and print it)
```

```text
/etc
/
/home/learner/Documents
```

(The last line is printed by `cd -`.)

**What is this file really? `file`** reports the content type from the bytes:

```bash
file /etc/hostname /usr/bin/ls ~/.bashrc
```

```text
/etc/hostname: ASCII text
/usr/bin/ls:   ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, ...
/home/learner/.bashrc: ASCII text
```

`/usr/bin/ls` is a program in Linux's ELF format (on Apple Silicon VMs it says `ARM aarch64` instead of `x86-64`).

**Full metadata: `stat`**

```bash
stat /etc/hostname
```

```text
  File: /etc/hostname
  Size: 11        	Blocks: 8          IO Block: 4096   regular file
Device: 8,2	Inode: 786451      Links: 1
Access: (0644/-rw-r--r--)  Uid: (    0/    root)   Gid: (    0/    root)
Access: 2026-11-12 09:58:01.000000000 +0000
Modify: 2026-11-10 18:41:07.000000000 +0000
Change: 2026-11-10 18:41:07.000000000 +0000
 Birth: 2026-11-10 18:41:07.000000000 +0000
```

The file holds 11 bytes (`c01-ubuntu` is 10 characters plus a line ending), but 8 blocks of 512 bytes, 4,096 bytes, are allocated: size versus size on disk again. It belongs to `root`, and everyone may read it.

**Which filesystems and how full? `df` and `lsblk`**

```bash
df -hT /
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
```

```text
Filesystem     Type  Size  Used Avail Use% Mounted on
/dev/sda2      ext4   24G   11G   12G  48% /
NAME   SIZE FSTYPE   MOUNTPOINTS
sda     25G
├─sda1   1M
└─sda2  25G ext4     /
sr0   1024M
```

`df` (disk free) shows each mounted filesystem's type (`-T`) and space in readable units (`-h`): the 25 GiB virtual disk holds a 24G ext4 filesystem mounted at `/`. ext4 keeps a small reserve for the administrator, so Used plus Avail is a little less than Size. `lsblk` shows the layers of section 4.8: the disk `sda`, its partitions, their filesystems and mount points. On Hyper-V and UTM (UEFI) VMs you will instead see a `vfat` partition mounted at `/boot/efi`; on a VM with a virtio disk the disk is called `vda`.

**Common errors:**

| Message | Meaning | Fix |
|---|---|---|
| `cd: Documents: No such file or directory` | That name is not in the current directory (check `pwd`), or the case differs | `ls` to see what is there; match case exactly |
| `cd: notes.txt: Not a directory` | You tried to `cd` into a file | `cd` only enters directories |
| `ls: cannot access 'My': No such file or directory` and the same for `Files` | A name with a space was split into two words | Quote it: `ls "My Files"` or escape the space: `ls My\ Files` |
| `ls: cannot open directory '/root': Permission denied` | Only the administrator may list `/root` | Expected; you will use `sudo` in C02 |
| `Command 'pdw' not found` | Typing error | Retype; the Tab key completes commands and names for you |

**Tip: press Tab.** Type the first letters of a name and press Tab; the shell completes it. Press Tab twice to see all choices. It saves typing and prevents spelling mistakes in paths.

### 7.2 The same ideas on Windows (PowerShell)

Captured on the Windows 11 laptop used for this lesson, in a small test folder created in the home folder (the user name is replaced with `learner`):

```powershell
# Windows 11, PowerShell, inside C:\Users\learner\c01demo\menu
Get-Location
Get-Content ..\notes.txt
Resolve-Path ..\notes.txt
Get-ChildItem .. -Force
```

```text
Path
----
C:\Users\learner\c01demo\menu

hello

Path
----
C:\Users\learner\c01demo\notes.txt

Mode   Length Name
----   ------ ----
d-----        menu
-a---- 7      notes.txt
---h-- 3      secret.txt
```

- `Get-Location` is PowerShell's `pwd` (and `pwd` works too, as an alias). `..\notes.txt` is a relative path: up from `menu` to `c01demo`, then `notes.txt`. `Resolve-Path` turns a relative path into the absolute one.
- Without `-Force`, `Get-ChildItem` (alias `ls` or `dir`) leaves out `secret.txt`, because its **hidden attribute** (`h` in the Mode column) is set. On Windows, hiding is an attribute, not a leading dot.
- `notes.txt` contains the 5 characters `hello` but is 7 bytes long: PowerShell 5.1 ended the line with Windows' two-byte CR LF.

**Filesystems and partitions** on the same laptop:

```powershell
Get-Volume | Where-Object DriveLetter |
  Select-Object DriveLetter, FileSystemType, @{n='SizeGB';e={[math]::Round($_.Size/1e9,1)}}, @{n='FreeGB';e={[math]::Round($_.SizeRemaining/1e9,1)}}
Get-Partition -DiskNumber 0 | Select-Object PartitionNumber, DriveLetter, Type, @{n='SizeGB';e={[math]::Round($_.Size/1e9,2)}}
```

```text
DriveLetter FileSystemType SizeGB FreeGB
----------- -------------- ------ ------
          C NTFS            510.9    343

PartitionNumber DriveLetter Type     SizeGB
--------------- ----------- ----     ------
              1             System      0.1
              2             Reserved   0.02
              3           C Basic    510.89
              4             Recovery    1.1
```

The `@{n=...;e=...}` parts are calculated columns that convert bytes into decimal GB, rounded. Four partitions on one disk (section 4.8), and only one of them has a drive letter. In File Explorer, right-click a drive → **Properties** shows the same filesystem type; **Disk Management** (right-click Start) shows the partitions graphically.

### 7.3 macOS (Terminal)

Could not be run while writing this lesson; output illustrates the format.

```bash
# macOS Terminal
pwd
ls -la ~ | head -n 5
df -h /
diskutil info / | grep -E 'File System Personality|Volume Name'
```

```text
/Users/learner
total 16
drwxr-x---+ 25 learner  staff   800 Nov 12 09:40 .
drwxr-xr-x   5 root     admin   160 Oct  1 12:00 ..
-rw-------   1 learner  staff  3114 Nov 12 09:41 .zsh_history
drwx------   5 learner  staff   160 Oct  2 10:12 .Trash
Filesystem        Size    Used   Avail Capacity ...  Mounted on
/dev/disk3s1s1   460Gi    11Gi   280Gi     4%  ...  /
   Volume Name:               Macintosh HD
   File System Personality:   APFS
```

macOS homes are under `/Users`, not `/home`. `df` reports the root volume as using only a few gigabytes because APFS keeps the operating system on a separate read-only system volume and your files on a data volume that share one container's space. `pwd`, `ls`, `cd` and `file` work as on Linux.

### 7.4 Any OS: identify files by their first bytes (Python 3)

This script does a small part of what the `file` command does: it reads the first 8 bytes of each file named on the command line and compares them with known magic numbers. Save it as `whatisit.py`.

```python
import sys

# The first bytes ("magic numbers") of some common formats.
SIGNATURES = [
    (b"\xff\xd8\xff", "JPEG image"),
    (b"\x89PNG\r\n\x1a\n", "PNG image"),
    (b"%PDF-", "PDF document"),
    (b"PK\x03\x04", "ZIP archive (also .docx, .xlsx, .jar)"),
    (b"\x7fELF", "Linux program (ELF)"),
    (b"MZ", "Windows program (.exe or .dll)"),
]

for name in sys.argv[1:]:
    with open(name, "rb") as f:          # "rb" = read raw bytes, not text
        start = f.read(8)
    kind = next((label for magic, label in SIGNATURES if start.startswith(magic)), None)
    if kind is None:
        kind = "probably text" if all(b in b"\t\n\r" or 32 <= b < 127 for b in start) else "unknown binary"
    print(f"{name:12} first bytes {start.hex(' ')}  ->  {kind}")
```

Run on Windows 11 with Python 3.13, on a JPEG photo renamed to `holiday.txt`, a text file named `prices.pdf`, and a copy of Windows' `notepad.exe`:

```bash
py whatisit.py holiday.txt prices.pdf notepad.exe
```

```text
holiday.txt  first bytes ff d8 ff e0 00 10 4a 46  ->  JPEG image
prices.pdf   first bytes 42 72 65 77 62 61 73 65  ->  probably text
notepad.exe  first bytes 4d 5a 90 00 03 00 00 00  ->  Windows program (.exe or .dll)
```

The names lie; the bytes do not. `42 72 65 77 62 61 73 65` is ASCII for `Brewbase`: the "PDF" is a text file that begins with the word Brewbase. On Linux or macOS run it with `python3 whatisit.py ...`. The `file` command on the same two files (here the version in Git for Windows) agrees:

```text
holiday.txt: JPEG image data, JFIF standard 1.01, resolution (DPI), density 96x96, segment length 16, baseline, precision 8, 16x16, components 3
prices.pdf:  ASCII text
```

**Common errors:** `FileNotFoundError` means the name or the current directory is wrong (the script uses relative paths from where you run it: section 4.3 in action); `IsADirectoryError` (Linux) or `PermissionError` (Windows) usually means you passed a directory name instead of a file.

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_Explore_Two_Filesystems/README.md`](../labs/LAB07_Explore_Two_Filesystems/README.md). Summary:

- **Objective:** navigate your host's and your Ubuntu VM's file trees with the file manager and the terminal, prove that a renamed JPEG is still an image, find hidden files, and record each disk's filesystem type and free space.
- **Environment and cost:** your host computer and the `c01-ubuntu` VM; free; about 45 minutes.
- **You will:** explore your host's tree in File Explorer or Finder and record its paths and filesystem; in the VM, run `setup.sh` to create a small Brewbase shop folder, then use `pwd`, `ls -a`, `cd`, `mv`, `file` and `df` to complete a 10-item scavenger hunt including three absolute and three relative paths.
- **Validation:** `check.sh` in the VM checks the renamed image and all ten answers against the real tree and prints `PASS`/`FAIL` lines; the host part is checked against the lab's list.

**Browser practice:** this lesson's page has an in-browser Linux terminal with the same shop tree. Create, move, rename and inspect files and directories there; the checker verifies the final tree, so you can do the whole Ubuntu part of the lab without a VM.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| "No such file or directory" for a file you can see | Wrong current directory for a relative path, wrong case on Linux, or a space in the name not quoted | `pwd`; `ls` the directory; match case; quote names with spaces; use an absolute path |
| A file "won't open" or "is damaged" | The extension does not match the content | `file name` (Linux/macOS) or section 7.4's script; rename to the right extension or use the right program |
| A downloaded `report.pdf` is really `report.pdf.exe` | Windows hides known extensions | Show extensions in File Explorer (View → Show → File name extensions); never run unexpected programs |
| "The file is too large for the destination file system" with plenty of free space | Destination formatted FAT32 (4 GiB file limit) | Reformat as exFAT (or NTFS for Windows-only use) after saving its contents |
| A config file you edited "has no effect" | You edited a copy in a different directory, or a file whose name differs only in case | Check the absolute path the program actually reads (its documentation or log) |
| `ls` does not show a file that should be there | Its name starts with a dot | `ls -a`; Ctrl+H in Files |
| "Permission denied" when opening or listing | The kernel's permission check failed for your user | `ls -l` to read owner and permissions; C02-L07 covers changing them; do not reach for administrator rights first |
| A copied script fails on Linux with odd errors such as `$'\r': command not found` | Windows CR LF line endings | Convert to LF (C01-L13) |
| Disk shows full but files add up to less | Hidden files, or space held by deleted files still open by a running program, or the ext4 reserve | `ls -a`, `du` (C02); restart the program holding deleted files |
| Data lost after pulling out a USB stick | FAT32/exFAT have no journal; writes were still in memory | Always eject or unmount before removing |

**Security habits:** show file extensions on Windows; judge files by content, not name; remember hidden is not secret, so protect sensitive files with permissions, not dots; be careful with `cd` plus delete commands, and always check `pwd` first.

## 10. Best practices

- **Know where you are.** Run `pwd` (or look at the prompt) before any command that changes or deletes files. Most "I deleted the wrong thing" stories start in the wrong directory.
- **Use absolute paths in scripts, configuration and documentation**, and relative paths only for interactive convenience.
- **Name files for every system:** lower case, no spaces (use `-` or `_`), no characters that Windows forbids, and an extension that matches the content. Then the same file works on Windows laptops, Linux servers and in URLs.
- **Trust content over names.** Use `file`, magic numbers or the content type, not the extension, whenever a decision matters (security, automation).
- **Keep text as text.** Prefer text formats (YAML, JSON, CSV, Markdown) for anything people configure or review; they can be compared, searched and version-controlled (C09).
- **Choose filesystems on purpose for removable media**: exFAT to move large files between Windows, macOS and Linux; FAT32 only when an old device demands it.
- **Watch free space per filesystem**, not per disk: on Linux, `df -h` shows each mounted filesystem, and any one of them filling up can stop the services that write there.

## 11. Knowledge check

1. **(Multiple choice)** You are in `/home/learner/shop/menu`. Which path leads to `/home/learner/shop/photos/latte.jpg`?
   a) `photos/latte.jpg` b) `../photos/latte.jpg` c) `/photos/latte.jpg` d) `./photos/latte.jpg`
2. **(Multiple choice)** Which of these is an absolute path?
   a) `Documents\notes.txt` b) `../notes.txt` c) `C:\Users\learner\notes.txt` d) `./notes.txt`
3. **(Multiple choice)** A 6 GB file will not copy to a USB stick with 50 GB free. The stick is most likely formatted as:
   a) NTFS b) exFAT c) FAT32 d) ext4
4. **(Conceptual)** Explain the difference between how Windows and Linux organise storage into directory trees, using the terms drive letter, root and mount point.
5. **(Conceptual)** What do partitioning, formatting and mounting each do, and in what order do they happen for a new disk?
6. **(Practical)** You receive `invoice.pdf`, which no PDF reader will open. Describe two ways to find out what the file really contains, one on Linux and one that works on any OS.
7. **(Practical)** Read this line from `ls -l` and state the file type, owner, size, and who may write to it: `-rw-r----- 1 learner brewbase 1840 Nov 12 09:12 stock.csv`
8. **(Scenario)** A Python script contains `open("config/settings.json")`. It works when a developer runs it from the project directory but fails on the server, run by a scheduler, with "No such file or directory". Explain the cause and give two fixes.
9. **(Scenario)** A colleague says: "I hid the database password in a file called `.dbpass`, so it's safe." What is wrong with this reasoning, and what should protect the file instead?

Answers with explanations: [`../exercises/L07_answers.md`](../exercises/L07_answers.md)

## 12. Practical assignment

**Organise the Brewbase shop share.** Brewbase's shops upload files to a shared folder that is now a mess. The IT lead wants a clean, documented layout that works on the Windows laptops in the shops and on the Linux server that publishes the menu. Work in your `c01-ubuntu` VM.

1. Create this tree under `~/brewbase-share` (directories end in `/`): `menu/`, `menu/archive/`, `photos/`, `orders/2026-11/`, `docs/`.
2. Create these files with any content you like (a few words of text is fine), then put each in the right directory: `drinks.csv` (menu), `pastries.csv` (menu), `menu-2026-10.csv` (menu/archive), `orders-2026-11-12.csv` (orders/2026-11), `How to upload.txt` (docs; rename it to remove the spaces).
3. Copy the image from the C01-LAB07 shop folder into `photos/`, giving it a name with the correct extension. (In the lab you renamed it `latte.txt`; if you have already run the lab's cleanup, run its `setup.sh` again and copy `shop/photos/latte.jpg`.)
4. Create a hidden file `.upload-rules` in `brewbase-share` containing one rule of your choice.
5. Write a file `docs/LAYOUT.txt` that contains: (a) the absolute path of `brewbase-share`; (b) the relative path from `orders/2026-11` to `menu/drinks.csv`; (c) the relative path from `menu/archive` to `.upload-rules`; (d) the output of `file` for the photo; (e) the filesystem type and free space of the filesystem the share is on; (f) two naming rules every shop must follow, with a reason for each.

**Acceptance criteria:**

- The tree exists exactly as specified; `ls -aR ~/brewbase-share` lists every directory and file, including `.upload-rules`.
- No file or directory name contains a space.
- `file` reports the photo as JPEG image data and its name ends in `.jpg`.
- The two relative paths in `LAYOUT.txt` work: `cd` to the starting directory and `ls` the path, and the target is listed.
- The filesystem type and free space match `df -hT` for that directory.
- The naming rules are justified by a difference between Windows and Linux from this lesson.

Hints (open only after a real attempt): [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Reference solution (open last): [`../exercises/L07_solution.md`](../exercises/L07_solution.md)

## 13. Lesson summary

- A **file** is a named sequence of bytes plus **metadata**; a **directory** lists names; together they form a **tree** from a **root**.
- Windows gives each volume a **drive letter** and its own tree (`C:\`, `\`); Linux and macOS have **one tree** from `/`, and other filesystems are **mounted** at directories in it. Linux names are **case-sensitive**.
- **Absolute** paths start at the root; **relative** paths start from the **current working directory**; `.` is "here", `..` is "up one", `~` is your home in the shell.
- The **extension** is just part of the name; **magic numbers** and the `file` command reveal what a file really contains.
- **Text files** hold characters and line endings; **binary files** need a specific program. **Dotfiles** (and Windows' hidden attribute) are hidden, not secret.
- Metadata includes **size** vs **size on disk**, **owner** and **group**, **timestamps** (modify, change, access, birth) and **permissions** such as `-rw-r--r--`.
- A disk is **partitioned**, each partition **formatted** with a **filesystem**, and each volume **mounted**. NTFS (Windows), APFS (macOS), ext4 and XFS (Linux) journal; FAT32 has a 4 GiB file limit; exFAT is the portable choice for USB sticks.
- First commands: `pwd`, `ls -la`, `cd`, `file`, `stat`, `df -hT`, `lsblk`.

## 14. Further learning

Optional. Our lesson is complete without these.

- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the first lecture, on the shell, practises paths, `ls`, `cd` and permissions at a gentle pace.
- [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau, University of Wisconsin-Madison): the "Files and Directories" and file-system implementation chapters explain inodes, directories and journaling in depth.
- [Crash Course Computer Science](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) (PBS Digital Studios): the episode on files and file systems gives a short visual overview.
