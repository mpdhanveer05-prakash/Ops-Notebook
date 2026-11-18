---
id: C09-L11
course: C09
module: C09-M4
title: Undoing mistakes - restore, revert, reset, reflog and bisect
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C09-L10]
environment: local
cost: "Free"
tools: ["Git 2.4x or later (examples run with Git 2.56.0)", "git-filter-repo 2.47.0 (installed separately)", "Bash (Git Bash on Windows, any shell on macOS/Linux)", "awk, tar"]
diagrams: [C09-D11]
labs: [C09-LAB11]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Undoing mistakes - restore, revert, reset, reflog and bisect

## 1. Lesson introduction

Every engineer who uses Git for long enough has a bad day. You run `git reset --hard` to "sync with the server" and two days of commits vanish. You delete a branch while tidying up and realise it was never pushed. Finance reports that order totals are a rupee out "since a while ago", and nobody knows which of the last forty commits caused it. Security finds an API token in the shared repository, even though someone deleted it in a later commit.

At that moment, the dangerous thing is not the mistake. It is the first fix you find on the internet, typed in a hurry. A `push --force` to "undo" a bad commit on main destroys your teammates' work. A second `reset --hard` overwrites the evidence you needed. Deleting a file that contains a password, in a new commit, leaves the password in every clone.

Git almost never loses committed work immediately. It keeps a private diary of where your branches have been (the **reflog**), it can create a new commit that cancels an old one (**revert**), it can move a branch pointer and leave your files alone (**reset**), and it can find the commit that broke something by binary search (**bisect**). The skill is choosing the right tool for the situation, and the deciding question is almost always the same: **has anyone else got this history yet?**

**The problem this lesson solves:** you will learn to choose between restore, amend, revert and reset for a given mistake, recover "lost" commits and deleted branches from the reflog, find the commit that introduced a bug with `git bisect` (by hand and automatically with `bisect run`), and respond correctly to a leaked secret: rotate it first, then remove it from history, knowing what history rewriting cannot reach. The lab gives you a repository broken in four ways at once, with the rule "lose nothing".

## 2. Prerequisites

- Blobs, trees, commits, refs and HEAD, and how a branch is just a pointer to a commit (C09-L03).
- Branching and merging, including merge commits with two parents (C09-L04); amending and interactive rebase (C09-L06).
- Remotes, `git push`, remote-tracking branches such as `origin/main` and why rewriting pushed history is risky (C09-L07).
- Annotated tags such as `v1.0.0` (C09-L10).
- Basic Bash: running a script and reading its exit status with `echo $?` (C06-L03 is useful, not required).

**Self-check:**
1. What exactly is `main` in a Git repository, at the file level?
2. What is the difference between `origin/main` and `main` in your clone?
3. A merge commit has two parents. Which one is "parent 1" when you merged `feature/x` into `main` while on `main`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Choose** between `git restore`, `git commit --amend`, `git revert` and `git reset` (soft, mixed, hard) for a given mistake, depending on whether the history is shared.
2. **Recover** lost commits and deleted branches with the reflog.
3. **Find** the commit that introduced a bug with `git bisect`, manually and with `git bisect run`.
4. **Respond** correctly to a secret committed and pushed: rotate it first, then remove it from history with `git filter-repo`, and **explain** the limits of a history rewrite.
5. **Revert** a merge commit on a shared branch with `-m 1`, and explain how to bring the work back later.

## 4. Conceptual explanation

### 4.1 Three places your work lives

To undo something you first have to know *where* it is. Git keeps your work in three places (C09-L02, Figure C09-D02):

| Place | What it holds | Command that shows it |
|---|---|---|
| **Working tree** | The files you edit | `git status` (red), `git diff` |
| **Index** (staging area) | The snapshot that the next commit will record | `git status` (green), `git diff --staged` |
| **Repository** (commits and refs) | Commits, and the branch pointers (refs) that name them; `HEAD` says which branch you are on | `git log`, `git show` |

Each undo command works on one or more of those places:

- `git restore` changes the **working tree** (or, with `--staged`, the **index**). It never touches commits.
- `git commit --amend` replaces the **last commit** with a new one.
- `git reset` moves the **current branch pointer**, and optionally resets the index and working tree to match.
- `git revert` adds a **new commit** that applies the opposite of an old one. It never changes existing commits.

### 4.2 The deciding question: has the history been shared?

A commit ID is a hash of the commit's content, including its parent. Change anything about a commit (its message, its files, its parent) and you get a different commit with a different ID. Commands that "edit" history (`amend`, `reset`, `rebase`, `filter-repo`) really build replacement commits and move a branch to point at them. The old commits still exist for a while, but no branch names them.

That is harmless when nobody else has the old commits. It is harmful when they do. If you rewrite `main` after a teammate has pulled it, their clone still has the old commits, their next pull tries to merge two different histories, and the "removed" commits come back. Worse, if you force-push the rewrite, any commits they pushed in between are thrown away on the server.

So the rule that drives this whole lesson:

- **Private history** (only in your clone, never pushed, or pushed only to your own feature branch that nobody else uses): you may rewrite it. Use `amend`, `reset` or interactive rebase.
- **Shared history** (pushed to a branch others use, such as `main`, `develop` or a release branch): you **fix forward**. Use `revert`, which adds a commit and changes nothing that exists.

There is one exception, a leaked secret (section 4.9). Even then, rotation comes before any rewrite, and the rewrite is coordinated with everyone who has a copy.

### 4.3 Undoing uncommitted work: `git restore`

`git restore` (Git 2.23 and later) replaced two overloaded uses of `git checkout` and `git reset`:

| Situation | Modern command | Older command you will see in old guides |
|---|---|---|
| Throw away unstaged edits to a file | `git restore FILE` | `git checkout -- FILE` |
| Unstage a file, keep the edits | `git restore --staged FILE` | `git reset HEAD FILE` |
| Get a file back as it was in an older commit | `git restore --source=COMMIT FILE` | `git checkout COMMIT -- FILE` |

Be clear about which one destroys work. `git restore FILE` copies the index version over the working-tree file: your unstaged edits are gone, and because they were never committed, **no reflog can bring them back**. `git restore --staged FILE` only changes the index, so it is always safe.

**What changed:** older tutorials use `git checkout` for switching branches *and* for discarding file changes. Since Git 2.23, `git switch` handles branches and `git restore` handles files. Both forms still work; this course writes the modern ones.

### 4.4 Fixing the last commit: `git commit --amend`

You committed, then noticed a typo in the message or a forgotten file. `git commit --amend` builds a new commit from the current index, with the same parent as the last commit, and moves the branch to it:

- `git commit --amend -m "better message"` replaces the message.
- `git add forgotten.sh` then `git commit --amend --no-edit` adds the file and keeps the message.

The old commit is replaced, so amend is a history rewrite. Use it only before you push, or on your own feature branch before anyone reviews it (and then push with `--force-with-lease`, C09-L07).

### 4.5 Moving a branch: `git reset` and its three modes

`git reset TARGET` moves the current branch (and therefore HEAD) to `TARGET`, a commit such as `HEAD~2`, `origin/main` or a commit ID. The mode decides what happens to the index and working tree:

| Mode | Branch pointer | Index | Working tree | Typical use |
|---|---|---|---|---|
| `--soft` | moved to TARGET | unchanged (the undone commits' changes stay **staged**) | unchanged | Squash the last few local commits into one |
| `--mixed` (the default) | moved | reset to TARGET (changes become **unstaged**) | unchanged | Re-split commits, or un-commit and re-stage selectively |
| `--hard` | moved | reset to TARGET | reset to TARGET (**uncommitted changes to tracked files are lost**) | Throw away local commits and edits completely |

Notice what `--hard` destroys: uncommitted edits in tracked files. Those are gone for good. The *commits* it moved away from are not gone; they are still in the object store and listed in the reflog. Untracked files are not touched by any reset mode.

Two habits prevent most reset accidents:

1. Run `git status` before any `--hard`. If anything is modified, commit it, stash it (`git stash`) or decide consciously to lose it.
2. Before resetting to `origin/main`, run `git log --oneline origin/main..HEAD`. If that prints anything, those commits exist only in your clone, and a hard reset will hide them.

### 4.6 Fixing forward: `git revert`

`git revert COMMIT` works out the change that `COMMIT` introduced, applies the opposite change to your current branch, and commits it with a message such as `Revert "feat: ..."` and a body line `This reverts commit <full ID>.`. Nothing that exists is rewritten, so everyone can pull it normally. This is how you undo anything on a shared branch.

If later commits changed the same lines, the revert can conflict, exactly like a merge (C09-L05): resolve, `git add`, then `git revert --continue`, or give up with `git revert --abort`.

**Reverting a merge commit.** A merge has two parents, so "the change this commit introduced" is ambiguous: compared with which parent? You must say which parent is the mainline with `-m`:

```text
          A---B   feature/notify
         /     \
    ...-X---Y---M   main        (M's parent 1 is Y, parent 2 is B)
```

`git revert -m 1 M` means "undo everything M brought in relative to parent 1", which removes the effect of A and B from main. Parent 1 is the branch you were on when you merged (main), so `-m 1` is almost always the right choice when you merged a feature into main.

There is a trap. After the revert, A and B are still *in main's history*; only their effect was cancelled. If the feature is fixed and you run `git merge feature/notify` again, Git says "Already up to date", because those commits were merged already. To bring the work back you **revert the revert** (Git 2.43 and later titles it `Reapply "..."`), and then merge any new fix commits.

### 4.7 The reflog: Git's private diary

Every time a branch or HEAD moves in your clone (commit, reset, switch, merge, rebase, amend, pull), Git appends a line to a log under `.git/logs/`. That is the **reflog**. `git reflog` shows HEAD's diary, newest first:

```text
5c3eac9 HEAD@{0}: reset: moving to HEAD~1
46b5809 HEAD@{1}: commit: feat: compress backups and log completion
```

`HEAD@{1}` means "where HEAD was one move ago". You can use that syntax anywhere Git expects a commit: `git log HEAD@{1}`, `git branch rescue HEAD@{1}`. Each branch has its own reflog too (`git reflog show main`, `main@{2}`), and you can ask by time: `main@{yesterday}`.

What you need to know about it:

- **It is local.** Your reflog records moves in your clone only. It is not pushed, not fetched, and a fresh clone starts with an empty one. Hosting platforms do not offer you their server-side reflog, which is why recovering from someone else's force-push (C09-L15) relies on *your* clone.
- **It expires.** `git gc` removes reflog entries older than 90 days (`gc.reflogExpire`), and entries for commits that are no longer reachable from any branch after 30 days (`gc.reflogExpireUnreachable`). After that, the unreachable commits can be pruned. In practice you have weeks, not minutes, but do not wait.
- **A deleted branch loses its own reflog**, but HEAD's reflog still lists every commit you made on it and the moment you switched away (`checkout: moving from feature/x to main`). The tip of the branch is the entry just before that switch.
- **Bare repositories** (like the server side of C09-L07) have reflogs off by default (`core.logAllRefUpdates` is false there).
- **Uncommitted work is not in it.** Only commits and ref moves are recorded.

If the reflog is gone, `git fsck --lost-found` lists *dangling* commits (commits no ref or reflog points to) that have not been pruned yet. It is the last resort.

The first thing to do when you find a lost commit is to **name it**: `git branch rescue/main HEAD@{1}`. A named branch cannot expire, and you can examine it calmly before merging or resetting.

### 4.8 Cleaning untracked files: `git clean`

Debugging leaves debris: `*.orig` files from a merge tool, a `debug/` folder, test dumps. These are **untracked** (Git has never recorded them), so no reset or restore touches them, and `git clean` is the command that deletes them. Because untracked files have no history, a deleted one is gone for good, so the habit is always a dry run first:

| Command | Effect |
|---|---|
| `git clean -n` | **Dry run**: list untracked files that would be removed (not directories) |
| `git clean -nd` | Dry run including untracked directories |
| `git clean -fd` | Delete them (`-f` "force" is required by default, `-d` includes directories) |
| `git clean -fdx` | Also delete **ignored** files such as build output and `.env` files: rarely what you want |
| `git clean -i` | Interactive: choose what to delete |

Read the `-n` list before you run `-f`. A notes file you never added, or a local `.env` with your only copy of some setting, would be deleted with the rest.

### 4.9 Finding the commit that broke something: `git bisect`

A test fails today. It passed at the last release, forty commits ago. Reading forty diffs is slow and you may miss the cause. `git bisect` performs a **binary search** over history: you name one bad commit and one good commit, Git checks out the commit halfway between them, you test it and say `good` or `bad`, and Git halves the range again. Each answer halves the remaining range, so about log2(N) tests are enough: 40 commits take about 6 tests (2^6 = 64 > 40), 1,000 commits about 10 (2^10 = 1,024).

The manual loop:

```bash
git bisect start                # begin a session (Git remembers where you were)
git bisect bad                  # the current commit (HEAD) is bad
git bisect good v1.0.0          # this older commit was good
# Git checks out a commit in the middle. Test it, then say:
git bisect good                 # or: git bisect bad, or: git bisect skip (cannot test this one)
# ...repeat until Git prints "<id> is the first 'bad' commit"
git bisect reset                # return to the branch you started on
```

`git bisect start BAD GOOD` gives both ends in one command. `git bisect skip` is for commits that cannot be tested (the build is broken for an unrelated reason). `git bisect log` prints the session so far, and `git bisect reset` always takes you back. Bisect checks out commits in **detached HEAD** state (C09-L03): you are not on a branch, so do not commit there.

**Automating it: `git bisect run`.** If a script can decide good or bad, Git can run the whole search by itself: `git bisect run bash test.sh`. Git runs the command at each step and reads its **exit status**:

| Exit status of the command | Bisect treats the commit as |
|---|---|
| 0 | good |
| 1 to 127, except 125 | bad |
| 125 | skip (cannot be tested) |
| 128 or more (for example a crash) | stops the whole bisect |

So a test script used with `bisect run` must exit 0 when the behaviour is correct, 1 when the bug is present, and 125 when the commit cannot be tested (for example the file under test does not exist yet). Keep the test script **outside the repository** (or untracked), because bisect checks out old commits and a tracked script would change underneath you.

Bisect only finds a *single transition* from good to bad. If the bug appeared, disappeared and appeared again, it reports one of the transitions; and if the test is flaky (it fails randomly), it gives a confident wrong answer. Make the test deterministic before trusting the result.

Bisect names the commit. It does not fix anything. On a shared branch, you then `git revert` that commit (or write a fix commit) and push.

### 4.10 A secret was committed and pushed

Someone committed `config/deploy.env` containing a staging API token and pushed it. Ten minutes later they noticed and pushed another commit that replaces the token with an environment variable. Is the problem solved? No:

- The token is still in the **first commit**, which is in the history of every clone, every fork, every CI cache that fetched the branch, and the hosting platform's copy.
- Anyone who fetched in those ten minutes, including automated scrapers that watch public repositories for credentials, may already have it.

The correct response has an order, and the order matters:

1. **Rotate (revoke and replace) the secret first.** Ask the owner of the system the token belongs to (here the Brewbase API) to revoke it and issue a new one, and update wherever the new one is needed. This is the only step that makes the leaked value useless, and it works no matter how many copies exist. Check the system's access logs for use of the old token.
2. **Remove it from history**, if policy requires it or the repository is public, by rewriting history with **`git filter-repo`**: in a fresh clone, replace the secret text (or delete the file) in every commit, then force-push the rewritten branches and tags.
3. **Coordinate**: everyone deletes their old clone and re-clones. Anyone who merges from an old clone reintroduces the commits. Open pull requests based on the old history must be recreated.
4. **Ask the platform** to purge what you cannot reach: hosting platforms keep cached views and references (for example of old pull requests) that a force-push does not remove, and their documentation describes contacting support for this.
5. **Prevent the next one**: secret scanning before push.

`git filter-repo` is a separate tool (a single Python script, installed with your package manager or `pip`); the Git project's own documentation recommends it over the old built-in `git filter-branch`, which is slow and easy to misuse. Its two most common forms:

- `git filter-repo --replace-text replacements.txt`, where each line is `old-text==>new-text`: rewrite that text in every file of every commit.
- `git filter-repo --invert-paths --path config/deploy.env`: remove a file from all of history.

Because it destroys history, filter-repo refuses to run in a clone that does not look fresh (more than one reflog entry), removes the `origin` remote afterwards so you cannot push by accident, and finally **expires all reflogs and prunes unreachable objects**. That last point is why, on a bad day with several problems, you **recover lost work first and rewrite last**.

**Why rewriting is never enough on its own.** You can only rewrite the copies you control. Forks, clones on laptops, CI caches, backups and anything an attacker already downloaded keep the old commits. On the shared server itself, the old objects are unreachable but still present until garbage collection runs (you will see this in section 7.8). That is why rotation is step 1, and why the incident note must say the token was rotated, not just "removed".

**Push protection and secret scanning in outline.** Platforms can scan pushes for known credential formats and block them before they land (GitHub calls this push protection; GitLab and Bitbucket Cloud have their own secret detection), and tools such as Gitleaks run the same kind of check locally or in CI. Configuring and operating them belongs to C21-L04; for this course, know that they exist and that they prevent this whole section.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Working tree | Your checked-out files on disk | The repository |
| Index (staging area) | The snapshot the next commit will record | The working tree |
| `git restore` | Copies file content into the working tree or (with `--staged`) the index | `git reset`, which moves a branch |
| Amend | Replace the last commit with a new one | Adding a new commit |
| `git reset` | Move the current branch to another commit; `--soft`, `--mixed` and `--hard` decide what happens to index and files | `git revert`; `git restore` |
| `git revert` | Add a new commit that cancels an old one; history unchanged | An "undo" that deletes the old commit |
| Mainline (`-m 1`) | The parent of a merge commit that a revert treats as the base | Parent 2, the merged branch |
| Reflog | Local log of every move of HEAD and of each branch | `git log`, which follows parents |
| `HEAD@{n}` | Where HEAD was n moves ago | `HEAD~n`, n parents back |
| Dangling commit | A commit no ref or reflog points to; pruned eventually | A deleted commit (it still exists until pruned) |
| Bisect | Binary search through history for the first bad commit | Blame (who last changed a line) |
| Rotate a secret | Revoke the old credential and issue a new one | Deleting it from the repository |
| History rewrite | Replacing commits with new ones (amend, reset, rebase, filter-repo) | Reverting |

## 5. Architecture and working principles

```mermaid
%% C09-D11 Which undo command? A decision guide
flowchart TD
    S(["Something went wrong"]) --> Q0{"Is a secret<br/>involved?"}
    Q0 -->|yes| SEC["1 ROTATE the secret now<br/>2 git filter-repo in a fresh clone<br/>3 force-push, everyone re-clones"]
    Q0 -->|no| Q1{"Where is the mistake?"}
    Q1 -->|"working tree only<br/>(unstaged edits)"| R1["git restore FILE<br/>(edits are discarded for good)"]
    Q1 -->|"staged, not committed"| R2["git restore --staged FILE<br/>(edits stay in the working tree)"]
    Q1 -->|"in a commit"| Q2{"Has the commit been<br/>pushed or shared?"}
    Q1 -->|"commits or a branch<br/>have disappeared"| RL["git reflog<br/>git branch rescue HEAD@{n}"]
    Q1 -->|"a bug appeared,<br/>commit unknown"| BI["git bisect start BAD GOOD<br/>git bisect run TEST"]
    BI --> Q2
    Q2 -->|"no, only local"| Q3{"What do you want<br/>to keep?"}
    Q3 -->|"fix the last commit"| AM["git commit --amend"]
    Q3 -->|"keep changes staged"| SO["git reset --soft TARGET"]
    Q3 -->|"keep changes unstaged"| MI["git reset --mixed TARGET<br/>(the default)"]
    Q3 -->|"throw changes away"| HA["git reset --hard TARGET<br/>(check git status first)"]
    Q2 -->|"yes, others may have it"| Q4{"Is it a merge commit?"}
    Q4 -->|no| RV["git revert COMMIT"]
    Q4 -->|yes| RM["git revert -m 1 MERGE"]
    HA -. "went too far?" .-> RL
```

*Figure C09-D11: a decision flow for undoing a Git mistake. The first question is always whether a secret was involved; if yes, rotate before anything else. Otherwise the flow splits on where the problem lives and whether the history is shared.*

The decision tree maps to seven concrete paths:

1. **Secret involved?** Rotate the credential immediately in the upstream system (revoke the old key, issue a new one, update every consumer). Only then start `git filter-repo` to rewrite history. Reversal order is impossible: once you force-push the rewrite, the token is gone from the repository, but it may already be in attacker hands. Rotating makes it useless regardless.

2. **Working tree only (unstaged edits).** Use `git restore FILE`. This is permanent - the file content is overwritten with the indexed version and there is no reflog entry. Run `git diff` and read what you are about to lose before running the command.

3. **Staged but not committed.** Use `git restore --staged FILE`. The file returns to the working tree as modified but un-staged. No work is lost; the index is updated to match the last commit.

4. **In a commit that has not been shared.** You have several options depending on how much you want to keep. `git commit --amend` replaces the last commit only. `git reset --soft TARGET` moves the branch pointer and leaves the undone changes staged. `git reset --mixed TARGET` (the default) leaves them unstaged. `git reset --hard TARGET` discards them from both the index and the working tree.

5. **In a commit that has been shared (pushed to a branch others use).** Create a new commit that cancels the old one with `git revert COMMIT`. For a merge commit add `-m 1` to name the mainline parent. The revert commit is pushed normally; no force-push is needed.

6. **Commits or a branch have disappeared.** Run `git reflog` to see the recent movement of HEAD. Find the entry that matches the last known good state - for example `HEAD@{3}` - and immediately create a named branch: `git branch rescue HEAD@{3}`. A named branch does not expire with garbage collection, giving you time to inspect and merge.

7. **A bug appeared but you do not know which commit caused it.** Run `git bisect start`, mark a known bad commit and a known good commit, then let `git bisect run bash test.sh` perform an automated binary search. Each iteration halves the remaining commits; 40 commits need about 6 iterations. When bisect reports the first bad commit, use `git revert` on a shared branch or `git reset` if the work is local.

## 6. Real-world engineering examples

### Example 1: The 3am hard reset accident

An operations engineer needs to sync the monitoring-scripts repository before an incident review. She runs:

```bash
git checkout main
git reset --hard origin/main
```

She believes this pulls in the latest remote changes. What it actually does is move the local `main` to wherever `origin/main` was the last time she ran `git fetch` - which was three days ago. She has just hidden her own two days of local commits to a new alerting script. The terminal shows nothing alarming; `git log --oneline -5` shows only the old commits.

**Recovery.** She has not pushed, so the commits are still in the object store and in the reflog:

```bash
git reflog
# 1f42c88 HEAD@{0}: reset: moving to origin/main
# 46b5809 HEAD@{1}: commit: fix: adjust threshold for disk alert
# 9e1a3b2 HEAD@{2}: commit: feat: add memory saturation alert
# 3c7d001 HEAD@{3}: commit: chore: reorganise alert directory layout
# ...
```

`HEAD@{3}` is where `main` was before the reset. She creates a rescue branch, checks the log, and merges it back:

```bash
git branch rescue/alerting HEAD@{3}
git log rescue/alerting --oneline -5   # confirms the three commits are there
git merge rescue/alerting              # fast-forward: main moves back up
git branch -d rescue/alerting
```

She fetches properly (`git fetch`), rebases or merges to include the remote changes, and pushes.

### Example 2: The regression nobody can find

Brewbase's Python pricing worker started over-charging customers by exactly one rupee sometime last week. Finance noticed it in the settlement report. `git log --oneline v2.3.1..HEAD` shows 60 commits since the last known-good release tag. Reading 60 diffs would take hours; a test can determine whether a given commit has the bug.

```bash
# In the repository root
cat tests/test-price.sh
#!/usr/bin/env bash
python worker/pricing.py --test 2>/dev/null
exit $?   # exits 0 if prices are correct, 1 if the off-by-one is present

git bisect start
git bisect bad HEAD          # current commit is bad
git bisect good v2.3.1       # this release was good
git bisect run bash tests/test-price.sh
```

Git runs six iterations (2^6 = 64 > 60) and reports:

```text
3f9a21c is the first bad commit
commit 3f9a21c
Author: dev <dev@brewbase.internal>
Date:   Mon Nov 10 11:34:02 2026 +0530

    refactor: replace integer division with float in pricing helper

:100755 100755 a1b2c3d e4f5a6b M worker/pricing_helper.py
```

The diff shows that integer division `price // 100` was replaced with `float(price) / 100`, which produces a floating-point result that rounds differently in the downstream formatter. The fix is a one-line change. Because `main` is shared, the engineer runs `git bisect reset` and then `git revert 3f9a21c` to push a fix commit.

### Example 3: The committed API token

A junior developer adds a configuration file for a staging deployment, forgets to add it to `.gitignore`, and pushes to the shared `main` branch:

```bash
git add config/deploy.env     # contains BREWBASE_STAGING_TOKEN=sk_staging_7a9f...
git commit -m "chore: add staging deploy config"
git push origin main
```

Ten minutes later a teammate spots it in a code review. The developer's first instinct is to delete the file in a new commit. That does not help: the token is still in the previous commit.

**Correct response in order:**

1. **Rotate immediately.** Log in to the Brewbase API portal and revoke `sk_staging_7a9f...`. Issue a new token. Update the CI secret store with the new value. Check the staging access log for requests using the old token in the last ten minutes.

2. **Confirm scope.** This was a staging token on a private internal repository; risk is lower than a production token on a public repository, but the procedure is the same.

3. **Rewrite history in a fresh mirror clone.** On a machine with git-filter-repo installed:

```bash
git clone --mirror git@internal:brewbase/ops.git brewbase-ops-clean.git
cd brewbase-ops-clean.git
git filter-repo --invert-paths --path config/deploy.env
```

4. **Force-push the cleaned history** (the `--force-with-lease` guard does not apply here because all refs are rewritten):

```bash
git remote add origin git@internal:brewbase/ops.git
git push --force origin 'refs/heads/*' 'refs/tags/*'
```

5. **Coordinate.** Everyone on the team deletes their local clone and re-clones. Any open pull requests based on the old history must be recreated. CI caches are flushed.

6. **Post an incident note** stating that the token was rotated, when it was rotated, the access log was checked, and history was rewritten.

## 7. Technical demonstration

The examples below run on `ubu1` (Ubuntu 24.04) or Git Bash on Windows. Create a scratch repository to follow along:

```bash
mkdir -p ~/c09-demo/brewbase-ops && cd ~/c09-demo/brewbase-ops
git init
git config user.email "demo@brewbase.internal" && git config user.name "Demo"

# Create five commits
for i in 1 2 3 4 5; do
  echo "line $i" >> log.txt
  git add log.txt
  git commit -m "chore: add line $i to log"
done
git log --oneline
```

Expected output (your commit IDs will differ):

```text
d5e6f7a (HEAD -> main) chore: add line 5 to log
c4b3a21 chore: add line 4 to log
b2f1e09 chore: add line 3 to log
9a8c7b6 chore: add line 2 to log
1f2d3e4 chore: add line 1 to log
```

### 7.1 Soft, mixed and hard reset

```bash
# See what each mode does to HEAD, index and working tree

# --- soft: branch moves, index keeps the undone changes staged ---
git reset --soft HEAD~2
git status   # Changes to be committed: log.txt
git log --oneline -3  # only 3 commits remain; lines 4 and 5 are staged

git reset --hard HEAD~0   # restore (HEAD~0 is a no-op move; use to tidy index)
# Actually: stage the pending changes back and recommit for the demo
git commit -m "chore: re-add lines 4 and 5"

# --- mixed: branch moves, changes become unstaged ---
git reset --mixed HEAD~1
git status   # Changes not staged for commit: log.txt
git add log.txt && git commit -m "chore: re-add line 5 (mixed)"

# --- hard: branch moves, working tree is reset, edits LOST ---
echo "debug line" >> log.txt    # an uncommitted change
git status   # modified: log.txt
git reset --hard HEAD
git status   # clean; "debug line" is gone
```

### 7.2 Revert on a shared branch

```bash
# Introduce a bad commit
echo "BROKEN" >> log.txt
git add log.txt && git commit -m "bug: corrupt the log"

# Revert it safely (no rewriting)
git revert HEAD --no-edit

git log --oneline -3
# Output (IDs will differ):
# 8e9f0a1 (HEAD -> main) Revert "bug: corrupt the log"
# 7d8e9f0 bug: corrupt the log
# 6c7d8e9 chore: re-add line 5 (mixed)

git show HEAD   # shows the revert commit removing the BROKEN line
```

### 7.3 Reflog recovery after a hard reset

```bash
# Make two valuable commits
echo "feature A" >> features.txt && git add features.txt && git commit -m "feat: feature A"
echo "feature B" >> features.txt && git add features.txt && git commit -m "feat: feature B"

# Accidentally hard-reset past them
git reset --hard HEAD~2

git log --oneline -3   # feature A and B are gone from the log

# Recover using the reflog
git reflog | head -5
# Output:
# 1a2b3c4 HEAD@{0}: reset: moving to HEAD~2
# 5d6e7f8 HEAD@{1}: commit: feat: feature B
# 9a0b1c2 HEAD@{2}: commit: feat: feature A
# ...

git branch rescue HEAD@{2}   # name the last commit before the reset
git log rescue --oneline -3  # confirm feature A and B are there
git merge rescue             # fast-forward: main recovers both commits
git branch -d rescue
```

### 7.4 Bisect run to find a bug

```bash
# Create a repository with 10 commits; inject a bug at commit 6
mkdir -p ~/c09-demo/bisect-demo && cd ~/c09-demo/bisect-demo
git init && git config user.email "demo@brewbase.internal" && git config user.name "Demo"

for i in $(seq 1 10); do
  echo $i > value.txt
  git add value.txt
  git commit -m "chore: set value to $i"
done

# Inject a bug: commit 6 had value 6 but the test expects value <= 5
# In this demo the bug is already in history (we set value=6 at commit 6)

# Write the test script OUTSIDE the repository
cat > ~/test-value.sh << 'EOF'
#!/usr/bin/env bash
val=$(cat value.txt)
[ "$val" -le 5 ] && exit 0 || exit 1
EOF
chmod +x ~/test-value.sh

git bisect start
git bisect bad HEAD          # commit 10 is bad (value=10)
git bisect good HEAD~9       # commit 1 is good (value=1)
git bisect run bash ~/test-value.sh
```

Expected output (abbreviated, IDs will differ):

```text
running 'bash' '~/test-value.sh'
Bisecting: 4 revisions left to test after this (roughly 2 steps)
...
<commit-id-of-commit-6> is the first bad commit
commit <id>
    chore: set value to 6
bisect run success
```

```bash
git bisect reset   # return to main
```

### 7.5 filter-repo removing a file from history

```bash
mkdir -p ~/c09-demo/filter-demo && cd ~/c09-demo/filter-demo
git init && git config user.email "demo@brewbase.internal" && git config user.name "Demo"
echo "normal content" > readme.txt && git add readme.txt && git commit -m "init"
echo "SECRET_KEY=abc123" > fake-secret.env && git add fake-secret.env && git commit -m "oops: add secret"
echo "removed reference" >> readme.txt && git add readme.txt && git commit -m "chore: update readme"

git log --all --full-history -- fake-secret.env
# Shows 1 commit: "oops: add secret"

# filter-repo requires a fresh clone; simulate by cloning locally
cd ~ && git clone --mirror ~/c09-demo/filter-demo filter-demo-mirror.git
cd ~/filter-demo-mirror.git
git filter-repo --invert-paths --path fake-secret.env

git log --all --full-history -- fake-secret.env
# Empty: the file has been removed from all history
```

## 8. Hands-on lab

**Lab:** C09-LAB11 "A bad day in the repository"
**Reference:** `../labs/LAB11_A_Bad_Day_In_The_Repository/README.md`

A setup script produces four problems in a copy of `brewbase-ops`:

1. A `git reset --hard` that "lost" two days of local commits to the monitoring scripts.
2. A feature branch (`feature/bulk-orders`) that was deleted without being merged or pushed.
3. A regression somewhere in the last 40 commits: the provided test `files/test-price.sh` exits 1 on the affected commits and 0 on the good ones.
4. A fake API token committed and pushed to the shared bare repository (`config/deploy.env`).

Starting from "something is wrong", you recover all lost commits and the feature branch from the reflog, find the regression with `git bisect run`, revert it, and remove the token from history with `git filter-repo`. The rule is: **lose nothing**.

**Environment:** local (ubu1 or Git Bash), free, 60-90 minutes.
**Validation:** `bash check.sh` from the lab directory.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `git reflog` is empty or the commit is not there | `git gc` has run, or the entry is older than 90 days (default `gc.reflogExpire`) | Try `git fsck --lost-found` to list dangling commits; check `git cat-file -p <id>` if you have a suspected ID from a CI log |
| `git revert` ends in a conflict | Later commits changed the same lines the reverted commit touched | Resolve as a normal merge conflict: edit the conflicting files, `git add`, then `git revert --continue`; or abort with `git revert --abort` |
| `git bisect run` reports the wrong commit | The test is flaky (fails non-deterministically) | Run the test manually several times on a suspected commit; redesign the test to be deterministic before trusting bisect |
| `git reset --hard` lost uncommitted work | No commit, no staged copy, no reflog entry for unstaged edits | Cannot recover; `git restore` and `git reset --hard` overwrite working-tree files permanently. Next time: `git stash -u` before any reset |
| `git filter-repo` refuses with "not a fresh clone" | The clone has local history in its reflog (more than one entry) | Run `git clone --mirror` to get a truly fresh mirror clone, then run filter-repo there |
| Reverting a revert does not bring the feature back | The original feature commits are already in history; Git sees them as merged | Revert the revert commit itself: `git revert <revert-commit-id>`, then merge any additional fix commits on top |
| `git revert -m 1` ends with "error: mainline was specified but commit is not a merge" | You gave the wrong commit ID, or the commit is not a merge | Run `git log --oneline --merges` to find the actual merge commit and confirm its ID |

## 10. Best practices

- **Run `git status` before any `git reset --hard`**, and run `git log --oneline origin/main..HEAD` before resetting to `origin/main`. If either shows unrecorded work, stash or commit it first.
- **Name lost commits immediately.** `git branch rescue/main HEAD@{1}` creates a permanent pointer. A named branch never expires with garbage collection; a bare reflog entry does.
- **Never push `--force` without `--force-with-lease`.** The lease fails the push if someone else pushed between your last fetch and your push, protecting their work.
- **Never force-push `main`.** If `main` needs a history rewrite (for a leaked secret), coordinate with the whole team, announce a maintenance window, and have everyone re-clone.
- **Rotate before you rewrite.** A revoked credential is useless regardless of how many copies of history exist. A history rewrite without rotation is security theatre.
- **Keep bisect test scripts outside the repository** (or untracked). `git bisect` checks out old commits; a tracked test script would revert to its old version at each step, potentially breaking the test.
- **Revert on shared branches; reset on private ones.** Adding a commit that cancels the bad one is always safe on shared history. Resetting rewrites what others have; it creates diverging histories and forces everyone to reconcile.
- **Always run `git clean -n` before `git clean -fd`.** The dry run shows exactly what will be deleted; untracked notes files or local `.env` files are easy to lose by accident.

## 11. Knowledge check

**1.** Which command discards uncommitted edits to `app.py` without touching the index?

a) `git reset HEAD app.py`
b) `git restore --staged app.py`
c) `git restore app.py`
d) `git revert HEAD`

*Answer: c*

---

**2.** You committed a bug fix to your local `feature/x` branch (not yet pushed). What is the safest way to remove it and re-do it correctly?

a) `git revert HEAD` then commit again
b) `git reset --soft HEAD~1` then fix and re-commit
c) `git push --force origin feature/x`
d) Delete the branch and re-create it

*Answer: b*

---

**3.** After an accidental `git reset --hard HEAD~3`, which command helps you recover the three commits?

a) `git log --all`
b) `git reflog`
c) `git fsck --lost-found`
d) `git stash list`

*Answer: b*

---

**4.** `git bisect run bash test.sh` treats a commit as "skip" when the script exits with:

a) 0
b) 1
c) 125
d) 128

*Answer: c*

---

**5.** A merge commit M has two parents. `git revert -m 1 M` undoes changes relative to:

a) The first commit in the repository
b) Parent 1 (the branch you were on when you merged)
c) Parent 2 (the branch you merged in)
d) The merge base

*Answer: b*

---

**6.** `git reset --soft TARGET` moves the branch pointer but:

a) Also resets the index to TARGET
b) Also resets both index and working tree to TARGET
c) Leaves the index unchanged (staged changes remain staged)
d) Deletes uncommitted files

*Answer: c*

---

**7.** What must you do FIRST when a secret has been committed and pushed?

a) Run git filter-repo to rewrite history
b) Delete the file in a new commit
c) Rotate (revoke and replace) the secret
d) Force-push to remove the commit

*Answer: c*

---

**8.** The reflog entry `main@{yesterday}` refers to:

a) The parent of the current main commit
b) Where main pointed one move ago
c) Where main pointed approximately 24 hours ago
d) The merge base between main and HEAD

*Answer: c*

## 12. Practical assignment

**Task: Write a diagnosis and recovery runbook**

An init script (`files/runbook-init.sh`, provided separately) creates a repository with three problems injected without telling you what they are. Without looking at the solution, work through the following steps:

**Part 1 - Diagnosis (read-only commands only)**

Use only `git status`, `git log`, `git reflog`, `git diff`, `git branch -a`, `git stash list`, and `git show` to discover what has gone wrong. Write a short paragraph for each problem describing:
- What you observed (the command and its output)
- Your diagnosis (what Git operation caused it)

**Part 2 - Recovery**

Apply the minimum safe command to fix each problem. Record every command you run. After recovery the working tree must be clean, all commits must be reachable from `main` or a named branch, and there must be no conflict markers in any file.

**Acceptance criteria (all must pass):**

| Criterion | Check |
|---|---|
| Working tree is clean after recovery | `git status` shows "nothing to commit" |
| All three original commits are reachable | `git log --all --oneline` includes them |
| No conflict markers remain in any file | `git grep -n "<<<<<<" .` returns nothing |
| Written diagnosis names the commands used | Reviewed manually |
| No force-push to `main` was used | `git log --all --oneline` has no "extra" history from a force |

## 13. Lesson summary

Git keeps your work in three places - the working tree, the index and the repository - and each undo command targets one or more of them. `git restore` changes files in the working tree or the index but never touches commits. `git commit --amend` replaces the last commit with a new one; use it only before sharing. `git reset` moves the current branch pointer to another commit: `--soft` leaves the undone changes staged, `--mixed` (the default) leaves them unstaged, and `--hard` discards them from both the index and the working tree. For shared history, the only safe tool is `git revert`, which adds a new commit that applies the inverse of an old one; for a merge commit add `-m 1` to name the mainline parent.

The reflog is Git's local diary of every move of HEAD and of each branch, written in `HEAD@{n}` syntax where n counts moves, not commits. It expires after 90 days (30 days for unreachable commits), is not pushed, and is empty on a fresh clone. The first thing to do with a lost commit is name it (`git branch rescue HEAD@{n}`) so it cannot expire. `git clean` removes untracked files and directories; always run `-n` first.

`git bisect` performs a binary search over history: you name one bad commit and one good commit, and each good/bad answer halves the remaining range. With `git bisect run`, a script automates the whole search; the script must exit 0 for good, 1 for bad and 125 for skip. Keep the script outside the repository because bisect checks out old commits. When a secret is committed and pushed, the correct first step is always rotation: revoke the old credential and issue a new one. Only after rotation does it make sense to rewrite history with `git filter-repo`. Rotation protects against every existing copy of history; rewriting protects future readers of the repository. Neither alone is sufficient.

## 14. Further learning

- **Pro Git, chapter 7 "Git Tools"** - Reset Demystified and Advanced Merging sections give the definitive explanation of the three trees and how `reset`, `revert` and `restore` interact with them: https://git-scm.com/book/en/v2/Git-Tools-Reset-Demystified
- **git-flight-rules** (k88hudson) - a battle-tested community collection of "I did X, now what?" recipes for every Git emergency, written as an FAQ: https://github.com/k88hudson/git-flight-rules
- **git filter-repo documentation** - the tool's own detailed documentation covering all rewrite modes, the `--replace-text` and `--invert-paths` options, and the interaction with hosting platforms: https://github.com/newren/git-filter-repo
- **GitHub push protection docs** - explains how GitHub's built-in secret scanning intercepts pushes containing known credential formats before they land, covering setup, bypass, and audit log: https://docs.github.com/en/code-security/secret-scanning/push-protection-for-repositories
