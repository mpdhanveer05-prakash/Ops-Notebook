# C09-LAB02 Version the Brewbase ops folder

> Lesson: [C09-L02 The everyday loop - status, add, commit, log](../../lessons/L02_The_Everyday_Loop_Status_Add_Commit_Log.md) · Tier: `local-vm` · Cost: free · 60-75 minutes · Status: draft

## Objective

Put a Brewbase operations folder under Git: scripts and configuration are versioned, while logs, temporary files, an editor swap file and a `.env` file with secrets are ignored from the very first commit. Then take an afternoon of untidy changes, made all at once, and record them as **three logical commits** (a fix, a feature and documentation), using `git add -p` where one file contains two of them. Finally, answer five questions about the history using `git log` and `git show`.

**Success:** `bash check.sh` verifies the ignore rules, that no secret or log was ever committed, the four commits and what each one contains, the Conventional Commits messages, and your answers.

## Environment and cost

ubu1 (Ubuntu Server 24.04) as the main environment; Git Bash on Windows works identically. Free; everything is local. You need the C09-LAB01 baseline (identity, `init.defaultBranch main`, an editor).

## Prerequisites

- C09-L02 read, especially sections 4.2 to 4.4, 4.9 and 4.10, and the demonstration in section 7.
- C09-LAB01 completed on the machine you use.
- The course labs in `~/c09-labs` (C09-LAB01, Prerequisites).

## Tools and versions

| Tool | Written against | Used for |
|---|---|---|
| Git | 2.56.0 (Git for Windows); 2.43.0 on Ubuntu 24.04 | Everything |
| Bash, GNU sed, find | Ubuntu 24.04 / Git Bash | `setup.sh` and `afternoon.sh` |

## What you will build (sketch)

```text
~/c09-work/lab02/
├── answers.txt                 ← your five answers (step 5)
└── brewbase-ops/               ← becomes the repository
    ├── .gitignore              ← you write this first
    ├── .env.example            ← tracked: placeholders only
    ├── .env                    ← ignored: real (fake) secrets
    ├── README.md
    ├── bin/check-orders        ← tracked, executable
    ├── bin/bb-logs             ← tracked, executable
    ├── bin/.check-orders.swp   ← ignored
    ├── config/app.conf
    ├── lib/common.sh
    ├── logs/  orders.log, archive/…    ← ignored
    └── tmp/   report-cache.json        ← ignored

History you will produce on main (IDs will differ):
* docs: ...      README.md + the BB_TIMEOUT usage comment in bin/check-orders
* feat(bb-logs): ...   bin/bb-logs only
* fix(check-orders): ...   the curl -f line in bin/check-orders only
* chore: import brewbase-ops scripts and config
```

The order of the three later commits is up to you.

## Steps

### Step 1: set up the folder

```bash
cd ~/c09-labs/LAB02_Version_The_Brewbase_Ops_Folder
bash setup.sh
cd ~/c09-work/lab02/brewbase-ops
ls -la; ls -la bin logs tmp
```

`setup.sh` lists the eleven files it created. Read `.env` and `.env.example`: one contains the values, the other only the names.

### Step 2: ignore rules before anything else

1. Create `.gitignore` with rules that ignore the `logs` folder, any `*.log` file, the `tmp` folder, `.env` and editor swap files (`*.swp`). Be careful **not** to ignore `.env.example`: a pattern such as `.env*` would.
2. Initialise the repository and prove the rules:

```bash
git init
git status --short --ignored
git check-ignore -v .env logs/orders.log bin/.check-orders.swp tmp/report-cache.json
git check-ignore -v .env.example; echo "exit status $?"
```

```text
?? .env.example
?? .gitignore
?? README.md
?? bin/
?? config/
?? lib/
!! .env
!! bin/.check-orders.swp
!! logs/
!! tmp/
.gitignore:6:.env	.env
.gitignore:2:logs/	logs/orders.log
.gitignore:7:*.swp	bin/.check-orders.swp
.gitignore:4:tmp/	tmp/report-cache.json
exit status 1
```

(Line numbers depend on your file.) Exit status 1 for `.env.example` means **no rule matches**, which is what you want.

### Step 3: the import commit

```bash
git add .
git status --short          # read the list: seven files, no .env, no logs
git commit -m "chore: import brewbase-ops scripts and config"
git show --stat HEAD
```

The output of `git show --stat` should include `create mode 100755 bin/check-orders` and `bin/bb-logs`. In **Git Bash on Windows** the mode will be `100644`; fix it before committing with `git add --chmod=+x bin/check-orders bin/bb-logs` (C09-L01 section 4.9), or afterwards with the same command and `git commit --amend --no-edit`.

### Step 4: the untidy afternoon

```bash
bash ~/c09-labs/LAB02_Version_The_Brewbase_Ops_Folder/afternoon.sh
git status
git diff
```

`afternoon.sh` makes, all at once, the changes a busy engineer made in one afternoon:

- in `bin/check-orders`, a **bug fix** (`curl -sS` becomes `curl -fsS`, so an HTTP 500 answer is a failure, not "OK") and, ten lines higher, a **documentation** line describing `BB_TIMEOUT`;
- in `bin/bb-logs`, a **new feature**: the `--since` option;
- in `README.md`, a new **documentation** section;
- more log lines and a temporary file, which your ignore rules should keep out of `git status`.

Record this as exactly **three commits**:

| Commit | Contains | Message type |
|---|---|---|
| The fix | Only the `curl -fsS` hunk of `bin/check-orders` | `fix(check-orders): ...` |
| The feature | Only `bin/bb-logs` | `feat(bb-logs): ...` |
| The documentation | `README.md` and the `BB_TIMEOUT` comment hunk of `bin/check-orders` | `docs: ...` (write a body: why does this help?) |

Use `git add -p bin/check-orders` and answer per hunk. Before every commit, run `git diff --staged` and read it. Write summaries in the imperative, at most 50-72 characters. For the docs commit, run `git commit` without `-m` and write a body in your editor.

### Step 5: answer five questions from the history

Create `~/c09-work/lab02/answers.txt` (outside the repository) with exactly these five lines, filling in each answer from Git's output. Do not guess from memory: find each answer with a command, and note which command you used.

```text
Q1=<short ID (at least 7 characters) of the commit that added the text --since>
Q2=<number of files added by the import commit>
Q3=<the path of the file changed by the fix commit>
Q4=<number of commits that changed bin/check-orders>
Q5=<the author date of the import commit, as YYYY-MM-DD>
```

Useful commands: `git log -S`, `git show --stat` or `--name-only`, `git log --oneline -- <path>`, `git log --format=%ad --date=short`.

## Validation

```bash
cd ~/c09-labs/LAB02_Version_The_Brewbase_Ops_Folder && bash check.sh
```

```text
PASS .env is ignored
PASS logs/orders.log is ignored
PASS logs/archive/orders-2026-11-01.log is ignored
PASS bin/.check-orders.swp is ignored
PASS tmp/report-cache.json is ignored
PASS .env.example is not ignored
PASS .gitignore and .env.example are committed
PASS no .env, log, swap or tmp file appears in any commit
PASS the branch is main
PASS main has 4 commits (import + 3)
PASS bin/check-orders is committed as executable
PASS bin/bb-logs is committed as executable
PASS e163f63 is the bug fix alone, typed fix: fix(check-orders): treat HTTP error responses as failures
PASS 8a986dd is the --since feature alone, typed feat: feat(bb-logs): add --since to show only recent lines
PASS d9e5b38 is the documentation (README + usage comment), typed docs: docs: list the scripts and document BB_TIMEOUT
PASS all summaries follow Conventional Commits and are at most 72 characters
PASS working tree is clean
PASS Q1 commit that added --since: 8a986dd
PASS Q2 files in the import commit: 7
PASS Q3 file changed by the fix: bin/check-orders
PASS Q4 commits that changed bin/check-orders: 3
PASS Q5 date of the import commit: 2026-11-12
RESULT: all checks passed
```

The checker classifies each commit by the files it changed and the lines it added, so your messages and IDs will differ; the structure must not. It also searches **every** commit for `.env`, logs, swap and tmp files: a secret committed and then removed still fails, because it is still in history.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL .env.example is ignored` | A pattern such as `.env*` | Use exactly `.env`; check with `git check-ignore -v .env.example` |
| `FAIL these paths were committed at some point: .env ...` | `git add .` ran before the ignore rules | Start again: `bash setup.sh` (it is only a lab; in real life: rotate the secret, C09-L11) |
| `FAIL ... mixes or misplaces changes` | Both `check-orders` hunks in one commit | Before pushing you can redo the split: `git reset --soft HEAD~3` moves the three commits back into the index (C09-L11 explains `reset`); or run `setup.sh` again |
| `add -p` shows one hunk containing both changes | The file was edited differently from the lab's | Use `s` to split; if it cannot, `e` to edit the hunk |
| `FAIL ... mode '100644'` | Committed from Windows without `--chmod=+x` | `git add --chmod=+x bin/check-orders bin/bb-logs`, then a commit; or amend the import commit before the others |
| `FAIL the branch is 'master'` | `init.defaultBranch` not set (C09-LAB01) | `git branch -m main` |
| `FAIL Q2 ...` | Counting files from memory | `git show --stat <import commit>` counts them for you |
| `warning: in the working copy of '...', LF will be replaced by CRLF` (Git Bash) | `core.autocrlf=true` on Windows | Information only (C09-L01 section 4.8) |
| `afternoon.sh` says the changes were already applied | It runs once per setup | `bash setup.sh` to start the lab again |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

If you want to keep your history, copy the repository first: `cp -a ~/c09-work/lab02/brewbase-ops ~/brewbase-ops`.

## Stretch goals

- Add your own scripts from C02 (for example `onboard.sh` from C02-LAB24) in one more `feat` commit, with a `.gitattributes` from C09-L01 in a `chore` commit. (Run `check.sh` before doing this: it expects exactly four commits.)
- Use `git log -G 'timeout'` and `git log -S 'timeout'` and explain why they return different commits.
- Write a global ignore file (`~/.config/git/ignore`) for your own editor and confirm with `git check-ignore -v` that it, not the project's `.gitignore`, ignores your editor files.
