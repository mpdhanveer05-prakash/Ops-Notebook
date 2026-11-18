---
id: C09-L01
course: C09
module: C09-M1
title: Why version control, and setting Git up properly
level: foundation
type: mixed
estimated_minutes: 75
prerequisites: [C02-L03]
environment: local-vm
cost: "Free"
tools: ["Git 2.4x on the host (Git for Windows, Xcode command-line tools or Homebrew on macOS, distribution package on Linux)", "Git 2.43 on ubu1 (Ubuntu Server 24.04 LTS, C02-L02)", "nano, vim or VS Code as the commit-message editor", "file (preinstalled on Ubuntu and in Git Bash)"]
diagrams: [C09-D01]
labs: [C09-LAB01]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Why version control, and setting Git up properly

## 1. Lesson introduction

Open the shared operations folder of almost any small team that does not use version control and you will find something like this: `check-orders.sh`, `check-orders.sh.bak`, `check-orders.sh.old`, `check-orders-ASHA.sh` and `check-orders_final_v2_really_final.sh`. Which one is running on the server? Which one fixed the timeout bug? Who changed the port number in `app.conf` on Friday evening, and what did the file say before? Nobody knows, and the only way to find out is to compare files by eye and ask around.

Brewbase's operations team hit exactly this. After a Friday change, the order-checking job started paging the on-call engineer every five minutes. The script on the server differed from every copy in the shared folder, nobody remembered editing it, and rolling back meant guessing which `.bak` file was the last good one. The fix took four hours. With version control it would have taken two commands: one to see what changed and who changed it, one to put the previous version back.

**Version control** records every change to a set of files: what changed, who changed it, when, and why. It lets several people work on the same files at the same time and combine their work, and it lets anyone return to any earlier state with confidence. **Git** is the version control system that almost every engineering team uses today, for application code and, in DevOps, for everything else: infrastructure definitions, configuration, pipeline files and the desired state of whole clusters.

This lesson explains the problem version control solves and the two main designs (centralised and distributed). Then it does something many tutorials skip: it **sets Git up properly** on Windows, macOS and Linux, so that your identity, default branch, editor, line endings and file permissions behave the same on every machine you use. Most of the strange errors teams see when Windows and Linux machines share a repository come from skipping this step.

**The problem this lesson solves:** without version control and a consistent Git setup, you cannot say what changed, undo a bad change safely, or share scripts between Windows and Linux machines without breaking them.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Work at a shell prompt, run commands with options and arguments, read `--help` | [C02-L03](../../02_Linux_Administration/lessons/L03_The_Terminal_And_The_Shell.md) |
| Create, edit and view files; edit a file with `nano` or basic `vim` | [C02-L05](../../02_Linux_Administration/lessons/L05_Working_With_Files_Text_And_Archives.md) |
| Install a package with `apt` or `dnf` | [C02-L09](../../02_Linux_Administration/lessons/L09_Package_Management_With_Apt_And_Dnf.md) |
| Start and log in to the **ubu1** VM | [C02-L02](../../02_Linux_Administration/lessons/L02_Build_A_Reproducible_Linux_Lab_Ubuntu_Server_And_Rocky_Linux.md) |
| Describe the software development lifecycle and why teams review changes | [C01-L16](../../01_IT_Fundamentals/lessons/L16_The_Software_Development_Lifecycle.md) |

**Refresher (C01-L16):** software moves through planning, building, testing, releasing and operating. Changes are made in small steps, reviewed by another person and then integrated. Version control is the tool that holds those steps, the review history and every released version.

**Self-check:**
1. Which command shows a file's permissions, including the execute bit?
2. In `nano`, how do you save and leave?
3. Which command installs a package called `git` on Ubuntu?

Answers: (1) `ls -l`. (2) Ctrl+O, Enter to save, then Ctrl+X to exit. (3) `sudo apt install git`.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the problems version control solves for an individual, for a team and for operations work.
2. **Compare** centralised and distributed version control, and name where each is still used today.
3. **Install and configure** Git with your identity, the default branch `main`, an editor and line-ending settings on Windows, macOS and Linux, and **find** where each setting comes from.
4. **Explain** why line-ending and file-mode settings matter in mixed Windows and Linux teams, and **fix** a repository with `.gitattributes`.

## 4. Conceptual explanation

### 4.1 `final_v2_really_final`: the problem in pictures

Here is a real-looking listing of a shared folder before version control:

```text
ops-scripts/
├── check-orders.sh                      ← which one runs on the server?
├── check-orders.sh.bak                  ← a backup of what, from when?
├── check-orders.sh.old
├── check-orders-ASHA.sh                 ← Asha's experiment, or the fix?
├── check-orders_final_v2_really_final.sh
├── app.conf
├── app.conf.20261030
└── app.conf.before-ben-changed-it
```

The folder answers none of the questions a team actually asks:

| Question | Without version control | With version control |
|---|---|---|
| What changed between yesterday and today? | Compare files by eye, if you kept a copy | `git diff` or `git log -p` shows every changed line |
| Who changed this line, and why? | Ask around | Every change records an author, a time and a message |
| Can we go back to the version from last Tuesday? | Only if someone happened to copy it | Every recorded state can be restored exactly |
| Can two people edit the same script this week? | One overwrites the other | Each works separately; Git combines (merges) the work |
| Which version is running on the server? | Unknown | A recorded version (a commit or a tag, C09-L10) is deployed |

So version control solves three groups of problems:

- **For you alone:** an undo that never runs out, a diary of why you changed things, and freedom to experiment because you can always go back.
- **For a team:** parallel work on the same files, a record of who did what, and a place to review changes before they are accepted (pull requests, C09-L09).
- **For operations:** an audit trail of every change to production systems, fast and exact rollback, and the ability to rebuild a server or a whole environment from what is recorded (section 4.4).

### 4.2 What Git tracks: snapshots, not file diffs

A **repository** (repo) is a project folder plus its complete recorded history. Each recorded step is a **commit**: a snapshot of **every tracked file in the project** at one moment, with the author, the time, a message and a link to the commit before it.

Many people imagine that Git stores a list of differences ("line 12 changed from 5 to 10"). That is how some older systems work, and it is how Git *shows* changes to you, but it is not what a commit *is*. A Git commit records the complete state of the project. When you ask "what changed?", Git compares two snapshots and calculates the differences on the fly.

That sounds wasteful, but it is not, for two reasons you will see in C09-L03:

- A file that did not change between commits is **not stored again**: the new snapshot simply points at the same stored content as the old one.
- Stored content is compressed, and Git later packs similar versions of files together efficiently.

Thinking in snapshots makes Git predictable. Switching to an older commit means "make my folder look exactly like that snapshot". Comparing two commits means "compare two complete states of the project". You never have to replay a chain of changes in your head.

**What Git does not track.** Git tracks file *contents*, file *names and paths*, and one permission: whether a file is **executable**. It does not track owners, groups, other permission bits, timestamps or empty directories. A deployment that needs `/etc/brewbase/app.conf` owned by `root` with mode `640` must set that itself (with `install`, Ansible in C14, or a package); Git will not remember it.

### 4.3 Centralised and distributed version control

There are two broad designs. Figure C09-D01 in section 5 shows both side by side.

**Centralised version control** keeps the one true history on a **central server**. Each person has a *working copy*: the files at one version, without the history. To record a change (commit), view history or compare old versions, you contact the server. **Subversion** (SVN, from 2000) is the best-known open-source example; **Perforce Helix Core** is a commercial one.

- Strengths: one obvious source of truth; fine-grained permissions on directories; file locking ("I am editing this 3D model, nobody else may"), which matters for large binary files that cannot be merged; clients need little disk space.
- Weaknesses: no network, no commits and no history. The server is a single point of failure for the whole team's work. Branching has traditionally been heavier.
- **Where you still meet it:** game studios and visual-effects companies (Perforce handles huge binary assets and locking well), some long-lived corporate and government codebases on Subversion, and older open-source projects' archives.

**Distributed version control** gives **every copy the complete history**. When you **clone** a repository you receive every commit ever made. Committing, viewing history, comparing versions and creating branches are all **local** operations: fast, and possible on a train. Sharing is a separate, explicit step: you **push** your commits to another copy, and **fetch** (or pull) other people's commits from it. Teams still agree on one shared copy (on GitHub, GitLab, Bitbucket Cloud or their own server) as the official one, but that is a convention, not a technical requirement. **Git** (2005) and **Mercurial** (2005) are the distributed systems you will hear about.

- Strengths: fast local work; every clone is a full backup; cheap branches; flexible workflows (forks, pull requests).
- Weaknesses: large binary files bloat every clone (Git LFS stores them separately); more concepts to learn (local versus remote history); file locking is not built in.
- **Where you meet it:** almost everywhere. Git dominates both open-source and company development. Mercurial still exists but most large projects that used it have moved to Git.

| | Centralised (Subversion, Perforce) | Distributed (Git, Mercurial) |
|---|---|---|
| Where the full history lives | Only on the server | In every clone |
| Commit without the network | No | Yes |
| What "commit" means | Send the change to the server | Record a snapshot locally; push it later |
| Branches | Directory copies on the server (SVN); streams (Perforce) | Lightweight pointers (C09-L03), created in milliseconds |
| Large binary files and locking | Strong | Needs extensions (Git LFS, platform locking) |
| Server down | Team cannot commit or see history | Team keeps working; shares later |

### 4.4 Git in operations work

You might expect version control to be a developer's tool. In modern operations it is at least as important, because almost everything an operations team manages is now a text file:

- **Scripts and runbooks**: the Bash scripts from C02 and C06, health checks, incident notes.
- **Configuration**: NGINX, systemd units (C02-L11), application settings, monitoring rules.
- **Infrastructure as code**: Terraform files that describe networks and servers (C13) and Ansible playbooks that configure them (C14).
- **Pipelines**: the files that tell a CI/CD system how to build, test and deploy (C11) live in the same repository as the code.
- **GitOps**: in Kubernetes (C15), a tool such as Argo CD or Flux continuously makes the cluster match what a Git repository says. A change to production *is* a reviewed commit.

The rule that follows is simple: **if a change to a file could break production, that file belongs in Git**, and changes to it go through the same history and review as code. Secrets (passwords, keys, tokens) are the exception: they never go into Git (C09-L02 explains how to keep them out).

### 4.5 Installing Git

The course needs **Git 2.4x or later** (any 2.40 or newer release) on your host computer and on ubu1.

**Linux (ubu1, Ubuntu 24.04).** Ubuntu Server usually has Git preinstalled. Check, and install if missing:

```bash
# ubu1
git --version || sudo apt install -y git
```

Ubuntu 24.04 ships Git **2.43.0**; distributions keep the version they released with and add security fixes, so do not expect the newest release there. On **rocky1** (Rocky Linux 9) use `sudo dnf install -y git`.

**Windows.** Install **Git for Windows** from git-scm.com (or with `winget install --id Git.Git -e`). It includes **Git Bash** (a Bash shell with the usual Unix tools, which this course uses on Windows), and **Git Credential Manager** (which stores your login for HTTPS remotes, C09-L08). The installer asks several questions; three of them matter here, and you will set them explicitly anyway:

| Installer question | Choose | Why |
|---|---|---|
| Default editor | nano, or VS Code if you use it | You must be able to write commit messages comfortably |
| Name of the initial branch | "Override ... `main`" | The course and the platforms use `main` |
| Line ending conversions | "Checkout Windows-style, commit Unix-style" (the default) | Sets `core.autocrlf=true`; section 4.8 explains it |

**macOS.** Run `git --version` in Terminal. If Git is missing, macOS offers to install the **Xcode command-line tools**, which include a Git build from Apple (usually a little behind). For the latest release use Homebrew: `brew install git`.

Check that every machine reports a version of 2.40 or later:

```bash
git --version
```

```text
git version 2.43.0
```

(That is ubu1. Git for Windows prints a suffix such as `git version 2.56.0.windows.4`.)

### 4.6 Where configuration lives: system, global and local

Git reads settings from several files and combines them. Later (more specific) levels override earlier ones:

| Level | Option | File | Applies to | Typical use |
|---|---|---|---|---|
| **System** | `--system` | `/etc/gitconfig` on Linux; `C:\Program Files\Git\etc\gitconfig` (or under your user profile for per-user installs) on Windows | Every user on the machine | Installer defaults |
| **Global** | `--global` | `~/.gitconfig` (or `~/.config/git/config`) | You, in every repository | Identity, editor, default branch, line endings |
| **Local** | `--local` (the default when writing inside a repository) | `.git/config` in the repository | One repository | Remotes, branch tracking, per-project overrides |

A value set at the local level wins over global, which wins over system. Two commands answer "what is my setting, and where does it come from?":

```bash
git config --list --show-origin --show-scope   # every setting, with its file and level
git config --show-origin core.autocrlf         # the value that is in effect for one setting
```

`--show-origin` is the single most useful debugging option for configuration problems: when Git behaves unexpectedly, it tells you which file to fix.

**What changed:** Git 2.46 (2024) added subcommands such as `git config set`, `git config get` and `git config list`. The classic forms used in this course (`git config --global name value`, `git config --get name`, `git config --list`) still work in every version, including the 2.43 on Ubuntu 24.04, so we use them. You will see the new forms in Git's own hints and in recent documentation.

### 4.7 The essential settings: identity, default branch and editor

**Identity: `user.name` and `user.email`.** Every commit records an *author* (who wrote the change) and a *committer* (who recorded it), each as a name and an email address. Git takes them from these two settings and refuses to commit if they are missing. They are **labels, not logins**: Git does not check them, and they have nothing to do with how you authenticate to a server (that is SSH keys or tokens, C09-L07 and C09-L08). Two consequences:

- Use the **same identity on every machine** you work from, so your history is consistent and hosting platforms can link your commits to your account. Use the email address you register with the platform; GitHub and GitLab also offer a private "noreply" address if you do not want your real address in public history (C09-L08).
- Because anyone can type any name, a commit's author field proves nothing. Teams that need proof use **signed commits** (C09-L13).

**Default branch: `init.defaultBranch main`.** A **branch** is a named line of development (C09-L03 and C09-L04 explain exactly what it is). When you create a repository, Git creates a first branch. Historically it was called `master`. GitHub, GitLab and Bitbucket Cloud have used `main` for new repositories since 2020-2021, and most teams followed. Git itself still defaults to `master` unless you configure otherwise, and prints a long hint every time you run `git init` without the setting. Git's published plan for **Git 3.0** changes the default to `main` for new repositories; as of this lesson (2026-11) Git 3.0 has no release date. Setting `init.defaultBranch` to `main` today gives you the future behaviour now and silences the hint.

**Editor: `core.editor`.** Git opens an editor when it needs a longer message (a commit without `-m`, a merge message, an interactive rebase in C09-L06). If you have never set it, Git uses the `GIT_EDITOR`, `VISUAL` or `EDITOR` environment variable, and falls back to `vi`, which strands many beginners. Choose one you can use:

| Editor | Setting | Note |
|---|---|---|
| nano | `git config --global core.editor nano` | Simplest; available on ubu1 and in Git Bash |
| vim | `git config --global core.editor vim` | Save and quit with Esc, `:wq`, Enter |
| VS Code | `git config --global core.editor "code --wait"` | `--wait` makes Git wait until you close the tab; without it Git sees an empty message and aborts |

Set the editor on each machine to something that exists *on that machine*: VS Code on your laptop, nano on ubu1.

### 4.8 Line endings: why Windows and Linux disagree

Text files end each line with an invisible control character. Linux and macOS use one byte, **LF** (line feed, `\n`, byte 0x0A). Windows tools traditionally use two, **CRLF** (carriage return then line feed, `\r\n`, bytes 0x0D 0x0A). Most modern editors cope with either, but many programs do not:

- **Bash treats the CR as part of the command.** A script saved with CRLF fails on Linux with errors such as `$'\r': command not found`, or `/usr/bin/env: 'bash\r': No such file or directory` on the first line.
- **Configuration parsers** may read `listen_port=8080\r` as an invalid number.
- **Diffs become useless.** If one person's editor converts a file from LF to CRLF, Git sees *every line* as changed, hiding the one line that really changed and causing conflicts with everyone else.

Git can convert line endings as files enter and leave the repository. The rule teams use is: **store LF in the repository**, and convert only in the working folder if a tool on Windows really needs CRLF. There are two mechanisms.

**1. `core.autocrlf`: a personal setting for each machine.**

| Value | When you add a file to Git | When Git writes the file into your folder | Use on |
|---|---|---|---|
| `true` | CRLF is converted to LF | LF is converted to CRLF | Windows (the Git for Windows default) |
| `input` | CRLF is converted to LF | No conversion | Linux and macOS |
| `false` | No conversion | No conversion | When `.gitattributes` handles everything (see below) |

Its weakness is that it depends on every team member configuring their machine correctly. One person with the wrong setting can commit CRLF files.

**2. `.gitattributes`: a rule file committed in the repository.** It travels with the repository, so it applies to everyone who clones it, regardless of their personal settings, and **it overrides `core.autocrlf`** for the paths it covers. A typical file:

```text
# .gitattributes: line-ending rules for everyone who clones this repository
* text=auto
*.sh   text eol=lf
*.ps1  text eol=crlf
*.png  binary
```

- `* text=auto`: Git decides for each file whether it is text; text files are **stored with LF** in the repository.
- `*.sh text eol=lf`: shell scripts are text and are **always written to the working folder with LF**, even on Windows, so they run in Bash everywhere.
- `*.ps1 text eol=crlf`: PowerShell scripts get CRLF in the working folder (some Windows tools expect it); they are still stored as LF.
- `*.png binary`: never convert, diff or text-merge this file.

When you add `.gitattributes` to a repository that already contains CRLF files, the files already committed do not change by themselves. `git add --renormalize .` re-applies the rules to every tracked file so the next commit stores them correctly (section 7.4).

**A word about the warnings.** On Windows with `core.autocrlf=true`, Git prints warnings such as `in the working copy of 'health.sh', CRLF will be replaced by LF the next time Git touches it`. That is information, not an error: Git is telling you it will normalise the file as configured.

### 4.9 File mode and executable scripts

Git records one permission bit per file: whether it is **executable**. In Git's own listing (`git ls-files -s`) a normal file has mode `100644` and an executable one `100755`. When you clone a repository on Linux, files recorded as `100755` are created executable, so `./deploy.sh` works straight away.

The setting **`core.fileMode`** tells Git whether to trust the executable bit of files in your working folder:

- On **Linux and macOS** it is `true`: if you run `chmod +x deploy.sh`, `git status` reports a mode change and you can commit it.
- On **Windows** filesystems there is no execute bit, so Git sets `core.fileMode=false` in each new repository and ignores the working folder's bit. To mark a script executable from Windows you must tell Git directly: `git add --chmod=+x deploy.sh` for a new file, or `git update-index --chmod=+x deploy.sh` for a tracked one.

Two common failures come from this:

- A script written on Windows is committed as `100644`; on ubu1 it is checked out without the execute bit and `./deploy.sh` fails with `Permission denied` (C02-L08's error, from a new cause).
- On Linux, a repository on a filesystem that does not keep Unix permissions (a VirtualBox shared folder or a USB stick formatted as exFAT, for example) shows every file as "changed: mode 100644 → 100755". The fix there is `git config core.fileMode false` in *that repository only* (a local setting), not globally.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Version control | Recording every change to a set of files, with who, when and why, so any state can be restored and work can be combined | Backups (which keep copies, not a history of changes with reasons) |
| Repository | A project folder plus its complete history (in Git, the hidden `.git` directory) | The hosting website that stores a copy of it |
| Commit | A recorded snapshot of the whole project with author, time, message and parent | A diff (Git computes diffs between snapshots) |
| Centralised VCS | One server holds the history; clients have working copies (Subversion, Perforce) | "Has a central server": distributed teams have one too, by convention |
| Distributed VCS | Every clone holds the full history; sharing is push and fetch (Git, Mercurial) | "No server at all" |
| Clone | A complete copy of a repository, including history | Downloading a ZIP of the files (no history) |
| Configuration level | System, global or local settings file; more specific levels win | Environment variables (which Git also reads for some settings) |
| `init.defaultBranch` | The name of the first branch in new repositories | Renaming a branch in an existing repository (`git branch -m`) |
| LF, CRLF | Line endings: `\n` (Linux, macOS) and `\r\n` (Windows) | Character encoding (UTF-8 and so on) |
| `core.autocrlf` | Per-machine line-ending conversion: `true`, `input` or `false` | `.gitattributes`, which is per-repository and overrides it |
| `.gitattributes` | A committed file of per-path rules, including `text`, `eol` and `binary` | `.gitignore` (which lists files *not* to track, C09-L02) |
| File mode | Git's record of whether a file is executable (`100755`) or not (`100644`) | Full Unix permissions and ownership, which Git does not track |

## 5. Architecture and working principles

### 5.1 Two ways to share history

```mermaid
%% C09-D01 Centralised vs distributed version control
flowchart LR
    subgraph CVCS["Centralised (Subversion, Perforce)"]
      direction TB
      S1[("Central server<br/>the only full history")]
      A1["Asha's workstation<br/>working copy only"]
      B1["Ben's workstation<br/>working copy only"]
      C1["Build server<br/>working copy only"]
      A1 <-->|"1. commit / update<br/>(network needed)"| S1
      B1 <-->|"commit / update"| S1
      C1 -->|"checkout"| S1
    end
    subgraph DVCS["Distributed (Git, Mercurial)"]
      direction TB
      S2[("Shared repository<br/>GitHub, GitLab, Bitbucket or ubu1<br/>full history")]
      A2[("Asha's laptop<br/>full history")]
      B2[("Ben's laptop<br/>full history")]
      C2[("Build server<br/>full history")]
      A2 -->|"2. commit, log, diff, branch<br/>(local, no network)"| A2
      A2 <-->|"3. push / fetch"| S2
      B2 <-->|"push / fetch"| S2
      C2 -->|"clone / fetch"| S2
    end
```

*Figure C09-D01: centralised versus distributed version control. In the centralised model only the server has the history; in the distributed model every copy does, and the shared repository is the agreed meeting point.*

1. **Centralised:** Asha edits files in her working copy. To commit, she sends the change to the central server, which assigns it the next revision number. To see history or another person's work she asks the server (`update`, `log`). If the server is unreachable she can edit but cannot commit or browse history.
2. **Distributed:** Asha's laptop holds a full repository. Committing, viewing the log, comparing versions and creating branches happen locally, with no network.
3. When she is ready, Asha **pushes** her new commits to the shared repository, and Ben **fetches** them into his own copy. The build server clones and fetches the same way. Any copy could become the shared one if the server were lost, because every copy has the whole history.

*Alt text: Two side-by-side models. On the left, a central server holds the only full history and three workstations hold only a working copy each, so commit and log need the network. On the right, every workstation and the shared hosting server hold a complete repository with full history; commits and history are local and push and pull exchange commits.*

### 5.2 How Git finds a setting

Every time a Git command runs, it builds its configuration in layers:

1. Read the **system** file (installer defaults for everyone on the machine).
2. Read the **global** file in your home directory and let its values replace system values.
3. If the command runs inside a repository, read **`.git/config`** and let its values replace both.
4. Apply any `-c name=value` given on the command line for this one command (useful in scripts and in this course's lab scripts).
5. For per-path behaviour such as line endings, consult **`.gitattributes`** in the repository, which overrides `core.autocrlf` for the paths it matches.

```text
            lowest priority                                   highest priority
  system  ─────►  global  ─────►  local (.git/config)  ─────►  git -c name=value
  /etc/gitconfig  ~/.gitconfig    one repository              one command only

  Per path:  .gitattributes (committed, shared by everyone)  overrides  core.autocrlf
```

This is why "it works on my machine" happens with Git: two people can have different global or system settings. `git config --list --show-origin --show-scope` makes the layers visible, and a committed `.gitattributes` removes the personal settings from the line-ending question entirely.

### 5.3 What happens to a file's line endings

Follow one shell script written on Windows through a repository that has `*.sh text eol=lf` in `.gitattributes`:

1. Asha's editor saves `health.sh` with CRLF in her working folder.
2. `git add health.sh` converts CRLF to LF *on the way into* Git: the stored copy has LF.
3. `git commit` records that LF version.
4. Ben clones on ubu1: Git writes `health.sh` with LF (the `eol=lf` rule), and its mode is `100755` if it was committed as executable.
5. On Asha's laptop, Git also writes the file with LF because of `eol=lf`; Git Bash and modern editors handle LF without trouble.

Without the rule, and with a team member whose `core.autocrlf` is `false`, step 2 stores CRLF, and step 4 delivers a broken script to the server.

## 6. Real-world engineering examples

**The cron job that worked on the laptop.** A two-person operations team keeps its backup scripts in Git. One engineer edits on Windows with `core.autocrlf=false` (he unticked the installer option years ago). The scripts run fine when he tests them in Git Bash, which ignores the carriage returns, but the nightly cron job on the Linux backup server fails with `$'\r': command not found` and no backup is taken for three nights. The fix is one committed `.gitattributes` with `*.sh text eol=lf`, one `git add --renormalize .` commit, and a monitoring alert on backup age. The lesson the team wrote in their runbook: settings that matter to everyone go in the repository, not on individual laptops.

**Who changed the firewall rule?** A retail company's network team moves its firewall and load-balancer configuration into Git. Two months later, a rule change blocks payments from one region. Instead of a conference call asking who touched the firewall, the on-call engineer runs `git log -p -- firewall/rules.conf`, sees a commit from the previous afternoon with the author, the time and the message "tighten egress for PCI audit", reverts it (C09-L11), and opens a conversation with the author. Version control turned an investigation into a two-minute lookup.

**A game studio with two systems.** A studio keeps its server code, build scripts and infrastructure definitions in Git, but its multi-gigabyte textures, sound and video in Perforce, because artists need exclusive locks on binary files that cannot be merged and the clones would otherwise be enormous. The build pipeline reads from both. This is the normal answer to "is centralised version control dead?": it survives where huge binary assets and locking matter more than offline work and cheap branches.

## 7. Technical demonstration

The commands below were run in **Git Bash with Git for Windows 2.56** in a fresh home folder (paths are normalised in the outputs: the home folder to `C:/Users/asha`, the Git installation to `C:/Program Files/Git`). On ubu1 the commands are identical; differences in the output are noted after each block. Blob contents are the same everywhere, but commit IDs (the hex codes in `git log`) depend on the author and time, so yours will differ.

### 7.1 Check the version and the starting configuration

```bash
# Git Bash on Windows, Terminal on macOS, or ubu1
git --version
git config --global --list
```

```text
git version 2.56.0.windows.4
fatal: unable to read config file 'C:/Users/asha/.gitconfig': No such file or directory
```

- The `fatal` message simply means you have **no global configuration yet**. On ubu1 it reads `'/home/learner/.gitconfig'`.
- `git --version` on ubu1 prints `git version 2.43.0`. Anything from 2.40 up is fine for this course.

Look at what the installer already set, with the file each value comes from:

```bash
git config --list --show-origin --show-scope
```

```text
system  file:C:/Program Files/Git/etc/gitconfig    diff.astextplain.textconv=astextplain
system  file:C:/Program Files/Git/etc/gitconfig    http.sslbackend=schannel
system  file:C:/Program Files/Git/etc/gitconfig    core.autocrlf=true
system  file:C:/Program Files/Git/etc/gitconfig    core.symlinks=false
system  file:C:/Program Files/Git/etc/gitconfig    pull.rebase=false
system  file:C:/Program Files/Git/etc/gitconfig    credential.helper=manager
system  file:C:/Program Files/Git/etc/gitconfig    init.defaultbranch=master
```

(Extract, with tabs shown as spaces. Your list depends on the installer choices you made; this installation had kept the `master` branch name, which is why you will set it explicitly.) Notice `credential.helper=manager`: that is Git Credential Manager, used for HTTPS logins in C09-L08. On a fresh ubu1 this command prints **nothing**: Ubuntu's package does not create a system file.

### 7.2 Set the baseline for every machine

```bash
git config --global user.name "Asha Rao"
git config --global user.email "asha.rao@example.com"
git config --global init.defaultBranch main
git config --global core.editor nano          # or "code --wait" on a laptop with VS Code
git config --global core.autocrlf true        # Windows; use input on ubu1 and macOS
git config --global --list --show-origin
```

```text
file:C:/Users/asha/.gitconfig   user.name=Asha Rao
file:C:/Users/asha/.gitconfig   user.email=asha.rao@example.com
file:C:/Users/asha/.gitconfig   init.defaultbranch=main
file:C:/Users/asha/.gitconfig   core.editor=nano
file:C:/Users/asha/.gitconfig   core.autocrlf=true
```

- `git config --global name value` writes to `~/.gitconfig`. Quote values that contain spaces.
- Git lower-cases the *name* part of keys when it lists them (`init.defaultbranch`); key names are not case-sensitive, values are.
- Running the same command again replaces the value; it does not add a duplicate. That makes it safe to put these lines in a setup script.
- On ubu1 the paths read `file:/home/learner/.gitconfig` and you set `core.autocrlf input`.

**Common errors:** `error: key does not contain a section: defaultBranch` means a missing dot (`init.defaultBranch`, not `defaultBranch`). A value without quotes is worse, because it fails silently: `git config --global user.name Asha Rao` sets the name to just `Asha` with no warning (Git reads the third word as an optional pattern argument). Check with `git config --global --list` after setting.

### 7.3 Create a repository and see which level wins

Without `init.defaultBranch`, `git init` prints a long hint (this is Git 2.56 in a home folder with no global settings):

```text
hint: Using 'master' as the name for the initial branch. This default branch name
hint: will change to "main" in Git 3.0. To configure the initial branch name
hint: to use in all of your new repositories, which will suppress this warning,
hint: call:
hint:
hint: 	git config --global init.defaultBranch <name>
...
Initialized empty Git repository in C:/Users/asha/demo/.git/
```

With the baseline from 7.2 in place:

```bash
mkdir -p ~/c09-demo && cd ~/c09-demo
git init line-endings
cd line-endings
git branch --show-current
git config --show-origin init.defaultBranch
```

```text
Initialized empty Git repository in C:/Users/asha/c09-demo/line-endings/.git/
main
file:C:/Users/asha/.gitconfig   main
```

- `git init <folder>` creates the folder if needed and a hidden `.git` directory inside it: that directory **is** the repository (C09-L03 opens it up).
- `git branch --show-current` prints the branch you are on, even before the first commit.

Now override a setting for this repository only, and ask Git to show every level:

```bash
git config --local core.autocrlf input
git config --show-scope --show-origin --get-all core.autocrlf
git config --show-origin core.autocrlf
```

```text
system  file:C:/Program Files/Git/etc/gitconfig   true
global  file:C:/Users/asha/.gitconfig             true
local   file:.git/config                          input
file:.git/config        input
```

The first command lists the value at every level; the second shows the one in effect, the most specific. (Undo the experiment with `git config --local --unset core.autocrlf`.)

### 7.4 Line endings: the problem and the fix

Simulate a teammate whose machine does no conversion (`-c core.autocrlf=false` applies a setting to one command only), committing a script saved with CRLF:

```bash
printf '#!/usr/bin/env bash\r\necho "Brewbase health: ok"\r\n' > health.sh   # \r\n = CRLF
file health.sh
git -c core.autocrlf=false add health.sh
git ls-files --eol
git -c core.autocrlf=false commit -q -m "Add health check"
git show HEAD:health.sh | file -
```

```text
health.sh: Bourne-Again shell script, ASCII text executable, with CRLF line terminators
i/crlf  w/crlf  attr/                   health.sh
/dev/stdin: Bourne-Again shell script, ASCII text executable, with CRLF line terminators
```

- **`file`** inspects a file's content and reports `with CRLF line terminators` when it finds them.
- **`git ls-files --eol`** is the line-ending X-ray: `i/` is the line ending **in the index** (what will be committed), `w/` is the one in your **working** folder, and `attr/` the `.gitattributes` rules that apply.
- `git show HEAD:health.sh` prints the file as stored in the last commit, so piping it into `file -` shows what everyone who clones will get: **CRLF in the repository**. On ubu1, running this script directly fails at the first line, because the system looks for an interpreter literally called `bash\r`.

Now fix it the way a team should: commit a `.gitattributes` and re-normalise the files already tracked:

```bash
printf '* text=auto\n*.sh   text eol=lf\n*.ps1  text eol=crlf\n*.png  binary\n' > .gitattributes
git add .gitattributes
git add --renormalize .
git status --short
git ls-files --eol
git commit -q -m "Store scripts with LF line endings"
git show HEAD:health.sh | file -
```

```text
warning: in the working copy of '.gitattributes', LF will be replaced by CRLF the next time Git touches it
A  .gitattributes
M  health.sh
i/lf    w/lf    attr/text=auto          .gitattributes
i/lf    w/crlf  attr/text eol=lf        health.sh
/dev/stdin: Bourne-Again shell script, ASCII text executable
```

- The warning appears on Windows because `core.autocrlf=true` would give `.gitattributes` itself CRLF in the working folder. It is harmless.
- `git add --renormalize .` re-applies the rules to every tracked file. `health.sh` shows `M` (modified) although you did not edit it: its stored line endings changed.
- After the commit, `file` no longer mentions CRLF: the repository holds LF.

The working copy still has CRLF (`w/crlf`) because Git has not rewritten it yet. Let Git write it again:

```bash
rm health.sh
git restore health.sh          # write the committed version back into the folder (C09-L02)
file health.sh
git check-attr text eol -- health.sh
```

```text
health.sh: Bourne-Again shell script, ASCII text executable
health.sh: text: set
health.sh: eol: lf
```

`git check-attr` shows which attributes apply to a path, which is how you debug a `.gitattributes` rule that "does not work" (often a pattern that does not match, such as `scripts/*.sh` when the file is in `scripts/ops/`; use `scripts/**/*.sh`).

**Why Git Bash did not complain.** If you run the CRLF version with `bash health.sh` in Git Bash, it prints `Brewbase health: ok`: the Bash shipped with Git for Windows tolerates carriage returns. Bash on Linux does not. That is exactly why line-ending bugs are discovered on the server, not on the laptop.

### 7.5 Mark a script executable from any operating system

```bash
git ls-files -s health.sh
git update-index --chmod=+x health.sh
git status --short
git ls-files -s health.sh
git commit -q -m "Make health.sh executable"
git show --format=%s --summary HEAD
```

```text
100644 50921753ec0e8b9c1c76587016efccc46f3fb772 0       health.sh
M  health.sh
100755 50921753ec0e8b9c1c76587016efccc46f3fb772 0       health.sh
Make health.sh executable

 mode change 100644 => 100755 health.sh
```

- `git ls-files -s` shows the mode, the content ID (identical before and after: the content did not change, only the mode) and the file name.
- `git update-index --chmod=+x` sets the executable bit **in Git's record**, which works on Windows where `chmod` cannot. For a file that is not yet tracked, `git add --chmod=+x file` does the same in one step.
- On ubu1 you can simply `chmod +x health.sh` and `git add health.sh`, because `core.fileMode` is `true` there. Check it with `git config core.fileMode` (Windows prints `false`, Linux `true`).

Your content ID will be the same as the one above if your file has exactly the same bytes: Git identifies content by a hash of the content itself (C09-L03).

## 8. Hands-on lab

The full lab is in [`../labs/LAB01_Configure_Git_On_Host_And_VM/README.md`](../labs/LAB01_Configure_Git_On_Host_And_VM/README.md).

- **Objective:** install and configure Git on your host computer and on ubu1 with the same identity, the default branch `main`, a working editor and the right line-ending setting for each operating system; then prove, in a test repository, that a shell script saved with Windows line endings is stored with LF and marked executable.
- **Environment and cost:** your host (Windows, macOS or Linux) and ubu1; free; 30-45 minutes.
- **You will:** check the Git version on both machines; set the global baseline; read it back with `--show-origin`; run the lab's `setup.sh` to create a test folder containing a CRLF script; initialise a repository there with a `.gitattributes`; commit the script as executable; inspect it with `git ls-files --eol` and `file`.
- **Validation:** `bash check.sh` on each machine checks the global settings, the branch name, the committed script's line endings and mode, and prints your identity so you can confirm it is identical on both machines.

**Browser practice:** this lesson's page has a browser terminal where you can practise `git config` levels and `.gitattributes` rules without installing anything. It is a companion to the lab, not a replacement: the lab is where you configure your real machines.

## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| `Author identity unknown ... Please tell me who you are` when committing | `user.name` / `user.email` not set on this machine | Set both with `--global` (section 7.2) |
| Commits show different names on laptop and server | Identity typed differently on each machine | `git config --global --list` on both; make them identical |
| `git init` prints a long hint about `master` | `init.defaultBranch` not set | `git config --global init.defaultBranch main`; in an existing repository `git branch -m master main` |
| Git opens vi or vim and you cannot get out | No editor configured | Esc, then `:q!` Enter (aborts the commit); then set `core.editor` |
| `Aborting commit due to empty commit message` right after the editor opens | `core.editor` set to `code` without `--wait` | `git config --global core.editor "code --wait"` |
| A setting "does not work" | A more specific level overrides it | `git config --show-origin --show-scope --get-all <name>` |
| Script fails on Linux with `$'\r': command not found` or `bash\r` | CRLF stored in the repository | Add `*.sh text eol=lf` to `.gitattributes`, `git add --renormalize .`, commit |
| Every line of a file shows as changed in `git diff` | Line endings converted by an editor or a setting | `git ls-files --eol` to see `i/` and `w/`; fix with `.gitattributes`; never mix settings in a team |
| `Permission denied` running a script cloned on Linux | File committed as `100644` | `git update-index --chmod=+x file` (or `chmod +x` and `git add` on Linux), commit |
| `git status` shows `old mode 100644 new mode 100755` for many files | Repository on a filesystem without Unix permissions (shared folder, exFAT) | `git config --local core.fileMode false` in that repository |
| `.gitattributes` rule ignored | Pattern does not match the path | `git check-attr -a <path>`; use `**/` for nested folders |

**Debugging procedure for "Git behaves differently on my machine":** (1) `git --version` on both machines; (2) `git config --list --show-origin --show-scope` on both and compare; (3) for line endings, `git ls-files --eol` and `git check-attr -a <file>`; (4) fix the setting at the right level (repository rules in `.gitattributes`, personal choices globally), and never "fix" by editing the system file of a shared machine.

**Security mistakes.** Putting a password or token in a Git configuration value or a remote URL (`https://user:token@host/...`) stores it in plain text in `.git/config`, and it may later be copied into scripts or screenshots; use SSH keys or a credential helper instead (C09-L07, C09-L08). Using a work email in a public personal project exposes it permanently in history; choose the address deliberately before your first commit.

## 10. Best practices

- **Configure every machine before the first commit**: identity, `init.defaultBranch main`, an editor that exists on that machine, and `core.autocrlf` (`true` on Windows, `input` on Linux and macOS).
- **Keep identity identical everywhere** and use the email address your hosting account knows.
- **Put team-wide rules in the repository**, not in personal settings: every repository gets a `.gitattributes` in its first commit, with `* text=auto` and `eol=lf` for shell scripts.
- **Record executable bits deliberately** (`git add --chmod=+x`), and check modes with `git ls-files -s` before a release.
- **Use `--show-origin`** whenever a setting surprises you; it ends guesswork.
- **Script your baseline.** Keep the `git config --global` lines in a small setup script in your dotfiles or the team wiki, so a new laptop or VM is configured identically in seconds.
- **Keep Git reasonably current** on laptops (security fixes), and accept your distribution's version on servers.

## 11. Knowledge check

1. **(Multiple choice)** Which statement about a Git commit is correct?
   a) It stores only the lines that changed since the previous commit. b) It records a snapshot of every tracked file, with author, time, message and parent. c) It is created on the shared server. d) It records file owners and permissions.
2. **(Multiple choice)** A setting is defined as `true` in the system file, `true` in your global file and `input` in `.git/config`. Which value does Git use in that repository?
   a) `true` b) `input` c) whichever was set most recently d) Git reports a conflict
3. **(Conceptual)** Give one problem version control solves for an individual, one for a team and one for an operations team.
4. **(Conceptual)** A game studio uses Perforce for its art assets and Git for code. Explain two properties of centralised version control that make it a good fit for the art assets.
5. **(Scenario)** A colleague's Bash script works in Git Bash on his laptop but fails on ubu1 with `/usr/bin/env: 'bash\r': No such file or directory`. Explain the cause and give the permanent fix for the whole team.
6. **(Practical)** Write the commands that configure a new ubu1 VM with the identity `Ravi Kumar <ravi@example.com>`, the default branch `main`, nano as the editor and the right line-ending setting for Linux, and then show where each value is stored.
7. **(Output interpretation)** `git ls-files --eol` prints `i/crlf  w/crlf  attr/  deploy.sh`. What does each field tell you, and is anything wrong?
8. **(Scenario)** A script committed from Windows is cloned on ubu1, and `./deploy.sh` fails with `Permission denied`. Which Git command, run on Windows, prevents this, and why does `chmod +x` on Windows not help?
9. **(Conceptual)** Why does a committed `.gitattributes` protect a team better than asking everyone to set `core.autocrlf` correctly?

Answers with explanations: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 12. Practical assignment

**A Git baseline for the Brewbase operations team.** Brewbase's operations team is growing from two to five people, on Windows laptops, MacBooks and the Linux servers. Produce the team's Git baseline:

1. A Bash script `git-baseline.sh` that takes a name and an email as arguments (`bash git-baseline.sh "Name" "email"`), sets the global identity, `init.defaultBranch main`, an editor (`code --wait` if the `code` command exists, otherwise `nano`), and `core.autocrlf` (`true` when it runs in Git Bash on Windows, `input` everywhere else), and finally prints the resulting global settings with their origin.
2. A `.gitattributes` for the future `brewbase-ops` repository that keeps shell scripts, Python files and Makefiles with LF in every working folder, PowerShell scripts with CRLF, and treats PNG, JPEG and PDF files as binary.
3. A short `README-git-setup.md` (half a page) explaining to a new team member, in your own words, why both the script and the `.gitattributes` exist.

**Acceptance criteria:**
- Running `git-baseline.sh` twice in a row produces the same configuration (no duplicate keys in `git config --global --list`).
- The script refuses to run (non-zero exit, clear message) if it is not given exactly two arguments.
- After running it on ubu1, `git config --global core.autocrlf` prints `input`; in Git Bash on Windows it prints `true`.
- In a test repository with your `.gitattributes`, `git check-attr text eol -- x.sh x.ps1 x.png` shows `eol: lf`, `eol: crlf` and `text: unset` respectively.
- A CRLF test script added to that repository shows `i/lf` in `git ls-files --eol`.

Hints (open only after a real attempt): [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution (open last): [`../exercises/L01_solution.md`](../exercises/L01_solution.md)

## 13. Lesson summary

- Version control records **what changed, who, when and why**, lets people work in parallel and combine their work, and makes every earlier state restorable; in operations it gives an audit trail and exact rollback for scripts, configuration, infrastructure code and pipelines.
- A Git **commit is a snapshot** of the whole project, not a list of diffs; unchanged files are shared between snapshots, and diffs are computed when you ask.
- **Centralised** systems (Subversion, Perforce) keep history on one server; **distributed** systems (Git, Mercurial) give every clone the full history, so most work is local and sharing is push and fetch. Centralised tools survive where huge binary files and locking matter.
- Git settings live at **system, global and local** levels; the most specific wins; `git config --list --show-origin --show-scope` shows where each value comes from.
- Configure every machine with the **same identity**, `init.defaultBranch main` (Git 3.0's planned default), an **editor** that exists there, and `core.autocrlf` (`true` on Windows, `input` elsewhere).
- Store **LF in the repository**. A committed **`.gitattributes`** (`* text=auto`, `*.sh text eol=lf`) overrides personal settings; `git add --renormalize .` fixes files already committed.
- Git tracks only the **executable bit** (`100755` versus `100644`); on Windows set it with `git add --chmod=+x` or `git update-index --chmod=+x`.

## 14. Further learning

Optional. This lesson is complete without these.

- [Pro Git (book)](https://git-scm.com/book/en/v2) (Scott Chacon and Ben Straub, git-scm.com): chapter 1 covers the history of version control and first-time setup; chapter 8 covers configuration and attributes in depth.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the version control lecture explains Git's snapshot model from first principles, a good second view before C09-L03.
- [Atlassian Git Tutorials](https://www.atlassian.com/git/tutorials) (Atlassian): the "setting up a repository" and `.gitattributes` pages give another explanation of configuration and line endings.
