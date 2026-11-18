# C09-LAB01 Configure Git on host and VM

> Lesson: [C09-L01 Why version control, and setting Git up properly](../../lessons/L01_Why_Version_Control_And_Setting_Git_Up_Properly.md) · Tier: `local-vm` · Cost: free · 30-45 minutes · Status: draft

## Objective

Configure Git on **your host computer and on ubu1** to one baseline: the same identity, the default branch `main`, an editor that exists on each machine, and the right line-ending setting for each operating system. Then prove, in a test repository, that a shell script saved with Windows (CRLF) line endings is stored in the repository with LF and as an executable file.

**Success:** `git config --global --list --show-origin` matches the specification below on both machines, and `bash check.sh` passes on both, including `file` reporting the committed script without CRLF.

## Environment and cost

- Your host: Windows 11 (use **Git Bash**), macOS (Terminal) or Linux.
- ubu1 (Ubuntu Server 24.04, C02-L02).
- Free. Nothing leaves your machines; no accounts are needed.

## Prerequisites

- C09-L01 read, especially sections 4.6 to 4.9 and the demonstration in section 7.
- The course's lab files on each machine. On ubu1, copy this course's `labs` folder as you did in C02-LAB02 (for example `scp -r .../02_Courses/09_Git/labs learner@192.168.56.11:c09-labs`), or clone your copy of the course repository once Git is installed. The steps below assume `~/c09-labs` on ubu1 and the course folder on your host.

## Tools and versions

| Tool | Written against | Used for |
|---|---|---|
| Git | 2.56.0 (Git for Windows), 2.43.0 (Ubuntu 24.04) | Everything; any 2.40 or later works |
| `file` | 5.45 (Ubuntu 24.04), included in Git Bash | Showing line endings of the committed script |
| Editor | nano (ubu1), VS Code or nano (host) | Commit messages |

## What you will build (sketch)

```text
Host (Windows / macOS / Linux)                 ubu1 (Ubuntu 24.04)
~/.gitconfig                                   /home/learner/.gitconfig
  user.name  = <same on both>                    user.name  = <same on both>
  user.email = <same on both>                    user.email = <same on both>
  init.defaultBranch = main                      init.defaultBranch = main
  core.editor = "code --wait" or nano            core.editor = nano
  core.autocrlf = true (Windows) / input         core.autocrlf = input

~/c09-work/lab01/line-endings-test/            (the same on each machine)
  .git/            ← the repository, branch main
  .gitattributes   ← * text=auto, *.sh text eol=lf
  deploy-menu.sh   ← committed with LF, mode 100755
  NOTES.txt
```

## Steps

Do steps 1 to 4 on **your host first**, then repeat them on **ubu1**.

### Step 1: check Git

```bash
git --version
```

```text
git version 2.43.0
```

(Git for Windows shows something like `git version 2.56.0.windows.4`.) If the command is missing: `sudo apt install -y git` on ubu1, Git for Windows on Windows, `xcode-select --install` or `brew install git` on macOS (lesson section 4.5). Anything 2.40 or later is fine.

### Step 2: set the global baseline

Use **your own** name and email, and type them identically on both machines.

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main
git config --global core.editor nano            # on a host with VS Code you may use "code --wait"
git config --global core.autocrlf input         # ubu1, Linux and macOS
# git config --global core.autocrlf true        # Windows (Git Bash) instead
git config --global --list --show-origin
```

```text
file:/home/learner/.gitconfig   user.name=Your Name
file:/home/learner/.gitconfig   user.email=you@example.com
file:/home/learner/.gitconfig   init.defaultbranch=main
file:/home/learner/.gitconfig   core.editor=nano
file:/home/learner/.gitconfig   core.autocrlf=input
```

**Why:** every value is at the **global** level (your home directory), so it applies to every repository you create on this machine. Then look at all levels at once:

```bash
git config --list --show-origin --show-scope
```

On ubu1 you should see only `global` lines; on Windows you will also see `system` lines from the installer (one of them may still say `init.defaultbranch=master`: your global value overrides it).

### Step 3: create the test folder and make it a repository

```bash
# host: cd into this lab folder of the course; ubu1: cd ~/c09-labs/LAB01_Configure_Git_On_Host_And_VM
bash setup.sh
cd ~/c09-work/lab01/line-endings-test
file deploy-menu.sh
```

```text
deploy-menu.sh: Bourne-Again shell script, ASCII text executable, with CRLF line terminators
```

The script was saved by a Windows editor. Your job is to commit it so that **everyone who clones gets LF and an executable file**, whatever their personal settings.

1. Initialise the repository and confirm the branch name: `git init`, then `git branch --show-current` (expect `main`).
2. Create `.gitattributes` with at least these two rules (use nano):

   ```text
   * text=auto
   *.sh text eol=lf
   ```

3. Stage the files, marking the script executable in Git's record (this works on Windows too):

   ```bash
   git add .gitattributes NOTES.txt
   git add --chmod=+x deploy-menu.sh
   git ls-files --eol
   git ls-files -s deploy-menu.sh
   ```

   ```text
   i/lf    w/lf    attr/text=auto          .gitattributes
   i/lf    w/lf    attr/text=auto          NOTES.txt
   i/lf    w/crlf  attr/text eol=lf        deploy-menu.sh
   100755 502ddf24c2ca988c6af36cffdb688fa1fa0b9066 0       deploy-menu.sh
   ```

   `i/lf` means the version that will be committed has LF, although the file in your folder (`w/crlf`) still has CRLF. Mode `100755` means executable. The content ID `502ddf24...` is the same on every machine because it is computed from the content (C09-L03).

4. Commit: `git commit -m "chore: add deploy-menu script with LF line endings"`.

### Step 4: prove it

```bash
git show HEAD:deploy-menu.sh | file -
rm deploy-menu.sh && git restore deploy-menu.sh
file deploy-menu.sh
git status --short
```

```text
/dev/stdin: Bourne-Again shell script, ASCII text executable
deploy-menu.sh: Bourne-Again shell script, ASCII text executable
```

No `CRLF` in either line: the repository and, after Git rewrote it, your working copy both hold LF. `git status --short` prints nothing: everything is committed.

### Step 5: repeat on ubu1 and compare

Repeat steps 1 to 4 on ubu1. Then compare the `INFO identity` line that `check.sh` prints on each machine: it must be identical.

## Validation

Run on each machine, from the lab folder:

```bash
bash check.sh
```

```text
PASS git 2.43 (2.40 or later)
PASS global user.name is 'Your Name'
PASS global user.email is 'you@example.com'
PASS global init.defaultBranch is main
PASS global core.editor is 'nano' and 'nano' exists on this machine
PASS global core.autocrlf is input (right for unix)
PASS test repository is on branch main
PASS last commit's author email matches your global identity
PASS .gitattributes is committed
PASS .gitattributes gives deploy-menu.sh eol=lf
PASS the committed deploy-menu.sh has LF line endings only
PASS file reports: Bourne-Again shell script, ASCII text executable
PASS deploy-menu.sh is committed as executable (100755)
PASS NOTES.txt is committed
PASS working tree is clean
INFO identity on this machine: Your Name <you@example.com> (it must be identical on the host and on ubu1)
RESULT: all checks passed
```

The checker reads only the **global** level for the settings (that is where the baseline belongs), and inspects the committed blob and its mode in the test repository.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL global core.autocrlf is 'true', expected input on unix` | Windows value set on Linux | `git config --global core.autocrlf input` |
| `FAIL ... core.editor is 'code --wait' but 'code' is not installed here` | VS Code setting copied to ubu1 | `git config --global core.editor nano` on ubu1 |
| `FAIL the committed deploy-menu.sh still contains CRLF` | Script committed before `.gitattributes` existed, or the rule does not match | Fix `.gitattributes`, then `git add --renormalize .` and commit again |
| `FAIL ... mode '100644', expected 100755` | Script added without the executable bit | `git update-index --chmod=+x deploy-menu.sh`, commit |
| `FAIL last commit was made as 'x', not your global 'y'` | Identity changed after committing, or a local identity in `.git/config` | `git config --list --show-origin \| grep user.`; remove the local value; `git commit --amend --reset-author --no-edit` |
| `FAIL test repository is on branch 'master'` | `git init` ran before `init.defaultBranch` was set | `git branch -m master main` |
| `hint: Using 'master' as the name for the initial branch` | Same as above | Set the global default, then rename the branch |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

This removes `~/c09-work/lab01`. Your **global settings stay**: they are the lasting result of this lab and every later lab relies on them.

## Stretch goals

- Add `*.ps1 text eol=crlf` and `*.png binary` to `.gitattributes`, create a small `hello.ps1` with LF endings, commit it, delete it and restore it with `git restore`. Check with `file` that the working copy now has CRLF while `git ls-files --eol` shows `i/lf`.
- On ubu1, put a repository in a folder on a filesystem without Unix permissions (for example a USB stick formatted as exFAT) and observe the `old mode/new mode` noise; fix it with a **local** `core.fileMode false`.
- Write your baseline as a script (that is the lesson's practical assignment).
