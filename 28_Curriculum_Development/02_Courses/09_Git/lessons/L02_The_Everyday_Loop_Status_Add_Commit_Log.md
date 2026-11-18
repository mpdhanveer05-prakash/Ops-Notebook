---
id: C09-L02
course: C09
module: C09-M1
title: The everyday loop - status, add, commit, log
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C09-L01]
environment: local-vm
cost: "Free"
tools: ["Git 2.4x (2.43 on ubu1, Ubuntu Server 24.04 LTS)", "nano or another editor for commit messages", "Bash (ubu1 or Git Bash)"]
diagrams: [C09-D02]
labs: [C09-LAB02]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# The everyday loop - status, add, commit, log

## 1. Lesson introduction

You configured Git in C09-L01. Now Brewbase's operations scripts go under version control for real. The first attempt by most people looks like this: `git add .`, `git commit -m "stuff"`, and a week later `git commit -am "more fixes"`. Three months on, the history is a list of forty commits called "update", each mixing a bug fix, a new option, a log file and, once, the database password from `.env`. When the order checker misbehaves after a change, nobody can tell which commit caused it, and reverting one commit would also undo two unrelated changes.

History is only useful if each commit is **one logical change with a clear message**, and if things that should never be versioned (logs, local settings, secrets) never get in. Git gives you precise tools for both: a **staging area** where you assemble exactly what the next commit will contain, down to individual lines; `diff` commands that show what you are about to record; an **ignore** mechanism; and `log` options that answer questions such as "when did this line appear, and why?"

This lesson teaches that everyday loop: **look** (`status`, `diff`), **choose** (`add`, `add -p`, `restore`), **record** (`commit` with a good message) and **explore** (`log`, `show`). It is the loop you will run dozens of times a day for the rest of your career.

**The problem this lesson solves:** without a disciplined loop, history becomes a pile of mixed changes that cannot be reviewed, searched or safely undone, and secrets end up in places they can never be fully removed from.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Configure Git's identity, default branch, editor and line endings | [C09-L01](L01_Why_Version_Control_And_Setting_Git_Up_Properly.md) |
| Edit files with nano or vim; use pipes and redirection | [C02-L05](../../02_Linux_Administration/lessons/L05_Working_With_Files_Text_And_Archives.md) |
| Navigate the filesystem with relative paths | [C02-L04](../../02_Linux_Administration/lessons/L04_The_Filesystem_Hierarchy_And_Navigation.md) |

**Self-check:**
1. Which command shows the value of `user.email` and the file it comes from?
2. What does a `.gitattributes` line `*.sh text eol=lf` do?
3. In a terminal, what does `>>` do that `>` does not?

Answers: (1) `git config --show-origin user.email`. (2) Stores shell scripts with LF in the repository and writes them with LF into every working folder. (3) It appends to a file instead of replacing its contents.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** the working tree, the staging area (index) and the repository, and **move** changes between them with `add`, `commit` and `restore`.
2. **Stage** whole files and individual hunks (`git add -p`), and **inspect** changes with `git diff`, `git diff --staged` and `git show`.
3. **Write** commit messages that follow a stated convention: a summary line within the 50/72 guideline, an explanatory body, and Conventional Commits types.
4. **Explore** history with `git log` options (graph, patch, stat, content search, author and path filters).
5. **Ignore** files that must not be versioned, **diagnose** ignore rules with `git check-ignore -v`, and **remove** a tracked file from version control without deleting it.

## 4. Conceptual explanation

### 4.1 A repository, tracked and untracked files

`git init` turns the current folder into a repository by creating a hidden `.git` directory. The folder itself, with all your files, is the **working tree** (also called the working directory). Creating the repository does not record anything yet: every file starts **untracked**, meaning Git sees it but has never been told to record it.

A file becomes **tracked** when you add it and commit it. From then on Git compares it with the last commit and tells you whether it is **unmodified** or **modified**. A file can also be **ignored**: you have told Git, through a `.gitignore` rule, to pretend it does not exist.

```text
 untracked ──git add──► staged ──git commit──► unmodified (tracked)
                          ▲                        │
                          └──────git add───── modified ◄── you edit the file
 ignored: matched by .gitignore, never offered to git add .
```

### 4.2 The three areas: working tree, index, repository

Git keeps your work in three places (Figure C09-D02 in section 5):

1. **The working tree**: ordinary files in your folder. You edit them with any editor. Git never changes them unless you ask (`restore`, `switch`, `merge` and similar commands).
2. **The index**, also called the **staging area**: a file inside `.git` (`.git/index`) that holds **the exact content of the next commit**. Right after a commit, the index is identical to that commit. `git add` copies the current content of a file from the working tree into the index.
3. **The repository**: the committed snapshots stored in `.git`, and the **refs** that name them. **HEAD** means "the commit you are currently on" (normally the latest commit of the current branch). `git commit` takes the index exactly as it is and records it as a new snapshot whose parent is HEAD.

Why have a middle step at all? Because what is in your folder is rarely exactly what should be in one commit. You fixed a bug, improved a comment and started a new option in the same hour. The index lets you **compose** the commit: add the bug fix (even just some lines of a file), commit it with its own message, then add the rest. Other version control systems commit "everything that changed"; Git commits "what you staged".

**One consequence that surprises beginners:** `git add` stages the file **as it is at that moment**. If you edit the file again after adding it, the new edit is *not* staged; the file is now both staged and modified (`MM` in the short status). Commit then records the staged version, not the version in your editor.

### 4.3 `git status`: where everything is

`git status` is the command to run before and after everything else. It reports the branch, then lists files in three groups: **changes to be committed** (staged), **changes not staged for commit** (modified in the working tree) and **untracked files**. It also prints hints with the commands that would move each file.

The short form, `git status -s`, prints two columns before each path: the left column is the **index** compared with HEAD, the right column the **working tree** compared with the index.

| Code | Meaning |
|---|---|
| `??` | Untracked |
| `!!` | Ignored (shown only with `--ignored`) |
| `A ` | New file, staged |
| ` M` | Modified, not staged |
| `M ` | Modified and staged |
| `MM` | Staged, then modified again (two different versions: one staged, one in the folder) |
| `D ` / ` D` | Deleted and staged / deleted in the folder only |
| `R ` | Renamed (staged) |
| `UU` | Unmerged: a conflict (C09-L05) |

### 4.4 Staging: `git add`, `git add -p` and `git commit`

- **`git add <path>`** stages a file, or everything below a folder (`git add bin/`). `git add .` stages every change below the current folder, including new files, except ignored ones. It is convenient and dangerous: always run `git status` first so you know what "everything" is.
- **`git add -p <path>`** (patch mode) shows each **hunk** (a block of changed lines with a few unchanged lines around it for context) and asks what to do with it. The most useful answers:

| Key | Action |
|---|---|
| `y` / `n` | Stage this hunk / leave it unstaged |
| `s` | Split the hunk into smaller hunks (when the changes are separated by unchanged lines) |
| `e` | Edit the hunk by hand (for changes on adjacent lines that `s` cannot separate) |
| `q` | Quit; hunks already answered `y` stay staged |
| `?` | Help for every key |

Patch mode is how you turn one messy afternoon into several clean commits. It also forces you to **read every change before it is committed**, which catches debugging lines and accidental edits.

- **`git commit -m "summary"`** records the index. Without `-m`, Git opens your editor (C09-L01) with a template; lines starting with `#` are ignored, and saving an empty message aborts the commit. Use the editor whenever the message needs a body.
- **`git commit -a`** stages every *modified tracked* file and commits in one step. It skips untracked files, and it skips your chance to review. Use it only when `git status` shows exactly what you intend.

### 4.5 Seeing changes: `git diff`, `git diff --staged`, `git show`

| Command | Compares | Answers |
|---|---|---|
| `git diff` | Working tree with the index | What have I changed but **not yet staged**? |
| `git diff --staged` (same as `--cached`) | Index with HEAD | What **will the next commit** contain? |
| `git diff HEAD` | Working tree with HEAD | Everything changed since the last commit, staged or not |
| `git show <commit>` | A commit with its parent | What did **that commit** change, and its message |
| `git show <commit>:<path>` | (no comparison) | The content of a file as it was in that commit |

Reading a diff: lines starting with `-` were removed, `+` added, and a space are unchanged context. The `@@ -4,7 +4,7 @@` header means "in the old file, starting at line 4, 7 lines; in the new file, starting at line 4, 7 lines". `--stat` prints a summary per file instead of the lines; `--word-diff` highlights changed words inside a line (useful for prose and configuration).

**Rule of thumb:** run `git diff --staged` immediately before every commit. It is the last chance to see exactly what you are about to record.

### 4.6 Exploring history with `git log`

`git log` lists commits from the current one backwards, newest first, each with its full ID, author, date and message. Its options turn it into a search tool:

| Option | Shows | Typical question |
|---|---|---|
| `--oneline` | One line per commit: short ID and summary | "What happened recently?" |
| `--graph --decorate --all` | An ASCII drawing of the commit graph, with branch and tag names, for all branches | "How do the branches relate?" (essential from C09-L04) |
| `-p` (patch) | The diff of each commit | "What exactly changed?" |
| `--stat` | Files changed per commit, with counts | "Which files did each commit touch?" |
| `-n 3` or `-3` | Only the latest 3 commits | |
| `-S 'text'` | Commits that added or removed the text (the "pickaxe") | "When did `BB_TIMEOUT` appear?" |
| `-G 'regex'` | Commits whose diff has a line matching the regular expression | "When did anyone touch a `listen_port` line?" |
| `--author=Asha` | Commits whose author matches | "What did Asha change?" |
| `--since=2.weeks` / `--until=2026-11-01` | Commits in a date range | "What changed before the outage?" |
| `-- <path>` | Only commits that changed that path | "History of `config/app.conf`" |
| `--follow -- <file>` | A single file's history across renames | "History of a script that was renamed" |

Options combine: `git log --oneline --since=yesterday -- config/` lists yesterday's configuration changes. Put `--` before paths, so Git never confuses a path with a branch name.

### 4.7 `git restore` and `git switch`: the modern replacements for `checkout`

For most of Git's history one command, `git checkout`, did several unrelated jobs: switching branches, creating branches, and overwriting files with an older version (losing uncommitted edits without warning). Git 2.23 (2019) split those jobs into two clearer commands, and this course uses them:

| Job | Modern command | Older equivalent you will see in guides |
|---|---|---|
| Throw away unstaged edits to a file | `git restore file` | `git checkout -- file` |
| Unstage a file (keep the edits) | `git restore --staged file` | `git reset HEAD file` |
| Get a file as it was in an older commit | `git restore --source=<commit> file` | `git checkout <commit> -- file` |
| Switch to another branch | `git switch name` | `git checkout name` |
| Create a branch and switch to it | `git switch -c name` | `git checkout -b name` |
| Look at an old commit (detached HEAD, C09-L03) | `git switch --detach <commit>` | `git checkout <commit>` |

`git checkout` still works and is not being removed (Git's own plans for 3.0 keep all three commands), so you must be able to read it. But `restore` and `switch` say what they do, and `switch` refuses to touch files, which removes a classic way of losing work.

**Warning:** `git restore file` overwrites your working copy with the staged version. Uncommitted edits it discards were never recorded anywhere and **cannot be recovered by Git**. Look at `git diff file` first.

### 4.8 Removing and renaming: `git rm` and `git mv`

- **`git rm file`** deletes the file from the working tree **and** stages the deletion. If you delete a file with plain `rm`, Git sees ` D` (deleted, unstaged) and you still have to `git add` (or `git rm`) it.
- **`git rm --cached file`** removes the file from the index only: the next commit stops tracking it, but **the file stays on your disk**. This is how you stop tracking something that should have been ignored. Add an ignore rule at the same time, or the next `git add .` brings it back.
- **`git mv old new`** renames the file and stages the change. Git does not store renames explicitly; it **detects** them by comparing content (a deleted file and a new file with very similar content count as a rename). `git mv` is simply `mv` plus `git add` of both paths. Use `git log --follow -- new` to follow a file's history back through the rename.

### 4.9 Ignoring files: `.gitignore`, global ignores and `check-ignore`

Some files must stay out of version control:

- **Generated or runtime files:** logs, caches, build output, `*.pyc`, temporary files.
- **Personal files:** editor swap files (`*.swp`), IDE folders (`.vscode/`), macOS `.DS_Store`.
- **Secrets and local settings:** `.env` files, private keys, files with passwords or tokens.

A **`.gitignore`** file lists patterns, one per line, and is committed so every clone shares the rules. The pattern rules:

| Pattern | Matches |
|---|---|
| `*.log` | Any file ending in `.log`, in any folder |
| `logs/` | A folder called `logs` anywhere (trailing `/` = directories only) |
| `/tmp` | `tmp` only at the top of the repository (leading `/` anchors to the `.gitignore`'s folder) |
| `config/*.local` | `.local` files directly in `config/` |
| `**/cache/` | A `cache` folder at any depth |
| `!keep.log` | Exception: do **not** ignore `keep.log` (negation; it cannot re-include a file inside an ignored folder) |
| `# comment` | A comment; blank lines are ignored |

Git reads ignore rules from three places, most specific first: `.gitignore` files in the repository (one per folder if you like; committed, shared); `.git/info/exclude` (this clone only, not shared); and your **global** ignore file, `~/.config/git/ignore` by default (or the file named in `core.excludesFile`). Put *project* rules (logs, `.env`) in `.gitignore`, and *personal* rules (your editor's files) in the global file, so the project does not collect every team member's editor junk.

**Ignoring does not apply to tracked files.** A rule only stops *untracked* files from being added. If `config/secrets.conf` is already tracked, adding it to `.gitignore` changes nothing until you `git rm --cached` it.

**Debugging:** `git check-ignore -v <path>` prints the file, line number and pattern that ignores a path, or nothing (exit status 1) if no rule matches. `git status --ignored` lists ignored files with `!!`.

**Never commit secrets.** A commit is permanent in a way a file is not: deleting a secret in a later commit leaves it in every earlier snapshot and in every clone, as section 7.6 demonstrates. If a secret reaches a commit that has been pushed, treat it as leaked: **rotate it** (change the password or revoke the token) first, then clean up (C09-L11 covers history repair; C21 covers secret scanning). Prevention is cheap: ignore `.env` and similar files from the first commit, and keep a committed `.env.example` with placeholder values so others know which variables are needed.

### 4.10 Commit messages: the 50/72 guideline and Conventional Commits

A commit message is written for a future reader, often you during an incident, who sees only `git log --oneline` and must decide which commit matters. A widely used structure:

```text
fix(check-orders): treat HTTP 5xx answers as failures        ← summary: aim for 50 characters, hard limit 72

curl -f already failed on 4xx and 5xx, but the script ignored    ← blank line, then a body wrapped at 72
the exit status when --quiet was given, so a broken API looked      characters: what and WHY, not how
healthy. Check the status in both modes.

Refs: BB-2231                                                    ← optional footers (tickets, BREAKING CHANGE)
```

- **Summary line:** about 50 characters, never more than 72, because many tools (`--oneline`, platform web pages, email patches) cut or wrap longer lines. Write it in the **imperative mood**, as a command: "add", "fix", "remove", not "added" or "fixes". A good test: "If applied, this commit will *&lt;summary&gt;*".
- **Blank line**, then a **body** wrapped at 72 characters that explains *why* the change was needed and anything surprising. The diff already shows *how*.
- **Footers** for references and special notes.

**Conventional Commits** is a published specification that adds a machine-readable prefix to the summary: `type(optional scope): description`. The types you will use most:

| Type | Use for | Effect on the next version (C09-L10) |
|---|---|---|
| `feat` | A new capability for users of the code | Minor version |
| `fix` | A bug fix | Patch version |
| `docs` | Documentation only | None |
| `chore` | Maintenance that changes no behaviour (imports, housekeeping) | None |
| `refactor`, `test`, `ci`, `build`, `perf`, `style` | Restructuring, tests, pipeline files, build files, performance, formatting | None (by default) |

A `!` after the type (`feat!:`) or a footer starting `BREAKING CHANGE:` marks an incompatible change, which means a new major version. Because the format is predictable, tools can generate changelogs and choose version numbers from history automatically (C09-L10). In this course, every commit follows Conventional Commits, and lab checkers verify it.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Working tree | The files in your project folder that you edit | The repository (`.git`) |
| Index (staging area) | `.git/index`: the exact content of the next commit | A list of changed files; it holds full content |
| HEAD | The commit you are currently on (via the current branch) | The newest commit on the server |
| Tracked / untracked | Known to Git from a previous commit or staging / never added | Ignored (untracked *and* matched by an ignore rule) |
| Hunk | A block of changed lines plus context in a diff | A whole file |
| Staging | Copying a change into the index with `git add` | Committing |
| Commit message summary | The first line; ~50 characters, imperative mood | The body, which explains why |
| Conventional Commits | A specification for `type(scope): description` messages | Semantic Versioning, which it feeds |
| `.gitignore` | Committed patterns of files Git should not offer to track | `.gitattributes` (per-path behaviour) |
| `git rm --cached` | Stop tracking a file but keep it on disk | `git rm`, which also deletes the file |
| `git restore` / `git switch` | Restore files / change branches (since Git 2.23) | `git checkout`, which does both |
| Pickaxe (`log -S`) | Find commits that added or removed a string | `git grep`, which searches the current files |

## 5. Architecture and working principles

```mermaid
%% C09-D02 Working tree, index and repository
flowchart LR
    WT["Working tree<br/>the files you edit<br/>(bin/, config/, README.md)"]
    IX["Index (staging area)<br/>.git/index<br/>the next commit, being prepared"]
    RP[("Repository<br/>.git/objects + refs<br/>committed snapshots: HEAD, history")]
    IGN["Ignored files<br/>(.gitignore: logs/, .env)<br/>never enter the index"]

    WT -->|"1. git add file / git add -p"| IX
    IX -->|"2. git commit"| RP
    RP -->|"3. git restore --staged file<br/>(unstage: copy HEAD's version into the index)"| IX
    IX -->|"4. git restore file<br/>(discard an edit: copy the index version over the file)"| WT
    RP -->|"5. git switch / git restore --source<br/>(write a snapshot into the folder)"| WT
    IGN -.->|"live in the folder but git add . skips them"| WT

    WT -. "git diff<br/>(working vs index)" .- IX
    IX -. "git diff --staged<br/>(index vs HEAD)" .- RP
```

*Figure C09-D02: the working tree, the index and the repository, and the commands that move content between them. Every everyday command is an arrow in this picture.*

1. **`git add`** copies the current content of a file (or of selected hunks, with `-p`) from the working tree into the index. Nothing is recorded in history yet.
2. **`git commit`** turns the whole index into a new snapshot in the repository, with your message, and moves the current branch (and so HEAD) to it. Files you did not stage are not included, even if they are modified.
3. **`git restore --staged file`** copies HEAD's version of the file back into the index: the change is unstaged, but your working file keeps the edit.
4. **`git restore file`** copies the index version over the working file: unstaged edits are discarded permanently.
5. **`git switch`** (and `git restore --source=<commit>`) write content from a committed snapshot into the working tree and index.
6. Ignored files live in the working tree, but `git add .` and `git status` skip them.
7. The two dotted links are the two diff commands: `git diff` compares working tree and index; `git diff --staged` compares index and HEAD.

*Alt text: Three areas side by side - the working tree (files you edit), the index or staging area (the next commit being prepared) and the repository (committed snapshots in .git). Arrows show git add moving changes from the working tree to the index, git commit recording the index as a snapshot, git restore --staged copying the committed version back into the index, git restore copying the index version back over a working file, and the two diff commands comparing neighbouring areas.*

**What a commit really does, step by step.** When you run `git commit`, Git (1) checks that the index differs from HEAD (otherwise "nothing to commit"); (2) stores the index's content as a snapshot; (3) creates a commit record with the snapshot, the parent (the current HEAD), author, committer, dates and your message; (4) moves the current branch to the new commit. C09-L03 shows each of these steps as separate low-level commands. The important point now: **a commit is built from the index, not from your folder**.

**Why `git status` is cheap.** The index also caches each tracked file's size and modification time. `git status` compares those with the files on disk and reads the content only of files that look changed, which is why it is instant even in large projects.

## 6. Real-world engineering examples

**The 3 a.m. pickaxe.** At 03:10 the order checker starts paging: "orders-api DOWN" every five minutes, but the API is fine. The on-call engineer runs `git log --oneline --since=3.days -- bin/` and sees a commit from the previous evening, `fix(check-orders): treat HTTP 5xx answers as failures`. `git show` on that commit shows one changed line: a missing quote around the URL variable. Because the commit contained only that change, reverting it (C09-L11) is safe, and the alerts stop within minutes. Had the change been mixed into a commit called "updates" with five other edits, the engineer would have had to choose between living with false alerts and undoing unrelated work.

**The `.env` that went public.** A developer at a small agency runs `git add .` in a new project, commits and pushes to a public repository. The `.env` file with the payment provider's API key goes with it. Automated scanners that watch public repositories find such keys within minutes; the key is used before anyone notices. Deleting the file in a new commit does not help, because the key remains in history. The agency rotates the key, adds `.env` to every project's `.gitignore` template, provides a `.env.example` with placeholders, and enables secret scanning on its repositories (C21).

**Commit messages as release notes.** A platform team adopts Conventional Commits for its Terraform modules. Each merged change starts with `feat`, `fix` or `docs`. At release time a tool reads the history since the last tag, groups the commits by type into a changelog, and chooses the next version number: any `feat` means a minor release, only `fix` means a patch. The team no longer writes release notes by hand, and consumers of the modules can see at a glance whether an upgrade is safe (C09-L10).

## 7. Technical demonstration

Run these on **ubu1** (or in Git Bash) in your home folder. The outputs come from Git 2.56 in Git Bash with the C09-L01 baseline, with paths shown as they appear on ubu1; commit IDs depend on your name and the time, so **your IDs will differ** from the ones shown. Everything else, including the content IDs of files, should match.

### 7.1 Start the repository and keep logs and secrets out

Create a small toolkit folder with a script, a configuration file, a log and a secrets file:

```bash
mkdir -p ~/brewbase-ops/bin ~/brewbase-ops/config ~/brewbase-ops/logs && cd ~/brewbase-ops
nano bin/check-orders        # type the 18-line script shown below
printf 'listen_port=8080\ncurrency=INR\n' > config/app.conf
printf '2026-11-12T08:59:58Z order 1041 accepted\n' > logs/orders.log
printf 'DB_PASSWORD=not-a-real-password\n' > .env
echo "# brewbase-ops" > README.md
git init
git status
```

The script (`bin/check-orders`):

```bash
#!/usr/bin/env bash
# check-orders: report whether the Brewbase orders API is healthy.
#
# Usage: check-orders [URL]
#   URL  health endpoint to check (default: http://localhost:8080/health)
#
# Exit status: 0 when the API answers, 1 when it does not.
set -euo pipefail

url="${1:-http://localhost:8080/health}"
timeout=5

if curl -fsS --max-time "$timeout" "$url" >/dev/null; then
  echo "orders-api OK"
else
  echo "orders-api DOWN ($url)"
  exit 1
fi
```

```text
Initialized empty Git repository in /home/learner/brewbase-ops/.git/
On branch main

No commits yet

Untracked files:
  (use "git add <file>..." to include in what will be committed)
	.env
	README.md
	bin/
	config/
	logs/

nothing added to commit but untracked files present (use "git add" to track)
```

Everything is untracked, including the secrets file and the log. Write the ignore rules **before** the first `git add`:

```bash
printf '# Logs and local secrets never go into Git\nlogs/\n*.log\n.env\n*.swp\n' > .gitignore
git status --short --ignored
git check-ignore -v logs/orders.log .env
```

```text
?? .gitignore
?? README.md
?? bin/
?? config/
!! .env
!! logs/
.gitignore:2:logs/	logs/orders.log
.gitignore:4:.env	.env
```

`!!` marks ignored paths. `check-ignore -v` names the file, the line and the pattern responsible: `logs/orders.log` is ignored by line 2 (`logs/`) before `*.log` on line 3 is even considered.

### 7.2 The first commit

```bash
chmod +x bin/check-orders               # on ubu1; in Git Bash use: git add --chmod=+x bin/check-orders
git add .
git status
git commit -m "chore: import brewbase-ops scripts and config"
```

```text
On branch main

No commits yet

Changes to be committed:
  (use "git rm --cached <file>..." to unstage)
	new file:   .gitignore
	new file:   README.md
	new file:   bin/check-orders
	new file:   config/app.conf

[main (root-commit) 7229d7f] chore: import brewbase-ops scripts and config
 4 files changed, 26 insertions(+)
 create mode 100644 .gitignore
 create mode 100644 README.md
 create mode 100755 bin/check-orders
 create mode 100644 config/app.conf
```

- `git add .` staged four files and skipped `.env` and `logs/`, as the rules said. Always read this list before committing.
- `(root-commit)` marks the first commit, the only one without a parent. `7229d7f` is the start of its ID.
- `create mode 100755` confirms that the script is recorded as executable (C09-L01 section 4.9).

### 7.3 Two unrelated changes in one file: split them with `add -p`

Make two edits to the script, far apart, plus one to the README: a documentation improvement (line 7), a new behaviour (line 16) and a README line.

```bash
sed -i 's/1 when it does not\./1 when it is down or too slow./' bin/check-orders
sed -i 's/echo "orders-api DOWN (\$url)"/echo "orders-api DOWN ($url) at $(date -u +%FT%TZ)"/' bin/check-orders
echo "Operations scripts for Brewbase." >> README.md
git status -s
git diff
```

```text
 M README.md
 M bin/check-orders
diff --git a/README.md b/README.md
index ab85895..b2472a8 100644
--- a/README.md
+++ b/README.md
@@ -1 +1,2 @@
 # brewbase-ops
+Operations scripts for Brewbase.
diff --git a/bin/check-orders b/bin/check-orders
index 450199b..e91f21e 100755
--- a/bin/check-orders
+++ b/bin/check-orders
@@ -4,7 +4,7 @@
 # Usage: check-orders [URL]
 #   URL  health endpoint to check (default: http://localhost:8080/health)
 #
-# Exit status: 0 when the API answers, 1 when it does not.
+# Exit status: 0 when the API answers, 1 when it is down or too slow.
 set -euo pipefail
 
 url="${1:-http://localhost:8080/health}"
@@ -13,6 +13,6 @@ timeout=5
 if curl -fsS --max-time "$timeout" "$url" >/dev/null; then
   echo "orders-api OK"
 else
-  echo "orders-api DOWN ($url)"
+  echo "orders-api DOWN ($url) at $(date -u +%FT%TZ)"
   exit 1
 fi
```

The script has **two hunks**. The second one (the timestamp) is a feature; the first (the comment) belongs with the README change as documentation. Stage only the feature:

```bash
git add -p bin/check-orders      # answer n to the first hunk, y to the second
```

```text
diff --git a/bin/check-orders b/bin/check-orders
...
-# Exit status: 0 when the API answers, 1 when it does not.
+# Exit status: 0 when the API answers, 1 when it is down or too slow.
...
(1/2) Stage this hunk [y,n,q,a,d,k,K,j,J,g,/,e,p,P,?]? n
@@ -13,6 +13,6 @@ timeout=5
...
-  echo "orders-api DOWN ($url)"
+  echo "orders-api DOWN ($url) at $(date -u +%FT%TZ)"
...
(2/2) Stage this hunk [y,n,q,a,d,K,J,g,/,e,p,P,?]? y
```

(The list of letters varies a little between Git versions; `?` explains each.) Now look at all three states:

```bash
git status -s
git diff --staged
git diff --stat
```

```text
 M README.md
MM bin/check-orders
diff --git a/bin/check-orders b/bin/check-orders
index 450199b..8da3d8c 100755
--- a/bin/check-orders
+++ b/bin/check-orders
@@ -13,6 +13,6 @@ timeout=5
 if curl -fsS --max-time "$timeout" "$url" >/dev/null; then
   echo "orders-api OK"
 else
-  echo "orders-api DOWN ($url)"
+  echo "orders-api DOWN ($url) at $(date -u +%FT%TZ)"
   exit 1
 fi
 README.md        | 1 +
 bin/check-orders | 2 +-
 2 files changed, 2 insertions(+), 1 deletion(-)
```

- `MM`: the script has a staged version (the feature) **and** further unstaged changes (the comment).
- `git diff --staged` shows exactly the next commit: one hunk.
- `git diff --stat` summarises what is still unstaged.

Commit the feature, then the documentation with a body. Without `-m`, Git opens your editor; here the message is given on standard input with `-F -` so the example is reproducible:

```bash
git commit -m "feat(check-orders): print the time when the API is down"
git add README.md bin/check-orders
git commit -F - <<'MSG'
docs: describe the toolkit and slow-API failures

check-orders already failed when the API took longer than the timeout,
but the usage text did not say so. On-call engineers read this text
first, so make the behaviour explicit.
MSG
```

### 7.4 Explore the history

```bash
git log --oneline
git log --oneline --graph --decorate --all
git log --stat -1
```

```text
443178e docs: describe the toolkit and slow-API failures
a2e6c66 feat(check-orders): print the time when the API is down
7229d7f chore: import brewbase-ops scripts and config
* 443178e (HEAD -> main) docs: describe the toolkit and slow-API failures
* a2e6c66 feat(check-orders): print the time when the API is down
* 7229d7f chore: import brewbase-ops scripts and config
commit 443178e71ea0b2e624b770765ee9f2bb0f2f3ac6
Author: Asha Rao <asha.rao@example.com>
Date:   Thu Nov 12 10:25:00 2026 +0530

    docs: describe the toolkit and slow-API failures
    
    check-orders already failed when the API took longer than the timeout,
    but the usage text did not say so. On-call engineers read this text
    first, so make the behaviour explicit.

 README.md        | 1 +
 bin/check-orders | 2 +-
 2 files changed, 2 insertions(+), 1 deletion(-)
```

- `(HEAD -> main)`: you are on branch `main`, which points at the newest commit. With one branch the graph is a straight line; C09-L04 makes it branch.
- The full ID is 40 hexadecimal characters; any unique prefix (normally 7) can be used in commands.

Now ask questions of the history:

```bash
git log --oneline -S 'date -u'          # which commit added the timestamp?
git log --oneline -- README.md          # which commits touched the README?
git log --oneline --author=Asha         # what did Asha commit?
git show --stat HEAD                    # the latest commit, summarised
```

```text
a2e6c66 feat(check-orders): print the time when the API is down
443178e docs: describe the toolkit and slow-API failures
7229d7f chore: import brewbase-ops scripts and config
443178e docs: describe the toolkit and slow-API failures
a2e6c66 feat(check-orders): print the time when the API is down
7229d7f chore: import brewbase-ops scripts and config
commit 443178e71ea0b2e624b770765ee9f2bb0f2f3ac6
...
```

The pickaxe found the single commit that introduced the text, even though later commits changed the same file. Use `git show a2e6c66` to see its full diff.

### 7.5 Undo before committing: restore and unstage

```bash
echo "listen_port=9999" > config/app.conf     # an accidental overwrite
git status -s
git restore config/app.conf                   # discard it
git status -s; cat config/app.conf

echo "currency=EUR" >> config/app.conf
git add config/app.conf; git status -s        # staged
git restore --staged config/app.conf; git status -s   # unstaged, edit kept
git restore config/app.conf                   # and now discarded
```

```text
 M config/app.conf
listen_port=8080
currency=INR
M  config/app.conf
 M config/app.conf
```

After `git restore` the status is empty and the file is back to the committed content. `restore --staged` moved the change from the left column (`M `) to the right (` M`): unstaged, not lost.

### 7.6 Rename, delete, and a secret committed by mistake

```bash
git mv bin/check-orders bin/bb-check-orders
git status -s
git commit -q -m "refactor: prefix scripts with bb-"
git rm -q README.md; git status -s           # delete and stage the deletion...
git restore --staged README.md; git restore README.md   # ...then change your mind
```

```text
R  bin/check-orders -> bin/bb-check-orders
D  README.md
```

Now the mistake this lesson most wants you to avoid. Someone adds a file containing a token and commits it, then tries to fix it:

```bash
printf 'API_TOKEN=abc123\n' > config/secrets.conf
git add config/secrets.conf && git commit -q -m "chore: add secrets (oops)"
git rm --cached config/secrets.conf          # stop tracking, keep the file on disk
echo 'config/secrets.conf' >> .gitignore
git add .gitignore && git status -s
git commit -q -m "chore: stop tracking config/secrets.conf"
git show HEAD~1:config/secrets.conf          # the commit before the latest one
```

```text
rm 'config/secrets.conf'
M  .gitignore
D  config/secrets.conf
API_TOKEN=abc123
```

The file is no longer tracked and is ignored from now on, but the last command shows the token is **still in history**: anyone with a clone can read it. (`HEAD~1` means "the parent of HEAD"; C09-L03 explains the notation.) In real life this token must be **revoked and replaced** now; removing it from history is C09-L11's job.

### 7.7 Personal ignores and following renames

```bash
mkdir -p ~/.config/git
printf '*.swp\n.DS_Store\n.vscode/\n' > ~/.config/git/ignore     # your global ignore file
touch .DS_Store
git check-ignore -v .DS_Store
git log --oneline -- bin/bb-check-orders
git log --oneline --follow -- bin/bb-check-orders
```

```text
/home/learner/.config/git/ignore:2:.DS_Store	.DS_Store
701643b refactor: prefix scripts with bb-
701643b refactor: prefix scripts with bb-
443178e docs: describe the toolkit and slow-API failures
a2e6c66 feat(check-orders): print the time when the API is down
7229d7f chore: import brewbase-ops scripts and config
```

- The global file is used without any configuration because `~/.config/git/ignore` is Git's default location.
- Without `--follow`, the file's history starts at the rename; with it, Git follows the content back to the original name.

**Common errors in this demonstration:** `fatal: pathspec 'x' did not match any files` means a typo or a path relative to the wrong folder (Git paths are relative to your current directory). `nothing to commit, working tree clean` after editing means you saved in a different folder or the file is ignored (`git check-ignore -v file`). `Aborting commit due to empty commit message.` means you closed the editor without writing a message.

## 8. Hands-on lab

The full lab is in [`../labs/LAB02_Version_The_Brewbase_Ops_Folder/README.md`](../labs/LAB02_Version_The_Brewbase_Ops_Folder/README.md).

- **Objective:** put a Brewbase operations folder (scripts, configuration, logs and a secrets file) under Git on ubu1, with logs and secrets ignored; then turn a messy afternoon of changes into **three logical commits** with `git add -p`; finally answer five history questions with `log` and `show`.
- **Environment and cost:** ubu1 (or Git Bash on your host); free; 60-75 minutes.
- **You will:** write a `.gitignore` before the first commit and prove it with `check-ignore -v`; make an import commit; run the lab's "afternoon" script that changes four files at once; split those changes into a `fix`, a `feat` and a `docs` commit, using `add -p` where one file holds two of them; write each message in the Conventional Commits format; record the answers to the history questions in a file.
- **Validation:** `bash check.sh` verifies the number of commits, which change went into which commit, the ignore rules, that no secret or log was ever committed, the message format and your answers.

**Browser practice:** this lesson's page offers the whole loop in an in-browser Linux terminal with Git, including the same checker, if you want to practise without your VM.

## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| `git commit` says `nothing added to commit but untracked files present` | You never staged anything | `git add <files>`, check with `git status` |
| A change you made is missing from the commit | You edited the file after `git add` (`MM`) | `git diff` shows the unstaged part; `git add` it and commit again (or amend before pushing, C09-L06) |
| `git add .` picked up logs, `.env` or build output | No ignore rules yet | `git restore --staged <file>` (before committing); add rules; check with `git status --ignored` |
| A file in `.gitignore` still shows as modified | It is already tracked; ignore rules only affect untracked files | `git rm --cached <file>`, keep the rule, commit |
| `git check-ignore -v file` prints nothing | No rule matches (exit status 1) | Fix the pattern: trailing `/` means directories only; a leading `/` anchors to the top |
| A negation `!keep.log` does nothing | Its parent folder is ignored, and Git does not look inside ignored folders | Ignore the folder's contents (`logs/*`) instead of the folder, then negate |
| `git add -p` will not split two changes | They are on adjacent lines | Use `e` to edit the hunk, or commit them together |
| One-line summary over 72 characters, or "fixed stuff" | No message discipline | Imperative, specific, ≤ 50-72 characters; body for *why* |
| `git restore file` destroyed an afternoon's work | Unstaged edits were discarded; Git never had them | Check `git diff file` first; commit or stash (C09-L04) often |
| Secret committed | `git add .` without ignore rules or without reading the list | Rotate the secret immediately; then remove from history (C09-L11) |

**Debugging procedure for "Git did not record what I expected":** (1) `git status` (which area holds what); (2) `git diff` and `git diff --staged`; (3) `git show --stat HEAD` (what the last commit really contains); (4) `git check-ignore -v <path>` for files that never appear; (5) only then change anything.

**Security mistakes.** Committing `.env`, private keys (`id_ed25519`), cloud credentials, `*.pem`, kubeconfigs or database dumps; pasting a token into a script "just to test"; assuming a private repository makes committed secrets safe (it will be cloned, forked, backed up and possibly made public later). Keep a `.env.example` with placeholder values, and scan before pushing (C21 introduces Gitleaks).

## 10. Best practices

- **Run `git status` before and after every command** that changes state, and `git diff --staged` before every commit.
- **One logical change per commit.** If the message needs "and", consider two commits. Use `git add -p` to separate them.
- **Write messages for the reader at 3 a.m.:** type and scope, imperative summary of at most 50-72 characters, and a body that explains *why*.
- **Create `.gitignore` before the first `git add`**, with logs, local environment files and build output; keep personal editor rules in the global ignore file.
- **Never commit secrets**; commit a `.env.example` instead; treat any committed secret as leaked.
- **Commit small and often.** Small commits are easy to review, to search with `log -S`, and to revert. Uncommitted work is the only work Git cannot give back.
- **Use `restore` and `switch`**, not `checkout`, in your own commands and scripts; understand `checkout` when you read older instructions.
- **Avoid `git commit -a`** until you can predict its effect from `git status`; never use `git add .` without reading what it staged.


## 11. Knowledge check

Answer the questions below before looking at the answer key in `../exercises/L02_answers.md`.

1. Which command shows what will be recorded in the next commit?
   a) `git diff`
   b) `git diff --staged`
   c) `git status`
   d) `git show HEAD`
   *b

2. You have made two unrelated changes in the same file and want them in separate commits. Which command lets you stage individual hunks interactively?
   a) `git add .`
   b) `git add -A`
   c) `git add -p`
   d) `git add -u`
   *c

3. You initialise a fresh repository for the Brewbase project. Which of the following belongs in `.gitignore`?
   a) `README.md` and `bin/`
   b) `.env` and `logs/`
   c) `Makefile` and `src/`
   d) `tests/` and `Dockerfile`
   *b

4. A colleague accidentally committed `config/database.yml` last week. The file is tracked. You add `config/database.yml` to `.gitignore` but `git status` still shows it as modified. What is the correct fix?
   a) `git rm --cached config/database.yml` then commit
   b) `git rm config/database.yml` then commit
   c) `git restore --staged config/database.yml`
   d) Delete the line from `.gitignore` and add a negation rule

   *a

5. You are writing a Conventional Commits message for a pull-request that adds the `/orders/summary` endpoint. Which prefix is correct?
   a) `chore(orders): add summary endpoint`
   b) `refactor(orders): add summary endpoint`
   c) `feat(orders): add summary endpoint`
   d) `ci(orders): add summary endpoint`
   *c

6. The 50/72 guideline for commit messages means:
   a) The subject must be exactly 50 characters; each body line exactly 72.
   b) The subject should be ~50 characters (hard cap 72); the body wraps at 72 characters.
   c) After 50 commits you must squash; after 72 you must rebase.
   d) `git log --oneline` shows 50 characters; `git show` shows 72.
   *b

7. You edited `app.py` but have not staged it yet. You decide to discard your edits and go back to the last staged (index) version. Which command achieves this?
   a) `git restore app.py`
   b) `git restore --staged app.py`
   c) `git reset --hard`
   d) `git checkout -- app.py` (old syntax, same effect as a)
   *a

8. You need to find which commit first introduced the string `DROP TABLE orders` anywhere in the codebase. Which command is best suited for this?
   a) `git grep 'DROP TABLE orders'`
   b) `git diff HEAD 'DROP TABLE orders'`
   c) `git log --author='DROP TABLE orders'`
   d) `git log --oneline -S 'DROP TABLE orders'`
   *d

## 12. Practical assignment

### Automate the Git baseline for a new machine

**Context:** Every time Brewbase spins up a new developer workstation or CI runner, someone has to configure Git by hand before the first commit can be made. The goal of this assignment is a single script that installs a known-good Git configuration and proves it works.

**Task:** Write a Bash script called `setup-git.sh` that accepts two positional arguments - the developer's full name and email address - and sets up a complete Git baseline configuration.

```
./setup-git.sh "Alex Smith" "alex@brewbase.dev"
```

**What the script must configure:**

| Setting | Value |
|---|---|
| `user.name` | First argument (`$1`) |
| `user.email` | Second argument (`$2`) |
| `init.defaultBranch` | `main` |
| `core.editor` | `nano` |
| `core.autocrlf` | `input` |

**What the script must also do:**

Configure Git's `init.templateDir` to point to `~/.config/git/template`, then create `~/.config/git/template/.gitattributes` containing:

```
* text=auto
*.sh text eol=lf
```

This ensures every repository initialised with `git init` automatically inherits the correct line-ending rules.

**Acceptance criteria:**

1. The script accepts exactly two arguments; if called with the wrong number it prints a usage message to stderr and exits with code 2.
2. Running `./setup-git.sh "Alex Smith" "alex@brewbase.dev"` twice in a row produces **identical** output from `git config --global --list` (idempotent; no duplicate keys).
3. After running the script, a fresh `git init myrepo && cat myrepo/.gitattributes` shows both lines from the template.
4. After running the script, committing a `*.sh` file and running `git ls-files --eol` on it shows `i/lf` in the index attribute column.
5. The user's name and email come from the script arguments, not from values hardcoded in the script body.

**Deliverable:** a single file `setup-git.sh`, executable, with a brief comment block at the top describing what it does, its arguments and its exit codes.

**Hints:** see `../exercises/L02_hints.md` - open one hint at a time.

**Reference solution:** `../exercises/L02_solution.md` (read after you have attempted the task).

## 13. Lesson summary

This lesson covered the everyday Git loop that you will run dozens of times a day: **look** (`status`, `diff`), **choose** (`add`, `add -p`, `restore`), **record** (`commit`) and **explore** (`log`, `show`).

The three-area model is the mental map for everything Git does:

- **Working tree** — the files you edit.
- **Index (staging area)** — the exact snapshot that will become the next commit; `git add` fills it.
- **Repository** — the committed history; `git commit` writes to it from the index.

`git diff` compares working tree with the index; `git diff --staged` compares the index with HEAD. Run `git diff --staged` before every commit as a last check.

`git add -p` lets you stage individual hunks, turning a messy afternoon into several clean, logical commits. Combined with `.gitignore`, which keeps logs, secrets, and generated files out of history from the first commit, this is the foundation of a maintainable repository.

Commit messages follow the **50/72 guideline** (summary ~50 characters, body wrapped at 72) and **Conventional Commits** (`feat`, `fix`, `docs`, `chore`) to make history searchable and automatable.

`git restore` and `git switch` are the modern replacements for the overloaded `git checkout`; `git rm --cached` stops tracking a file without deleting it. Never commit secrets — treat any that reach a pushed commit as leaked and rotate them immediately.

**Key takeaways:**
- Run `git status` before and after every command; run `git diff --staged` before every commit.
- One logical change per commit; use `git add -p` to split mixed edits.
- Create `.gitignore` before the first `git add`, and never commit secrets.
- Use `restore` and `switch`; understand `checkout` when reading older guides.

## 14. Further learning

These resources go deeper on the topics covered here. All are free.

| Resource | Author / publisher | Focus |
|---|---|---|
| *Pro Git*, chapters 2-3 | Scott Chacon, Ben Straub (Apress) | Full reference on the everyday loop, staging, and history exploration; free at [git-scm.com/book](https://git-scm.com/book) |
| Learn Git Branching (interactive) | Peter Cottle | Visual, in-browser exercises for staging and history navigation; [learngitbranching.js.org](https://learngitbranching.js.org) |
| Atlassian Git Tutorials | Atlassian | "Saving Changes", "Inspecting a Repository" and "Undoing Changes" tutorials; [atlassian.com/git/tutorials](https://www.atlassian.com/git/tutorials) |
| Conventional Commits specification | conventionalcommits.org | The full `type(scope): description` specification; [conventionalcommits.org](https://www.conventionalcommits.org) |

The next lesson (C09-L03) goes inside the `.git` directory to explain what Git actually stores — objects, refs and the commit graph — which makes every command in this lesson predictable at the file level.
