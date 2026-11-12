---
id: C02-L05
course: C02
module: C02-M2
title: Working with files, text and archives
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L04]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1: Rocky Linux 9 for comparison", "coreutils (touch, mkdir, cp, mv, rm, ln, readlink, cat, head, tail, wc, tee)", "findutils (find), grep, less", "nano and vim (vim-enhanced on Rocky)", "tar with gzip and zstd; zip and unzip (sudo apt install zip unzip)"]
diagrams: [C02-D04]
labs: [C02-LAB05]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Working with files, text and archives

## 1. Lesson introduction

Brewbase's web team deploys a new release of its site every week. Each release is unpacked into its own directory under `/srv/brewbase-web/releases/`, and a symbolic link called `current` points at the one that is live. Switching releases is a one-command change, and so is rolling back. One morning the ticket says: "the release went out, but the site still serves yesterday's menu". The cause could be a link pointing at the wrong place, a configuration file overwritten by an older copy, a clean-up script that silently did nothing, or a disk filled by forgotten archives. Every one of them is found and fixed with the commands in this lesson.

Creating, copying, moving, linking, finding, viewing, searching, redirecting and archiving files are the everyday verbs of server administration. Done carelessly, they are also the commonest way to destroy data: `rm` has no recycle bin, a wrong `>` truncates a file in an instant, and a badly written `find ... -delete` can empty a directory you meant to keep. This lesson teaches each tool with the habits that keep it safe.

**The problem this lesson solves:** without fluent, safe file handling you cannot inspect a server's state, repair a broken deployment or clean up a full disk without risking more damage than the fault itself.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Navigate the tree with absolute and relative paths; read `ls -l`; explain inodes, link counts and file types | [C02-L04](L04_The_Filesystem_Hierarchy_And_Navigation.md) |
| Read a command line as command, options and arguments; use `man`, `--help`, Tab and history | [C02-L03](L03_The_Terminal_And_The_Shell.md) |
| Use `sudo` for a single command (fully explained next lesson) | C02-L02 section 4.5 |

**Self-check:**
1. What does the link count in `ls -l` count?
2. Which character in `ls -l` marks a symbolic link, and what follows the name?
3. Which directory should hold the data a web server publishes?

Answers: (1) How many directory entries (names) point to the inode. (2) `l`; `-> target`. (3) `/srv` (C02-L04 section 4.1).

## 3. Learning objectives

After this lesson you will be able to:

1. **Create, copy, move and delete** files and directory trees safely, including names with spaces and names that begin with a dash.
2. **Explain** hard and symbolic links, **use** symlinks for release switching, and **detect** dangling links.
3. **Find** files by name, type, size, age and owner with `find`, and **act** on the results safely with `-exec` and `-delete`.
4. **Combine** commands with pipes and redirection, search text with `grep`, and **edit** files with `nano` and basic `vim`.
5. **Create, list and extract** tar archives with gzip or zstd compression, and exchange zip files with Windows users.

## 4. Conceptual explanation

### 4.1 Creating, copying, moving and deleting

| Command | What it does | Options worth knowing |
|---|---|---|
| `touch file` | Creates an empty file, or updates the timestamps of an existing one | `-d "2 days ago"` sets a specific time |
| `mkdir dir` | Creates a directory | `-p` creates missing parents and does not complain if it exists: `mkdir -p releases/20261112/config` |
| `cp src dst` | Copies a file | `-r` copies directories recursively; **`-a`** (archive) copies recursively *and* keeps permissions, owners, timestamps and links (use it for backups and releases); `-i` asks before overwriting; `-v` reports each file |
| `mv src dst` | Moves or renames | `-i` asks before overwriting; `-n` never overwrites. Within one filesystem a move is a rename of a directory entry, instant at any size (C02-L04 section 4.6) |
| `rm file` | Deletes a name (and the data, when it was the last name and no process has it open) | `-r` recursive; `-f` force (no questions, no error for missing files); `-i` asks for each; `-I` asks once before deleting more than three files or recursing |
| `rmdir dir` | Deletes an **empty** directory | Fails safely if anything is inside, which makes it a good check |

**There is no undo.** `rm` does not use a recycle bin; the data is gone the moment the last name is removed. Safe habits that experienced administrators follow without thinking:

- **Look before you delete.** Run `ls` (or `find ... -print`) with *exactly the same arguments* first, then press Up and change `ls` to `rm`.
- **Copy before you edit.** `cp -a app.conf app.conf.2026-11-12` before changing a configuration file; you can then `diff` and restore.
- **Prefer specific paths to wildcards**, and absolute paths in anything destructive.
- **Beware empty variables.** In a script, `rm -rf "$DIR/"*` with `DIR` unset becomes `rm -rf /*`. Recent `rm` refuses to delete `/` itself (`--preserve-root` is the default), but `/*` is a list of directories, not `/`. C06 teaches `set -u` and `${DIR:?}`, which stop such a script before damage.
- **Use `-i` or `-I` interactively** when the target is not obviously safe.

### 4.2 Wildcards (globbing) and brace expansion

Before running a command, the shell expands **glob patterns** into the matching file names (C02-L03 section 5, step 4). The program never sees the pattern:

| Pattern | Matches | Example |
|---|---|---|
| `*` | Any string, including empty | `*.log` |
| `?` | Exactly one character | `app-?.log` |
| `[abc]`, `[0-9]` | One character from the set or range | `app-[12].log` |
| `[!abc]` | One character *not* in the set | `[!.]*` |

Three rules cause most surprises:

- **`*` does not match a leading dot**, so `ls *` and `du -sh *` silently skip hidden files and directories. Use `.[!.]*` to match them (it excludes `.` and `..`), or tools that see everything (`ls -A`, `find`).
- **If nothing matches, Bash passes the pattern unchanged**: `ls *.csv` in a directory without CSV files reports `ls: cannot access '*.csv'`.
- **Expansion happens before the command runs, so file names become arguments**, and a file whose name starts with `-` becomes an *option* (section 4.3).

**Brace expansion** is different: it *generates* words whether or not files exist. `mkdir -p releases/{20261105,20261112}` creates two directories; `touch app-{1..3}.log` creates three files; `cp app.conf{,.bak}` expands to `cp app.conf app.conf.bak`. The full expansion order is C06-L01's subject.

### 4.3 Awkward names: spaces, quotes and leading dashes

The shell splits a command line at spaces, so a name containing spaces must be protected:

```bash
ls -l "menu draft.txt"      # double quotes: one word; $VARIABLES inside are still expanded
ls -l 'menu draft.txt'      # single quotes: one word, nothing inside is expanded
ls -l menu\ draft.txt       # a backslash protects the next character
```

Without protection, `ls -l menu draft.txt` looks for two files, `menu` and `draft.txt`. Tab completion inserts the backslashes for you.

A name beginning with `-` is read as options. Two ways around it, both worth memorising:

```bash
rm -- -rf          # "--" means: end of options; everything after it is a file name
rm ./-rf           # a path that starts with ./ cannot start with a dash
```

The danger is real. In a directory containing a file named `-rf`, the innocent-looking `rm *` expands to `rm -rf app.conf logs releases ...`: the file becomes an option, `rm` deletes every *other* entry recursively and without asking, and the `-rf` file itself survives. In a directory containing *only* `-rf`, `rm -v *` becomes `rm -v -rf`, which has no file arguments and, because of `-f`, removes nothing and prints nothing. This is exactly how a nightly clean-up can "succeed" while doing nothing (C02-LAB05). Defensive scripts write `rm -- *` or `rm ./*`.

### 4.4 Hard links and symbolic links

C02-L04 showed that a name in a directory is just an entry pointing to an inode. Linux lets you create extra names in two different ways.

**A hard link** is a second directory entry for **the same inode**: `ln original second`. Both names are equal; neither is "the original". The link count goes up; deleting one name leaves the data reachable through the other. Hard links cannot cross filesystems (inode numbers are per filesystem) and cannot point to directories. You will meet them in backups and package databases more than in daily work.

**A symbolic link** (symlink, soft link) is a **separate small file whose content is a path**: `ln -s target linkname`. The kernel follows that path whenever the link is used. Symlinks can point to directories and across filesystems, and their target may be **relative** (resolved from the link's own directory, so the link keeps working if the whole tree moves) or **absolute**.

| | Hard link | Symbolic link |
|---|---|---|
| What it is | Another name for the same inode | A file containing a path |
| `ls -l` shows | `-` (same type as the file), link count 2 or more | `l`, and `name -> target` |
| Survives deleting the "original" name | Yes: the data stays | No: the link **dangles** (points to nothing) |
| Can point to a directory | No | Yes |
| Can cross filesystems | No | Yes |

Tools for links: `ls -l` shows the immediate target; **`readlink link`** prints it; **`readlink -f link`** follows every link and prints the final absolute path; `ls -L` and `stat -L` describe the target instead of the link. A **dangling** link (its target is gone) still appears in `ls`, usually in red, and any attempt to use it fails with `No such file or directory`, which confuses people who can see the name. `find -xtype l` lists dangling links.

**Release switching with a symlink.** Deployments keep each release in its own directory and point a link at the live one:

```text
/srv/brewbase-web/
├── current -> releases/20261112-2      ← the web server serves /srv/brewbase-web/current
└── releases/
    ├── 20261105/
    └── 20261112-2/
```

Deploying is "unpack the new release, then move the link"; rolling back is "move the link back". To move it, `ln -sfn releases/20261112-2 current` works (`-f` replaces an existing link, `-n` treats an existing link to a directory as a file instead of descending into it). For a switch that is truly **atomic**, so no request ever sees a missing `current`, create the new link under a temporary name and rename it over the old one: `ln -s releases/20261112-2 current.new && mv -T current.new current`. A rename within one filesystem is a single operation (C06-L10 builds deployment scripts on this pattern).

### 4.5 Finding files with `find`

`find` walks a directory tree and prints every entry that passes all its tests:

```text
find  START...  TESTS...  ACTION
find  /srv      -name 'app.conf*'  -mmin -1440  -ls
```

| Test | Matches | Example |
|---|---|---|
| `-name 'pattern'` / `-iname` | Name matches a glob (case-insensitive with `-iname`). **Quote the pattern** so the shell does not expand it first | `-name '*.tar.gz'` |
| `-type f` / `d` / `l` | Regular file / directory / symbolic link | `-type f` |
| `-size +100M` / `-1k` | Larger than 100 MiB / smaller than 1 KiB (`c` bytes, `k` KiB, `M` MiB, `G` GiB) | `-size +1G` |
| `-mtime -1` / `+30` | Modified less than 1 day ago / more than 30 days ago (in whole 24-hour periods) | `-mtime +30` |
| `-mmin -60` | Modified less than 60 minutes ago | `-mmin -120` |
| `-newer file` | Modified more recently than `file` | `-newer releases/20261112-2/VERSION` |
| `-user name` / `-group name` | Owned by that user / group | `-user learner` |
| `-xtype l` | Dangling symbolic links | `find /srv -xtype l` |
| `-maxdepth N` | Do not descend more than N levels (put it first) | `-maxdepth 2` |

Tests written one after another must **all** match; `-o` means "or", `!` means "not", and parentheses group (escape them: `\( -name '*.log' -o -name '*.gz' \)`).

**Actions** decide what happens to each match:

- `-print` (the default) prints the path; `-ls` prints an `ls -l`-style line.
- `-exec command {} +` runs the command once with many matching paths in place of `{}` (fast); `-exec command {} \;` runs it once per file. Example: `find /var/log -name '*.gz' -mtime +30 -exec ls -lh {} +`.
- `-delete` deletes each match. **It must come last**, because `find` evaluates left to right: `find . -delete -name '*.tmp'` deletes *everything* before the name test is reached. Always run the same command with `-print` first, read the list, then replace `-print` with `-delete`.

`find` prints a "Permission denied" line for each directory you may not read. Add `2>/dev/null` to hide those messages (section 4.7), or run it with `sudo` if you need to search everywhere.

### 4.6 Looking inside files

| Command | Use it for |
|---|---|
| `cat file` | Print a short file in full; `cat -v` shows control characters visibly (C02-L03) |
| `less file` | Page through any file (C02-L03 keys); `G` jumps to the end, `F` follows new lines like `tail -f` |
| `head -n 20 file` | The first 20 lines (10 by default) |
| `tail -n 50 file` | The last 50 lines |
| `tail -f file` | Keep printing new lines as they are written: the way to watch a log while you reproduce a problem. Ctrl+C stops. `tail -F` also survives the file being rotated (C02-L12) |
| `wc file` | Count lines, words and bytes; `wc -l` lines only |

### 4.7 Streams, redirection and pipes

Every process starts with three open **streams**, numbered by **file descriptors**:

| Number | Name | Default |
|---|---|---|
| 0 | **stdin** (standard input) | The keyboard |
| 1 | **stdout** (standard output) | The terminal |
| 2 | **stderr** (standard error) | The terminal |

Programs write normal results to stdout and error messages to stderr, so the two can be separated. The shell rewires them before the command starts:

| Syntax | Effect |
|---|---|
| `cmd > file` | stdout to `file`, **replacing** its contents (the file is truncated first, even if the command then fails) |
| `cmd >> file` | stdout **appended** to `file` |
| `cmd 2> file` | stderr to `file` |
| `cmd > file 2>&1` | stdout to `file`, then stderr to *wherever stdout now goes*: both into `file` |
| `cmd &> file` | Bash shorthand for the line above |
| `cmd 2>/dev/null` | Throw error messages away (C02-L04: `/dev/null` discards writes) |
| `cmd < file` | stdin from `file` |
| `cmd1 \| cmd2` | A **pipe**: stdout of `cmd1` becomes stdin of `cmd2` (stderr still goes to the terminal) |
| `cmd \| tee file` | Show output on screen **and** save it to `file` (`tee -a` appends) |

**Order matters.** Redirections are applied left to right. `cmd > file 2>&1` sends both streams to the file; `cmd 2>&1 > file` first points stderr at the *terminal* (where stdout was at that moment) and only then moves stdout, so errors still appear on screen.

**`sudo` and redirection.** `sudo echo "x" > /etc/motd` fails with `Permission denied`: `sudo` runs `echo` as root, but the `>` is performed by *your* shell, as you, before `sudo` starts. Use `echo "x" | sudo tee /etc/motd` (or `sudo tee -a` to append), adding `> /dev/null` if you do not want the text echoed.

**Truncation is instant.** `> important.log` with nothing in front empties the file. Before redirecting into an existing file, ask whether you meant `>>`.

### 4.8 Searching text with `grep`

`grep pattern file` prints the lines of `file` that contain `pattern`. With pipes it filters any command's output:

| Command | Effect |
|---|---|
| `grep error app.log` | Lines containing `error` |
| `grep -i error app.log` | Case-insensitive |
| `grep -n error app.log` | Prefix each line with its line number |
| `grep -v DEBUG app.log` | Lines that do **not** contain `DEBUG` |
| `grep -c error app.log` | Count matching lines |
| `grep -r listen_port /srv/brewbase-web` | Search every file under a directory; `-l` prints only file names |
| `grep -F '[error]' app.log` | Treat the pattern as fixed text, not a regular expression |
| `ss -tln \| grep 8080` | Filter another command's output |

The pattern is a **regular expression**, in which `.`, `*`, `[` and `^` have special meanings; this course uses plain words, and C06-M4 teaches regular expressions, `sed` and `awk`. Quote patterns that contain spaces or special characters.

### 4.9 Editing files: nano and vim survival

**nano** is the friendly editor: you type, and the shortcuts are listed at the bottom (`^` means Ctrl). Ctrl+O then Enter saves ("write Out"), Ctrl+X exits, Ctrl+W searches, Ctrl+K cuts a line, Ctrl+U pastes it, Alt+U undoes. It is installed on Ubuntu; on Rocky install it with `sudo dnf install nano`.

**vim** (or plain `vi`) is on almost every Unix-like system, including minimal installs and rescue environments, so every administrator needs enough to survive it. Its central idea is **modes**:

| Mode | How you get there | What keys do |
|---|---|---|
| **Normal** (command) mode | Start-up, or press **Esc** | Keys are commands: `x` delete a character, `dd` delete a line, `u` undo, `/word` search then `n` next, `gg` / `G` top / bottom |
| **Insert** mode | Press **i** (insert before the cursor) or **o** (open a new line below) | Keys type text; the bottom line shows `-- INSERT --` |
| **Command-line** mode | Press **:** in Normal mode | `:w` write (save), `:q` quit, `:wq` save and quit, **`:q!` quit without saving** |

The survival sequence: if anything looks strange, press **Esc** twice, then type `:q!` and Enter to leave without changing the file, or `:wq` to save and leave. On Rocky, `vim-enhanced` (installed in C02-LAB02) gives the full `vim`; the minimal `vi` behaves the same for these keys.

### 4.10 Archives and compression: tar, gzip, zstd and zip

An **archive** bundles many files and directories, with their names, permissions and timestamps, into one file; **compression** makes data smaller. On Linux they are usually separate steps that `tar` combines:

| Command | Effect |
|---|---|
| `tar -czf old.tar.gz releases/20261028 releases/20261105` | **c**reate, compress with g**z**ip, write to the **f**ile named next |
| `tar -tzf old.tar.gz` | lis**t** the contents without extracting (add `-v` for an `ls -l`-style listing) |
| `tar -xzf old.tar.gz -C /tmp/restore` | e**x**tract into the directory given by `-C` (which must exist) |
| `tar --zstd -cf old.tar.zst releases/...` | Create with **zstd** compression (much faster than gzip at similar size; `tar -xf` extracts it) |
| `tar -cJf old.tar.xz ...` | Create with **xz** (smallest output, slowest) |

The `f` option must be followed by the archive name, so keep it last in a group (`-czf name`, not `-cfz name`). Modern GNU tar recognises the compression when **reading**, so `tar -tf` and `tar -xf` work for `.tar.gz`, `.tar.zst` and `.tar.xz` alike (zstd needs the `zstd` program, present on Ubuntu 24.04 and Rocky 9). Archives store paths **as you gave them**: run tar from the directory you want paths to be relative to (or use `-C`), and avoid absolute paths, which would extract to the same absolute location.

**Verify before you delete.** After archiving data you intend to remove, list the archive (`tar -tzf`) and check that the files you care about are in it, *then* delete the originals.

**Exchanging with Windows.** Windows users usually expect **zip**: `zip -r menus.zip releases/20261112-2/public` creates one, `unzip -l menus.zip` lists it, `unzip menus.zip -d /tmp/menus` extracts it. `zip` and `unzip` are not always installed (`sudo apt install zip unzip`, `sudo dnf install zip unzip`). Zip does not keep Linux owners and some permissions, so use tar for anything going back onto a Linux server.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Glob | A wildcard pattern the shell expands into matching names (`*.log`) | A regular expression (used by `grep`; different rules) |
| Brace expansion | Shell syntax that generates words: `{a,b}`, `{1..3}` | Globbing (which only lists existing files) |
| `--` | "End of options": later words are operands even if they start with `-` | `-` (often means stdin) |
| Hard link | A second name for the same inode | A copy (a copy has its own inode and data) |
| Symbolic link | A file whose content is a path to another file | A Windows shortcut (similar idea, but symlinks are followed by the kernel) |
| Dangling link | A symlink whose target no longer exists | A missing file (the link itself exists) |
| stdin / stdout / stderr | File descriptors 0, 1, 2 | Files on disk (they can point to files, terminals or pipes) |
| Pipe | `\|` connects one command's stdout to the next command's stdin | Redirection to a file (`>`) |
| Archive | One file holding many files and their metadata (tar) | Compression (gzip, zstd), which only shrinks a stream |
| Atomic switch | A change that happens in one indivisible step (rename) | Two steps (delete then create) with a gap in between |

## 5. Architecture and working principles

```mermaid
%% C02-D04 Release directories and the current symlink
flowchart LR
    WEB["Web server or app<br/>always reads<br/>/srv/brewbase-web/current/..."]
    subgraph SRV["/srv/brewbase-web"]
      CUR["current<br/>(symbolic link)"]
      NEW["current.new<br/>(temporary link)"]
      subgraph REL["releases/"]
        R1["20261105/<br/>public/ config/ VERSION"]
        R2["20261112-2/<br/>public/ config/ VERSION"]
      end
      SH["shared/<br/>files kept across releases"]
      AR["archive/<br/>old-releases.tar.gz"]
    end
    WEB --> CUR
    CUR -->|"before: points to"| R1
    NEW -->|"1. ln -s releases/20261112-2 current.new"| R2
    NEW -.->|"2. mv -T current.new current<br/>(one atomic rename)"| CUR
    R1 -.->|"3. later: tar -czf, verify, rm -r"| AR
```

*Figure C02-D04: release directories and the current symlink. Each release is a complete, separate directory; the application only ever uses the path through `current`; switching or rolling back moves one link.*

1. Every release is unpacked into its own directory under `releases/`, named by date or version, and is never changed after deployment.
2. The application and web server are configured with paths through `current/`, never with a release directory name.
3. To deploy, a new link (`current.new`) is created pointing to the new release, then **renamed** over `current`. A rename is one atomic operation, so every request sees either the old release or the new one, never a missing link.
4. Rolling back is the same operation pointing at the previous release: seconds, with nothing to rebuild.
5. Old releases are archived (and the archive verified) before they are deleted, so disk usage stays bounded while history is kept. Files that must survive across releases (uploads, caches) live in `shared/`.

*Alt text: A flow diagram of /srv/brewbase-web. The web server reads through the symbolic link current. Before the switch, current points to release 20261105. Step 1 creates current.new pointing to release 20261112-2; step 2 renames current.new over current in one atomic operation; step 3 later archives old releases into archive/old-releases.tar.gz and removes them. A shared directory holds files kept across releases.*

**What can go wrong in this design**, and how each fault looks, is the subject of the lab:

| Fault | What you observe | Tool that reveals it |
|---|---|---|
| `current` points to a deleted release | `ls -l current` shows the target in red; anything through `current` fails with `No such file or directory` | `readlink -f current`, `find -xtype l` |
| A configuration file was overwritten | The release is live but behaves like an old one | `cat`, `diff`, `find -mmin`/`-newer` to locate a good copy |
| A clean-up "succeeded" but did nothing | Files remain; no error | `ls -la`, knowing what `rm *` expands to |
| Disk filling with hidden files | `df` says full; `du -sh *` cannot account for it | `du -sh .[!.]*`, `find -size +100M` |

**How redirection and pipes work underneath.** Before starting a command, the shell opens the files named in redirections and places them at descriptor 0, 1 or 2 of the new process; for a pipe, the kernel creates a small in-memory buffer, connects the first command's descriptor 1 to its write end and the second command's descriptor 0 to its read end, and runs both commands at the same time. The programs themselves only ever read descriptor 0 and write 1 and 2; they do not know whether those lead to a terminal, a file or another program. That is why the same `grep` works on a file, on a pipe and on your keyboard.

## 6. Real-world engineering examples

**The rollback that took eight seconds.** A food-delivery start-up deploys its site with the release-directory pattern. A new release breaks checkout for one payment method. The on-call engineer runs one atomic link switch back to the previous release directory, confirms checkout works, and opens an incident. The broken release directory is still on disk, unchanged, for the developers to investigate. Without the pattern, rollback would have meant rebuilding and redeploying the old version under pressure.

**The log clean-up that deleted the logs.** An administrator writes `find /var/log/app -delete -name '*.gz' -mtime +30` intending to remove old compressed logs. Because `find` evaluates left to right, `-delete` runs before the tests and empties the whole directory, including today's logs. The team's rule afterwards: every `find ... -delete` is first run with `-print` in place of `-delete`, pasted into the change ticket, and only then executed with `-delete` as the **last** item.

**The archive that could not be restored.** A team archives a customer's data with `tar -czf /backup/cust.tar.gz /srv/data/customer` and deletes the original. Months later the restore extracts into `/srv/data/customer`, overwriting newer files there, because the archive stored absolute-looking paths (GNU tar strips the leading `/` and warns, but the operator ran the restore from `/`). Their runbook now archives with `-C /srv/data customer`, lists the archive before deleting anything, and restores with `-C` into an empty directory first.

## 7. Technical demonstration

Run these on **ubu1** as `learner` in a practice directory (nothing outside `~/l05-demo` is changed). Outputs were produced by running the same commands with GNU coreutils, findutils, grep and tar; times, sizes and inode numbers on your server will differ.

### 7.1 Build a small tree, and meet awkward names

```bash
mkdir -p ~/l05-demo && cd ~/l05-demo
mkdir -p demo/{releases/v1,releases/v2,shared,logs}
cd demo
touch logs/app-{1..3}.log "logs/menu draft.txt"
ls logs
echo logs/*.log
echo logs/app-[12].log
echo logs/*.csv
echo {a,b,c}-{1,2}
```

```text
app-1.log  app-2.log  app-3.log  'menu draft.txt'
logs/app-1.log logs/app-2.log logs/app-3.log
logs/app-1.log logs/app-2.log
logs/*.csv
a-1 a-2 b-1 b-2 c-1 c-2
```

`ls` on a terminal shows `'menu draft.txt'` in quotes to make the space visible. `echo` with a glob shows exactly what a command would receive: the pattern with no match (`*.csv`) is passed through unchanged. Now the space and the dash:

```bash
ls -l logs/menu draft.txt
ls -l "logs/menu draft.txt"
touch -- -rf
rm -rf; echo "exit status $?"
ls -- -rf
rm -v -- -rf
```

```text
ls: cannot access 'logs/menu': No such file or directory
ls: cannot access 'draft.txt': No such file or directory
-rw-rw-r-- 1 learner learner 0 Nov 12 10:14 'logs/menu draft.txt'
exit status 0
-rf
removed '-rf'
```

`rm -rf` (what `rm *` becomes when `-rf` is the only file) runs with no file arguments, removes nothing and, thanks to `-f`, reports nothing: a silent no-op. `--` makes `-rf` a file name.

### 7.2 Hard links, symlinks and an atomic switch

```bash
cd ~/l05-demo/demo
echo v1 > releases/v1/VERSION; echo v2 > releases/v2/VERSION
echo "listen_port=8080" > shared/app.conf
ln shared/app.conf shared/app.conf.hard
ls -li shared/
ln -s releases/v1 current
ls -l current
cat current/VERSION
```

```text
total 8
1442103 -rw-rw-r-- 2 learner learner 17 Nov 12 10:16 app.conf
1442103 -rw-rw-r-- 2 learner learner 17 Nov 12 10:16 app.conf.hard
lrwxrwxrwx 1 learner learner 11 Nov 12 10:16 current -> releases/v1
v1
```

The two names share inode 1442103 and show link count 2: one file, two names. `current` is a separate small file (11 bytes: the length of `releases/v1`). Now switch atomically, then break a link on purpose:

```bash
ln -s releases/v2 current.new && mv -T current.new current
readlink current
readlink -f current
ln -s releases/v0 old
find . -xtype l
cat old/VERSION
```

```text
releases/v2
/home/learner/l05-demo/demo/releases/v2
./old
cat: old/VERSION: No such file or directory
```

`mv -T` treats `current` as a file to replace rather than a directory to move into; without `-T`, `mv current.new current` would move the new link *inside* `releases/v1` (because `current` points to a directory). `readlink -f` gives the final absolute path. `find -xtype l` lists the dangling link `old`, and using it fails with the confusing "No such file or directory" even though `ls` shows it.

### 7.3 Finding things

```bash
cd ~/l05-demo/demo
touch -d "40 days ago" logs/app-1.log
find . -name '*.log' -mtime +30
find . -type f -newer releases/v1/VERSION -print
find logs -name '*.log' -mtime +30 -exec ls -l {} +
find / -name sshd_config -type f 2>/dev/null
```

```text
./logs/app-1.log
./releases/v2/VERSION
./shared/app.conf
./shared/app.conf.hard
-rw-rw-r-- 1 learner learner 0 Oct  3 10:17 logs/app-1.log
/etc/ssh/sshd_config
```

- `-mtime +30`: more than 30 days old, so only the file we back-dated.
- `-newer releases/v1/VERSION`: files modified after that file, here the three written just after it in 7.2 (the hard link appears because it is the same inode with the same time). The order of `find`'s output follows the directory order on disk, not the alphabet.
- `2>/dev/null` hides the many `Permission denied` messages from directories `learner` cannot read; without it the one useful line is buried.

To delete safely, run the exact command with `-print`, read the list, then change only the action: `find logs -name '*.log' -mtime +30 -print` then `find logs -name '*.log' -mtime +30 -delete`.

### 7.4 Streams, pipes and grep

```bash
cd ~/l05-demo/demo
ls logs /nonexistent > out.txt 2> err.txt; echo "exit status $?"
cat err.txt
ls logs /nonexistent > all.txt 2>&1; wc -l all.txt
ls logs /nonexistent 2>&1 > only-out.txt
printf 'latte 3.20\nmocha 3.60\nchai 2.40\n' > menu.txt
grep -n ch menu.txt
grep -c a menu.txt
grep -v chai menu.txt | tee no-chai.txt
wc -l menu.txt no-chai.txt
```

```text
exit status 2
ls: cannot access '/nonexistent': No such file or directory
6 all.txt
ls: cannot access '/nonexistent': No such file or directory
2:mocha 3.60
3:chai 2.40
3
latte 3.20
mocha 3.60
 3 menu.txt
 2 no-chai.txt
 5 total
```

The first command splits the streams into two files (and `ls` exits with status 2 because one argument failed). `> all.txt 2>&1` captures both: one error line plus `logs:` and four names, six lines in total. `2>&1 > only-out.txt` shows the order trap: the error still reaches the screen. `grep -c a` counts *lines* containing `a` (all three). `tee` both prints and saves.

Writing a root-owned file:

```bash
echo "Brewbase ops: changes need a ticket" | sudo tee /etc/motd > /dev/null
cat /etc/motd
```

```text
Brewbase ops: changes need a ticket
```

(`/etc/motd` is shown at login on both distributions; remove the line afterwards with `sudo truncate -s 0 /etc/motd` or leave it as a reminder.)

### 7.5 Archives

```bash
cd ~/l05-demo/demo
tar -czf old.tar.gz releases/v1
tar -tzf old.tar.gz
tar -tvzf old.tar.gz
mkdir restore && tar -xzf old.tar.gz -C restore && find restore
tar --zstd -cf old.tar.zst releases/v1 && ls -l old.tar.*
```

```text
releases/v1/
releases/v1/VERSION
drwxrwxr-x learner/learner   0 2026-11-12 10:16 releases/v1/
-rw-rw-r-- learner/learner   3 2026-11-12 10:16 releases/v1/VERSION
restore
restore/releases
restore/releases/v1
restore/releases/v1/VERSION
-rw-rw-r-- 1 learner learner 174 Nov 12 10:19 old.tar.gz
-rw-rw-r-- 1 learner learner 160 Nov 12 10:19 old.tar.zst
```

`-t` lists without extracting; `-v` adds permissions, owner, size and time. Extraction with `-C restore` recreated the relative paths under `restore/`. Exact archive sizes vary slightly with versions and timestamps; for a few bytes of data the compression headers dominate, so do not judge zstd and gzip on this test.

For Windows colleagues: `sudo apt install -y zip unzip`, then `zip -r menu.zip releases/v2` and `unzip -l menu.zip`.

**Clean up the demonstration:** `cd ~ && rm -r ~/l05-demo` (run `ls ~/l05-demo` first, as the habit says).

**Common errors.** `tar: Removing leading '/' from member names`: you archived an absolute path; tar stored it relative, which is safe, but extract with `-C`. `tar: old.tar.gz: Cannot open: No such file or directory` with `-cfz`: the `f` option took `z` as the file name; put `f` last. `find: paths must precede expression: 'b.log'`: an unquoted `-name *.log` was expanded by the shell; quote the pattern. `ln: failed to create symbolic link 'current': File exists`: use `ln -sfn`, or the atomic `mv -T` pattern.

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_Repair_A_Broken_Release_Directory/README.md`](../labs/LAB05_Repair_A_Broken_Release_Directory/README.md). It is the module's **troubleshooting lab**: you start from a symptom, not from instructions.

- **Objective:** a setup script installs a fake brewbase-web release tree under `/srv/brewbase-web` with a `current` symlink, then breaks it in four ways. Starting from the ticket "the site serves an old menu", find and fix every fault, then archive the old releases.
- **Environment and cost:** ubu1 (repeat on rocky1 if you like); free; 60-90 minutes. Needs `sudo` (the tree is in `/srv`) and about 2.5 GB of free space in `/` for the deliberately stray files.
- **You will:** collect evidence before changing anything; repair a dangling symlink atomically; find a good configuration copy by its timestamp; remove a file named `-rf`; find disk space hidden in a dot-directory; create, verify and keep an archive before deleting old releases; write an incident note.
- **Validation:** `bash check.sh` verifies the symlink target, the served menu, the configuration checksum, the clean-up, the free space and the archive contents.

Do not restore a snapshot to "fix" it: find the causes. **Browser practice:** this lesson's page offers the same file, text and archive exercises in a browser terminal, with a checker for the outputs.

## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| `cp: -r not specified; omitting directory` | Copying a directory without `-r` (or `-a`) | `cp -a src dst` |
| A copied release has the wrong owner or old timestamps lost | Plain `cp -r` | `cp -a` keeps metadata |
| `mv current.new current` put the link *inside* the old release | `current` is a link to a directory, so `mv` moved into it | `mv -T current.new current` |
| `No such file or directory` for a name `ls` shows | Dangling symlink | `readlink -f name`; `find -xtype l` |
| `rm *` in a directory "did nothing" or deleted too much | A file named like an option (`-rf`, `-i`) | `ls -la`; `rm -- name` or `rm ./name`; in scripts `rm -- *` |
| `du -sh *` totals far less than `df` reports | Hidden directories are not matched by `*`; or deleted files still held open | `du -sh .[!.]*`; `find -size +100M`; open deleted files in C02-L17 |
| `find: paths must precede expression` | Unquoted `-name *.log` expanded by the shell | Quote: `-name '*.log'` |
| `find ... -delete` removed more than intended | `-delete` placed before the tests | Always test with `-print`; `-delete` last |
| A log file is suddenly empty | `> file` used instead of `>> file` | Restore from backup; check every `>` before Enter |
| `sudo echo x > /etc/file`: `Permission denied` | Redirection is done by your shell, not by sudo | `echo x \| sudo tee /etc/file` |
| Stuck in vim | Normal mode versus insert mode | Esc, Esc, `:q!` Enter |
| `tar: Cannot open: No such file or directory` with `-cfz` | `f` took the next letter as the file name | Keep `f` last: `-czf name.tar.gz` |

**Debugging procedure for "the files are not what I expect":** (1) look without changing: `ls -la`, `ls -l` on links, `readlink -f`; (2) find what changed recently: `find /path -mmin -120 -ls`; (3) compare: `diff old new`, `sha256sum` (C01-L05) for exact equality; (4) back up before fixing: `cp -a`; (5) fix one thing, re-test, then the next.

**Security mistakes.** Running `curl ... > /usr/local/bin/tool` without reading the content; making files world-writable to "fix" a copy problem (C02-L07); leaving archives of configuration (with passwords) in `/tmp` or web-served directories; extracting archives from untrusted sources as root (they can contain paths that overwrite system files; list them first with `tar -tf`).

## 10. Best practices

- **Look, then act**: run `ls`/`find -print` with the same arguments before `rm`/`-delete`.
- **Copy before you edit** (`cp -a file file.YYYY-MM-DD`), and compare afterwards with `diff`.
- **Use `cp -a`** for anything whose permissions, owners or timestamps matter.
- **Quote every variable and pattern** in commands you will reuse (`"$file"`, `-name '*.log'`), and end options with `--` when names come from elsewhere.
- **Use the release-directory pattern** with an atomic link switch for anything you deploy, and keep `shared/` separate.
- **Watch logs with `tail -F`** (or `journalctl -f`, C02-L12) while you reproduce a problem.
- **Archive, verify, then delete**: never remove originals until `tar -tf` has shown the archive contains them.
- **Prefer zstd** for large archives on modern systems; use **zip** only for exchange with Windows users.
- **Learn the vim survival keys** even if you prefer nano: a rescue shell may have nothing else.

## 11. Knowledge check

1. **(Multiple choice)** Which command copies a release directory keeping permissions, owners, timestamps and links?
   a) `cp -r` b) `cp -a` c) `mv` d) `cp -i`
2. **(Multiple choice)** In a directory whose only entry is a file named `-rf`, what does `rm *` do?
   a) Deletes the file b) Deletes everything on the system c) Nothing, silently d) Asks for confirmation
3. **(Conceptual)** Explain the difference between a hard link and a symbolic link, and which one you would use for `current` in a release directory, and why.
4. **(Output interpretation)** `ls -l /srv/app` shows `lrwxrwxrwx 1 root root 19 Nov 12 11:31 current -> releases/20261112-1`, and `cat /srv/app/current/VERSION` fails with `No such file or directory`. What is wrong, and which command proves it?
5. **(Practical)** Write a `find` command that lists files under `/var/log` larger than 100 MiB and older than 7 days, and then the version that deletes them safely.
6. **(Practical)** What is the difference between `cmd > out.log 2>&1` and `cmd 2>&1 > out.log`?
7. **(Scenario)** `df -h /` shows 98% used, but `sudo du -sh /srv/*` adds up to only 300 MB on a server whose data lives in `/srv`. Give two possible explanations and the command you would run for each.
8. **(Practical)** You must give a Windows-using colleague the contents of `releases/20261112-2/public` and keep a Linux backup of the whole release with permissions. Which two commands do you run?
9. **(Scenario)** You opened `/etc/hosts` in vim, pressed some keys, and now the bottom line shows `-- INSERT --` and the file looks changed. How do you leave without saving anything?
10. **(Conceptual)** Why is `ln -s new current.new && mv -T current.new current` safer than `rm current && ln -s new current` on a busy web server?

Answers with explanations: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 12. Practical assignment

**A release-switch helper and its paper trail.** Brewbase wants to stop hand-typing release switches. Without writing a full script (that is C02-L24 and C06-L10), produce a **runbook** of exact commands, tested on ubu1, for these tasks on a copy of the lab tree (`sudo cp -a /srv/brewbase-web ~/bb-test` after repairing C02-LAB05, then `sudo chown -R learner: ~/bb-test`):

1. **Deploy** a new release `20261119` (create it from `20261112-2` with `cp -a`, then change its `VERSION`), switching `current` atomically.
2. **Roll back** to `20261112-2` atomically, and show with `readlink` before and after.
3. **Find** every file in the tree changed in the last 30 minutes, and every dangling symlink.
4. **Record**: append one line per action to `deploy.log` with the date (`date -u +%FT%TZ`), using `>>` (never `>`), and show the last three lines with `tail`.
5. **Archive** every release except the live one and the previous one into `archive/releases-YYYYMMDD.tar.zst`, list it to prove it is complete, and only then delete those releases.
6. **Search**: find which release directories contain `menu_file=public/menu-winter.html` with one `grep` command.

**Acceptance criteria:**
- Every command in the runbook has been run, and its output (or a short extract) is shown.
- No step leaves `current` missing at any moment (atomic rename used for both switches).
- The archive is listed with `tar -tf` before the `rm`, and the `rm` names exact directories, not a wildcard.
- `deploy.log` grew by exactly one line per action and kept its earlier contents.

Hints (open only after a real attempt): [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Reference solution (open last): [`../exercises/L05_solution.md`](../exercises/L05_solution.md)

## 13. Lesson summary

- `mkdir -p`, `cp -a`, `mv`, `rm -r` and `rmdir` manage files and trees; there is no undo, so **look first, copy before editing** and avoid wildcards in destructive commands.
- The shell expands **globs** (`*`, `?`, `[...]`) and **braces** (`{a,b}`, `{1..3}`) before the command runs; `*` skips hidden names.
- Protect awkward names with quotes or `\`; end options with **`--`** (or use `./name`) for names starting with `-`.
- **Hard links** are extra names for one inode; **symbolic links** hold a path and can dangle. Release directories plus an atomically switched `current` symlink give instant deploys and rollbacks.
- **`find`** combines tests (`-name`, `-type`, `-size`, `-mtime`, `-user`, `-newer`) with actions (`-print`, `-ls`, `-exec ... {} +`, `-delete` last).
- **stdin, stdout, stderr** are descriptors 0, 1, 2; `>`, `>>`, `2>`, `2>&1`, `|` and `tee` rewire them; order matters, and `sudo tee` writes root-owned files.
- `cat`, `less`, `head`, `tail -f`, `wc` and `grep` read and search text; `nano` edits easily; in `vim`, Esc then `:q!` always gets you out.
- **`tar -czf` / `-tzf` / `-xzf -C`** (or `--zstd`) create, list and extract archives; verify before deleting; use zip for Windows.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line](https://linuxcommand.org/) (William Shotts): the chapters on manipulating files, redirection and expansion go deeper than this lesson.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and contributors): compact advice on `find`, pipes, `less` and safe habits.
- [SadServers](https://sadservers.com/) (SadServers): free browser-based broken servers; several early scenarios are about full disks and misplaced files, like C02-LAB05.
