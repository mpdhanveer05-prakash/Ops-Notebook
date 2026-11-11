# C01-LAB07 Explore two filesystems

> Lesson: [C01-L07 Files and filesystems](../../lessons/L07_Files_And_Filesystems.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

Find your way around two directory trees, your host's and your Ubuntu VM's, with both the graphical file manager and the terminal. Prove that renaming a JPEG to `.txt` does not change what it is, find hidden files, and record the filesystem type and free space of each disk. You finish with a 10-item scavenger hunt (three absolute paths, three relative paths and four facts) that a script checks for you.

## Environment and cost

Your own computer (Windows 11, macOS or Linux) and the `c01-ubuntu` VM from C01-L05. Free. Nothing is installed, and everything the lab creates is in one folder, `~/c01-lab07`, inside the VM.

## Prerequisites

- Lesson C01-L07 sections 4.1-4.9 and the commands in section 7.1.
- The `c01-ubuntu` VM boots to its desktop and you can log in.
- (Recommended) a fresh snapshot of the VM, so you can experiment freely (C01-L06).

## Tools and versions

| Where | Tools |
|---|---|
| Windows 11 host | File Explorer, PowerShell 5.1 or later (`Get-Location`, `Get-ChildItem`, `Get-Volume`) |
| macOS host | Finder, Terminal (`pwd`, `ls`, `df`, `diskutil`) |
| Linux host | Files, Terminal (`pwd`, `ls`, `df`) |
| Ubuntu 24.04 VM | Files, Terminal: `pwd`, `ls`, `cd`, `mv`, `file`, `df`, `realpath` (all installed by default), `bash` for the lab scripts |

The scripts were written for Ubuntu 24.04 LTS (Bash 5.2, coreutils 9.4, file 5.45).

## What you will build

```text
~/c01-lab07/
├── README-FIRST.txt
├── answers.txt             ← you fill this in (10 answers)
└── shop/
    ├── .secret-recipe.txt  ← hidden file
    ├── menu/
    │   ├── drinks.csv
    │   └── prices.pdf      ← name says PDF; what is it really?
    ├── orders/
    │   ├── .archive/       ← hidden directory
    │   │   └── orders-2026-10.csv
    │   └── orders-2026-11.csv
    └── photos/
        ├── latte.jpg       ← you will rename this to latte.txt
        └── logo.png
```

## Steps

### Part A: your host's tree (about 15 minutes)

Write your answers in your lab notebook; nothing in Part A is checked by a script.

**A1. Your home directory's absolute path.**

- **Windows:** open PowerShell (it starts in your home folder) and run `Get-Location`. Expected: `C:\Users\<your name>`. In File Explorer, click the address bar of your user folder to see the same path as text.
- **macOS / Linux:** open Terminal and run `pwd`. Expected: `/Users/<your name>` (macOS) or `/home/<your name>` (Linux).

**A2. Two relative paths.** In the terminal, change into your Documents folder (`cd Documents`), then write the relative path from there to your Downloads folder (`..\Downloads` on Windows, `../Downloads` on macOS and Linux). Prove it works:

```powershell
# Windows 11, PowerShell
cd Documents
Get-ChildItem ..\Downloads | Select-Object -First 3
```

```bash
# macOS / Linux
cd Documents
ls ../Downloads | head -n 3
```

Expected: the first few names in your Downloads folder. `..` means "the parent directory", so the path goes up to your home folder and then down into Downloads.

**A3. Hidden files.** Count how many hidden items are in your home folder.

- **Windows:** `(Get-ChildItem -Force ~ | Where-Object { $_.Attributes -match 'Hidden' }).Count`. In File Explorer, **View → Show → Hidden items** shows them greyed out.
- **macOS:** `ls -a ~ | grep '^\.' | wc -l` (this also counts `.` and `..`). In Finder, **Cmd+Shift+.** toggles them.
- **Linux:** `ls -a ~ | grep '^\.' | wc -l`; **Ctrl+H** in Files.

**A4. Filesystem type and free space of every disk on the host.**

- **Windows:** `Get-Volume | Where-Object DriveLetter | Select-Object DriveLetter, FileSystemType, SizeRemaining, Size`, or File Explorer → This PC → right-click each drive → **Properties**.
- **macOS:** `df -h /` and `diskutil info / | grep 'File System Personality'`.
- **Linux:** `df -hT`.

Expected on most computers: NTFS (Windows), APFS (macOS) or ext4 (Linux) for the main disk; exFAT or FAT32 for a USB stick if one is plugged in.

**Why:** the host and the VM are two separate computers with two separate trees. Paths and filesystems from one mean nothing in the other, which is the same situation as your laptop and a server.

### Part B: the Ubuntu VM's tree (about 30 minutes)

**B1. Get the lab files into the VM.** Copy this lab's folder (`LAB07_Explore_Two_Filesystems`) into the VM, for example by downloading the course repository as a ZIP inside the VM's browser and extracting it in the Files app, or through the shared clipboard or shared folder you set up in C01-L05. Then open a terminal (**Ctrl+Alt+T**) and change into the lab folder, for example:

```bash
# Ubuntu 24.04 VM (adjust the path to where you extracted the files)
cd ~/Downloads/LAB07_Explore_Two_Filesystems
ls
```

```text
check.sh  cleanup.sh  lab.yaml  README.md  setup.sh  solution.sh
```

**B2. Create the shop tree.**

```bash
bash setup.sh
```

```text
Lab ready in /home/learner/c01-lab07
```

`setup.sh` creates the tree shown in "What you will build" and an `answers.txt` with ten `key=?` lines. Running it again rebuilds the shop files but keeps your answers.

**B3. Look around with the terminal.**

```bash
cd ~/c01-lab07/shop
pwd
ls
ls -a
ls -la orders
```

Example output:

```text
/home/learner/c01-lab07/shop
menu  orders  photos
.  ..  menu  orders  photos  .secret-recipe.txt
total 16
drwxrwxr-x 3 learner learner 4096 Nov 12 10:15 .
drwxrwxr-x 6 learner learner 4096 Nov 12 10:15 ..
drwxrwxr-x 2 learner learner 4096 Nov 12 10:15 .archive
-rw-rw-r-- 1 learner learner   36 Nov 12 10:15 orders-2026-11.csv
```

Plain `ls` hides `.secret-recipe.txt` and `.archive` because their names start with a dot. Now open the Files app at the same place (`nautilus ~/c01-lab07/shop &` from the terminal, or browse there) and press **Ctrl+H** to show and hide them.

**B4. Rename the JPEG and prove it is still an image.**

```bash
cd ~/c01-lab07/shop/photos
file latte.jpg
mv latte.jpg latte.txt
file latte.txt
```

```text
latte.jpg: JPEG image data, JFIF standard 1.01, resolution (DPI), density 96x96, segment length 16, baseline, precision 8, 16x16, components 3
latte.txt: JPEG image data, JFIF standard 1.01, resolution (DPI), density 96x96, segment length 16, baseline, precision 8, 16x16, components 3
```

`mv` (move) renames a file when the destination is in the same directory. The name changed; the bytes did not, and `file` reads the bytes. Double-click `latte.txt` in Files: the text editor shows nonsense, because it trusted the name.

**B5. Find out what `prices.pdf` really is.**

```bash
cd ~/c01-lab07/shop
file menu/prices.pdf menu/drinks.csv photos/logo.png
```

```text
menu/prices.pdf: ASCII text
menu/drinks.csv: CSV ASCII text
photos/logo.png: PNG image data, 16 x 16, 8-bit/color RGBA, non-interlaced
```

A real PDF would be reported as `PDF document`. This one is plain text with a misleading name.

**B6. Filesystem type and free space of the VM's root filesystem.**

```bash
df -T /
df -BG /
```

```text
Filesystem     Type 1K-blocks     Used Available Use% Mounted on
/dev/sda2      ext4  25106692 11234560  12572216  48% /
Filesystem     1G-blocks  Used Available Use% Mounted on
/dev/sda2            24G   11G       12G  48% /
```

(Example; your numbers differ.) `-T` adds the **Type** column. `-BG` shows sizes in whole units of 1 GiB, which `df` writes as `G`. Use the **Available** figure.

**B7. Fill in the scavenger hunt.** Open `~/c01-lab07/answers.txt` in the Text Editor (or with `nano ~/c01-lab07/answers.txt`) and replace each `?`. One `key=value` per line, no spaces around `=`.

| Key | What to write | How to find it |
|---|---|---|
| `home` | Absolute path of your home directory | `cd` then `pwd` |
| `photos_abs` | Absolute path of `shop/photos` | `cd ~/c01-lab07/shop/photos` then `pwd` |
| `archive_abs` | Absolute path of the hidden `.archive` directory | Same method; remember the dot |
| `rel_menu_to_latte` | Relative path **from `shop/menu`** to the renamed photo | Up one, then down |
| `rel_shop_to_october` | Relative path **from `shop`** to the October orders file | Only down, through the hidden directory |
| `rel_archive_to_recipe` | Relative path **from `shop/orders/.archive`** to the hidden recipe file | Up twice, then the file name |
| `hidden_file` | Name of the hidden file directly inside `shop` | `ls -a` in `shop` |
| `prices_real_type` | What `prices.pdf` really is, in one word | Step B5 |
| `root_fstype` | Filesystem type of `/` | Step B6, `Type` column |
| `root_avail_gb` | Available space on `/` in G, number only | Step B6, `df -BG /` |

Test each relative path before writing it: `cd` to the starting directory and run `ls` followed by your path. If `ls` lists the file, the path is right. Relative paths must not start with `/` or `~`.

### Step C: check your work

```bash
cd ~/Downloads/LAB07_Explore_Two_Filesystems   # wherever the lab files are
bash check.sh
```

Expected when everything is correct (your paths contain your user name):

```text
PASS photos/latte.jpg no longer exists
PASS photos/latte.txt exists
PASS latte.txt is still a JPEG image
PASS home: your home directory
PASS photos_abs: the photos directory
PASS archive_abs: the hidden archive directory
PASS rel_menu_to_latte: photos/latte.txt
PASS rel_shop_to_october: the October orders file
PASS rel_archive_to_recipe: the hidden recipe file
PASS hidden_file: .secret-recipe.txt
PASS prices_real_type: prices.pdf is really text
PASS root_fstype: ext4
PASS root_avail_gb: 12 GB (df now says 12G)
RESULT: all checks passed
```

Each `FAIL` line says what is wrong, for example `FAIL rel_menu_to_latte: '../latte.txt' from menu/ does not lead to photos/latte.txt`. The script resolves your relative paths against the real tree, so any path that reaches the right file passes, even an unusual one. It exits with status 1 if anything fails and 0 if all pass.

## Validation

Your lab is complete when:

- [ ] Your notebook records, for the host: your home directory's absolute path, a relative path you tested, the number of hidden items in your home folder, and the filesystem type and free space of each disk.
- [ ] In the VM, `latte.jpg` is now `latte.txt` and `file` still reports a JPEG image.
- [ ] `bash check.sh` in the VM ends with `RESULT: all checks passed`.
- [ ] You can explain in one sentence why `prices.pdf` will not open in a PDF reader.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `bash: setup.sh: No such file or directory` | The terminal is not in the lab folder | `cd` to where you extracted the files; `ls` should show `setup.sh` |
| `FAIL ... exists but was not created by this lab` from setup | You already have an unrelated `~/c01-lab07` | Rename your folder, or set another location: `C01_LAB07_DIR=~/lab07 bash setup.sh` (use the same variable for `check.sh` and `cleanup.sh`) |
| `FAIL photos/latte.jpg still exists` | Step B4 not done, or done in a copy elsewhere | `cd ~/c01-lab07/shop/photos && mv latte.jpg latte.txt` |
| `FAIL ...: '...' is absolute; a relative path must not start with / or ~` | A relative-path answer starts at the root or home | Start from the named directory and use `..` and names only |
| `FAIL ...: '...' from menu/ does not lead to ...` | Wrong number of `..`, or a missing dot on a hidden name | Test with `cd` and `ls` as in B7 |
| `FAIL root_avail_gb` | Free space changed, or you wrote a different unit | Run `df -BG /` again and write just the number |
| `mv: cannot stat 'latte.jpg'` | Already renamed, or wrong directory | `pwd` and `ls`; if you need to start over, run `bash setup.sh` again |
| The Text Editor saved `answers.txt` with a different name | Saved as a new file | Save over `~/c01-lab07/answers.txt` exactly |

## Cleanup

In the VM, from the lab folder:

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
removed /home/learner/c01-lab07
PASS /home/learner/c01-lab07 removed
```

`cleanup.sh` deletes `~/c01-lab07` only if it finds the marker file that `setup.sh` created, so it cannot remove a folder of yours by mistake. Keep your notebook entries. On the host, Part A created nothing.

## Stretch goals

- Run `stat ~/c01-lab07/shop/photos/latte.txt` before and after renaming another file. Which timestamps change on a rename, and which stay the same?
- Run `ls -i` in `shop/photos` before and after `mv logo.png logo-old.png`. The inode number stays the same: a rename only changes the directory entry (lesson section 4.1).
- Run `lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS` in the VM and draw its disk, partitions and mount points as in lesson section 4.8.
- Copy `latte.txt` to your host (through the shared folder or clipboard) and run section 7.4's Python script on it there.
