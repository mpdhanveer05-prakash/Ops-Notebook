---
id: C09-L05
course: C09
module: C09-M2
title: Resolving merge conflicts
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C09-L04]
environment: local
cost: "Free"
tools: ["Git 2.4x", "VS Code or any editor with a merge view", "nano"]
diagrams: []
labs: [C09-LAB05]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Resolving merge conflicts

## 1. Lesson introduction

A merge conflict is not a Git failure. It is Git telling you that two branches changed the same part of the same file and that the correct answer requires a human decision. Teams that understand conflict markers resolve them in minutes; teams that do not create "fixed conflicts" commits where all changes from one branch are silently discarded.

In the Brewbase repository, two engineers worked on the same week: Asha added request-timeout handling to `orders-api/config.yml`, and Ben changed the same section to increase connection pool size. Neither change is wrong; both are needed. When they merge, Git marks both changes in the file and waits for a resolution that keeps both.

This lesson covers every common conflict type, three resolution methods, how to verify the result before committing, and how to diagnose a repository left mid-merge.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Create branches and perform fast-forward and three-way merges | [C09-L04](L04_Branches_And_Merging.md) |
| Read `git status`, `git log --graph`, and `git diff` | [C09-L02](L02_The_Everyday_Loop_Status_Add_Commit_Log.md) |

**Self-check:** What does `git merge --no-ff feature` do differently from `git merge feature`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** why conflicts occur and read all three sections of a conflict marker.
2. **Configure** `merge.conflictStyle zdiff3` and explain what the ancestor section adds.
3. **Resolve** text, delete/modify and binary conflicts correctly.
4. **Abort** a merge safely and restart it, and verify the result with tests before committing.
5. **Diagnose** a repository left mid-merge or with committed conflict markers.

## 4. Conceptual explanation

### 4.1 Why conflicts occur

A conflict arises when both branches contain a commit that changes **the same lines** of the same file, or when one branch deletes a file the other branch modifies, or when both branches rename the same file differently. Git cannot decide which version is right. It pauses the merge, marks the contested regions, and waits.

Three common causes:

| Type | Example | Git's report |
|---|---|---|
| Same lines edited | Asha changes port 5432 to 5433; Ben changes it to 5434 | Conflict markers in the file |
| Delete vs modify | Asha deletes `legacy.conf`; Ben adds a line to it | `CONFLICT (modify/delete): legacy.conf deleted in HEAD` |
| Rename vs rename | Both branches rename `app.conf` to different names | `CONFLICT (rename/rename)` |

### 4.2 Reading conflict markers

When Git marks a text conflict it inserts three sections into the file:

```text
<<<<<<< HEAD
listen_port: 5433
=======
listen_port: 5434
>>>>>>> feature/connection-pool
```

- `<<<<<<< HEAD` to `=======`: the version on the branch you are merging **into** (your current branch).
- `=======` to `>>>>>>> feature/connection-pool`: the version being merged in.

With `merge.conflictStyle zdiff3` (Git 2.35+) a third section appears between `||||||| merged common ancestors` and `=======` showing the **common ancestor** — the version before either branch changed it. This is almost always helpful: you can see what both sides changed *from*, not just what they changed *to*.

```bash
git config --global merge.conflictStyle zdiff3
```

### 4.3 Resolution methods

**Method 1: edit by hand.** Open the file, delete the markers and both competing lines, and write the correct version that satisfies both intentions. This is the most flexible method and the one you will use most.

**Method 2: take one side entirely.** When one whole file should come from one branch:

```bash
git checkout --ours   -- config/legacy.conf   # keep HEAD's version
git checkout --theirs -- config/legacy.conf   # keep the incoming version
git add config/legacy.conf
```

**Method 3: `git mergetool`.** Opens a three-pane editor. Configure VS Code:

```bash
git config --global merge.tool vscode
git config --global mergetool.vscode.cmd 'code --wait $MERGED'
```

Then `git mergetool` opens each conflicted file. Save and close to mark it resolved.

### 4.4 Aborting and restarting

```bash
git merge --abort        # abandon the merge completely; working tree returns to pre-merge state
git merge --continue     # after resolving all conflicts and staging them
```

`git merge --abort` is always safe while a merge is in progress (while `.git/MERGE_HEAD` exists). After an abort, run `git status` to confirm you are back to a clean state.

### 4.5 rerere: auto-reuse of conflict resolutions

```bash
git config --global rerere.enabled true
```

With `rerere` enabled, Git records how you resolve each conflict. When the exact same conflict appears again (common in long-running feature branches rebased repeatedly), Git applies your previous resolution automatically and you only need to verify it.

### Key terms

| Term | Meaning |
|---|---|
| Conflict marker | The `<<<<<<<`, `=======`, `>>>>>>>` delimiters Git inserts to mark contested regions |
| `zdiff3` | Conflict style that adds the common ancestor section between the two changed versions |
| `git merge --abort` | Abandons an in-progress merge; requires `.git/MERGE_HEAD` to exist |
| `git mergetool` | Opens a configured editor on each conflicted file |
| `rerere` | Reuse Recorded Resolution; automatically re-applies previous conflict resolutions |

## 5. Architecture and working principles

### 5.1 Three-way merge and conflict detection

Git finds the **merge base**: the common ancestor commit of the two branch tips. It then computes two diffs — base-to-ours and base-to-theirs — and applies both. Where the diffs touch different lines or one side is unchanged, the result is automatic. Where both diffs modify the same lines, Git cannot choose and marks a conflict.

```text
         A──B──C   (main, HEAD)
        /        \
 base──X           ?  ← conflict if both sides changed same lines
        \        /
         D──E──F   (feature)
```

The merge base X is the last shared commit. `git merge-base main feature` prints its hash. The three-way merge algorithm computes `diff(X, C)` and `diff(X, F)`, applies both to X, and reports conflicts where the diffs overlap.

### 5.2 Repository state mid-merge

While a merge is in progress, Git sets two files:

- `.git/MERGE_HEAD` — the commit being merged in
- `.git/MERGE_MSG` — the prepared merge commit message

`git status` shows `You have unmerged paths`. The commands that work during a merge are `git add` (to stage a resolved file), `git merge --continue` (to commit) and `git merge --abort` (to cancel). Most other commands that change HEAD refuse to run.

## 6. Real-world engineering examples

**The two-hour debug that was a conflict leftover.** A junior engineer merged a feature branch but was confused by the markers and committed the file *with markers still in it*. The YAML config file was syntactically broken, the application silently swallowed the parse error and started with default values, and a monitoring alert for the wrong port woke the on-call engineer two hours later. The fix: a CI step that runs `git diff HEAD | grep -P '^[+].*(<{7}|={7}|>{7})'` fails the build if conflict markers are committed.

**The delete/modify surprise.** In a ten-person DevOps team, one branch deleted a deprecated environment file while another branch added a new key to it. Git flagged `CONFLICT (modify/delete)`. The engineer ran `git status`, saw the message, used `git checkout --theirs` to keep the deletion, confirmed the new key was migrated elsewhere, and committed. Total time: eight minutes. Without knowing the command, the same engineer had spent forty minutes in a previous incident trying to "un-delete" the file from the wrong branch.

## 7. Technical demonstration

### 7.1 Create a conflict

```bash
mkdir -p ~/c09-conflict && cd ~/c09-conflict
git init -b main
echo 'listen_port: 5432' > config.yml
git add config.yml && git commit -m "Initial config"
git switch -c feature/pool
sed -i 's/5432/5434/' config.yml
git add config.yml && git commit -m "feat: increase pool port"
git switch main
sed -i 's/5432/5433/' config.yml
git add config.yml && git commit -m "fix: use correct port for staging"
git merge feature/pool
```

```text
Auto-merging config.yml
CONFLICT (content): Merge conflict in config.yml
Automatic merge failed; fix conflicts and then commit the result.
```

### 7.2 Read the markers

```bash
cat config.yml
```

```text
<<<<<<< HEAD
listen_port: 5433
||||||| 673a1f2
listen_port: 5432
=======
listen_port: 5434
>>>>>>> feature/pool
```

The ancestor section (`||||||| ...`) confirms both sides changed from `5432`. The correct resolution keeps `5434` (the pool change) and updates the staging variable separately — in this demonstration, pick `5434`:

```bash
echo 'listen_port: 5434' > config.yml
git add config.yml
git status
git merge --continue
```

```text
On branch main
All conflicts fixed but you are still merging.
  (use "git merge --continue" to continue)
[main abc1234] Merge branch 'feature/pool'
```

### 7.3 Delete/modify conflict

```bash
git switch -c feature/rm-legacy
git rm legacy.conf && git commit -m "remove legacy config"
git switch main
echo "new_key: value" >> legacy.conf
git add legacy.conf && git commit -m "add new_key"
git merge feature/rm-legacy
```

```text
CONFLICT (modify/delete): legacy.conf deleted in feature/rm-legacy
  and modified in HEAD. Version HEAD of legacy.conf left in tree.
```

```bash
git status        # shows "deleted by them: legacy.conf"
git rm legacy.conf   # accept the deletion
git merge --continue
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_The_Half_Finished_Merge/README.md`](../labs/LAB05_The_Half_Finished_Merge/README.md).

- **Scenario:** A setup script creates a repository where a teammate left a merge half-finished — two files conflicted, one file committed with markers still in it, and a delete/modify conflict.
- **Environment:** local; free; 45-60 minutes.
- **You will:** identify the broken state from `git status`, fix or redo the merge correctly, remove committed markers, and ensure the tests pass.
- **Validation:** `bash check.sh` confirms no conflict markers remain and the graph shows one correct merge.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `error: You have not concluded your merge` | Tried to commit or switch without resolving conflicts | Resolve all conflicts, `git add` them, then `git merge --continue` |
| Conflict markers committed | Editor saved before markers were removed | Add a CI check; `git grep -n '<<<<<<<'` before committing |
| `--abort` says "No merge in progress" | `.git/MERGE_HEAD` does not exist; merge was already committed | Use `git revert -m 1 <merge-commit>` to undo it safely (C09-L11) |
| `git mergetool` opens wrong editor | `merge.tool` or the tool's `cmd` misconfigured | `git config --list \| grep mergetool` to inspect; test with `git mergetool --tool-help` |
| Delete/modify: wrong side kept | `git checkout --ours/--theirs` applied to wrong side | Understand ours=HEAD, theirs=incoming; check with `git log --oneline HEAD..MERGE_HEAD` |

## 10. Best practices

- **Configure `merge.conflictStyle zdiff3`** globally before you encounter your first conflict.
- **Never commit without verifying**: run the tests or at least `git grep '<<<<<<<'` after resolving.
- **Prefer small, frequent merges.** Conflicts grow with the size and age of branches.
- **Use formatters.** Auto-formatters on save eliminate whitespace-only conflicts entirely.
- **Document complex resolutions.** When a conflict required a non-obvious choice, write why in the merge commit message body.

## 11. Knowledge check

1. **(Multiple choice)** What does the section between `||||||| merged common ancestors` and `=======` show?
   a) The version on the branch you are merging into. b) The common ancestor version. *c) The version being merged in. d) The final resolved version.
   - Correct: **b**

2. **(Multiple choice)** A merge is in progress. Which command safely returns the working tree to the pre-merge state?
   a) `git reset --hard HEAD` b) `git checkout .` *c) `git merge --abort` d) `git revert MERGE_HEAD`
   - Correct: **c**

3. **(Multiple choice)** `git checkout --theirs -- app.conf` during a merge sets `app.conf` to:
   a) The common ancestor version. b) The current-branch (HEAD) version. *c) The incoming-branch version. d) The last committed version on HEAD.
   - Correct: **c**

4. **(Multiple choice)** Which setting makes `git mergetool` remember and auto-replay a resolution the next time the same conflict appears?
   a) `merge.conflictStyle zdiff3` *b) `rerere.enabled true` c) `merge.tool vscode` d) `core.autocrlf input`
   - Correct: **b**

5. **(Multiple choice)** A `CONFLICT (modify/delete)` message means:
   a) Both branches deleted the file. *b) One branch modified the file; the other deleted it. c) The file contains binary content. d) Both branches renamed the file.
   - Correct: **b**

6. **(Scenario)** After `git merge`, `git status` lists five conflicted files. You resolve four, run `git add` on those four, and type `git merge --continue`. What happens?
   a) The merge commits with the fifth file unresolved. *b) Git refuses and shows the fifth file still conflicted. c) Git automatically accepts HEAD's version for the fifth file. d) Git aborts the merge.
   - Correct: **b**

7. **(Practical)** Write the two commands to configure VS Code as your merge tool.
   - `git config --global merge.tool vscode` and `git config --global mergetool.vscode.cmd 'code --wait $MERGED'`

8. **(Scenario)** A CI build fails with `grep: conflict markers found in app/config.yml`. The engineer says the merge is complete. What happened and how is it found locally?
   - Conflict markers were committed into the file. Run `git grep '<<<<<<<'` or `git diff HEAD~1..HEAD | grep '^+<<<<<<<'` to locate them.

Answers with explanations: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 12. Practical assignment

**Repair the Brewbase merge.** A provided script creates a brewbase-ops repository with two branches (`feature/timeout` and `feature/pool`) both merged into main, leaving three problems:

1. `config/orders-api.yml` has two unresolved conflict markers committed.
2. `scripts/health.sh` has the wrong side chosen (--ours was used but the incoming fix was correct).
3. A `delete/modify` conflict on `config/legacy.conf` was resolved by keeping the file when it should have been deleted.

Fix all three problems without rewriting shared history. For problem 1, use `git revert` on the bad merge commit and redo it correctly.

Hints: [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Solution: [`../exercises/L05_solution.md`](../exercises/L05_solution.md)

## 13. Lesson summary

- Conflicts occur when both branches change the same lines, one deletes what the other modifies, or both rename a file differently.
- Conflict markers show three sections with `zdiff3`: HEAD, ancestor, and incoming. The ancestor section is essential for understanding what both sides changed.
- Resolve by editing and removing markers, using `--ours`/`--theirs` for whole files, or with a configured merge tool.
- Always verify: run tests and check for markers before `git merge --continue`.
- `git merge --abort` is safe at any point while `.git/MERGE_HEAD` exists.
- `rerere.enabled true` auto-replays resolutions for recurring conflicts.

## 14. Further learning

Optional. This lesson is complete without these.

- [Pro Git chapter 3.2](https://git-scm.com/book/en/v2/Git-Branching-Basic-Branching-and-Merging): detailed merge conflict walkthrough.
- [Atlassian: resolving merge conflicts](https://www.atlassian.com/git/tutorials/using-branches/merge-conflicts): visual guide to the conflict lifecycle.
- [Git documentation: rerere](https://git-scm.com/docs/git-rerere): full reference for reuse-recorded-resolution.
