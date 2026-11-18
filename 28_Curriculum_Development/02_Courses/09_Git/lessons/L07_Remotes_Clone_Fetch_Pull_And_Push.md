---
id: C09-L07
course: C09
module: C09-M3
title: Remotes - clone, fetch, pull and push
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C09-L06, C02-L19]
environment: local-vm
cost: "Free"
tools: ["Git 2.4x on host and ubu1", "SSH key pair from C02-L19"]
diagrams: [C09-D07]
labs: [C09-LAB07]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Remotes - clone, fetch, pull and push

## 1. Lesson introduction

Up to this point every Git operation has been local: a repository on your machine, with nobody else able to see or contribute to it. Sharing work means adding a **remote**: a copy of the repository on another machine. This lesson uses a bare repository on `ubu1` as that remote, the same machine from C02, accessed over SSH.

The Brewbase operations team needs two engineers — Asha on her laptop, Ravi on his — to share the `brewbase-ops` repository. They set up a bare repository on `ubu1`, each clone it, make changes, push and deal with the moment one push is rejected because the other engineer pushed first.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use branches, merge, rebase | [C09-L06](L06_Rebasing_Cherry_Picking_And_Clean_History.md) |
| Generate an SSH key and log in with it | [C02-L19](../../02_Linux_Administration/lessons/L19_SSH_Key_Management.md) |

**Self-check:** What is the difference between a bare repository and a normal one?

## 3. Learning objectives

After this lesson you will be able to:

1. **Create** a bare repository on a Linux server and clone it over SSH.
2. **Explain** remote-tracking branches and the difference between fetch, pull and push.
3. **Set and change** upstream branches and remote URLs.
4. **Diagnose** rejected pushes, missing upstreams and authentication failures.

## 4. Conceptual explanation

### 4.1 Bare repositories

A regular repository has a working tree (the files you edit) and a hidden `.git` directory (the history). A **bare repository** has only the history directory, with no working tree. It is used as a shared server: nobody edits files directly in it; everyone clones it and pushes to it.

```bash
git init --bare /srv/git/brewbase-ops.git
```

The `.git` extension is a convention, not a requirement. On ubu1, the directory is typically owned by a `git` user or by the engineers' user accounts.

### 4.2 Remotes and remote-tracking branches

When you clone a repository, Git records the source URL as the remote named **`origin`** (a convention, not a rule). It also creates **remote-tracking branches** such as `origin/main`: read-only copies in your local repository that reflect the state of `main` on `origin` the last time you communicated with it.

```bash
git remote -v               # list remotes with their URLs
git branch -vv              # local branches with their upstream tracking
git remote show origin      # detailed status including out-of-date branches
```

### 4.3 Fetch, pull and push

| Command | What it does | Rewrites working tree? |
|---|---|---|
| `git fetch` | Downloads new commits and updates remote-tracking branches | No |
| `git pull` | `git fetch` then `git merge` (or rebase if configured) | Yes |
| `git push` | Uploads local commits to the remote | On remote only |

**Prefer `git fetch` then deliberate `git merge` or `git rebase`** over `git pull`, especially in scripts and automation. `git pull` combines two operations and surprises come from the merge/rebase step.

### 4.4 Non-fast-forward rejections

A push is rejected when the remote has commits you have not integrated:

```text
! [rejected]  main -> main (non-fast-forward)
```

The fix: `git fetch origin`, then either `git merge origin/main` or `git rebase origin/main`, then push again.

### 4.5 Authentication

**SSH:** use the key pair from C02-L19. Add the public key to `~/.ssh/authorized_keys` on `ubu1`. Clone with `ssh://user@ubu1/srv/git/brewbase-ops.git` or `user@ubu1:/srv/git/brewbase-ops.git`.

**HTTPS:** the credential helper (Git Credential Manager on Windows, `osxkeychain` on macOS) stores tokens. Personal access tokens (PATs) from GitHub/GitLab/Bitbucket replace passwords (C09-L08).

### Key terms

| Term | Meaning |
|---|---|
| Bare repository | A repository with no working tree, used as a shared server |
| Remote | A named reference to another repository with a URL |
| `origin` | The conventional name for the remote a repository was cloned from |
| Remote-tracking branch | A local read-only copy of a remote branch (`origin/main`) |
| Upstream | The remote branch a local branch is configured to track |
| Non-fast-forward | A push rejection when the remote has commits not in the local history |

## 5. Architecture and working principles

### 5.1 Local branches, remote-tracking branches and the remote

```mermaid
%% C09-D07 Local branches, remote-tracking branches and the remote
flowchart LR
    subgraph ubu1["ubu1 (bare repository)"]
        R_main["refs/heads/main\n(server's main)"]
    end
    subgraph asha["Asha's clone"]
        L_main["main\n(local branch)"]
        RT_main["origin/main\n(remote-tracking)"]
    end
    ubu1 -->|"git fetch"| RT_main
    RT_main -->|"git merge / rebase"| L_main
    L_main -->|"git push"| ubu1
```

*Figure C09-D07: Asha's clone has two kinds of branch reference. `origin/main` is updated only by `fetch` or `pull`. Her local `main` moves only by merge, rebase or commit. `push` moves the server's `main` and her `origin/main` together.*

After `git fetch`, `origin/main` moves to the latest server commit. Asha's `main` does not move until she merges or rebases. This separation lets her inspect what changed before integrating.

## 6. Real-world engineering examples

**The rejected push.** Ravi was halfway through a cron job fix when Asha pushed a monitoring script. His push was rejected. Without knowing why, he tried `git pull` (which merged) and pushed. The merge commit appeared in the repository history with the message "Merge branch 'main' of ssh://ubu1/srv/git/brewbase-ops". The team updated their workflow: always `git fetch` first, check `git log origin/main..main` to see what you have that the server does not, then `git rebase origin/main` to linearise before pushing.

**The wrong URL.** A new team member copied a HTTPS URL from a wiki page but the server only spoke SSH. Every `git push` failed with `could not read Username`. `git remote set-url origin ssh://asha@ubu1/srv/git/brewbase-ops.git` fixed it in one command.

## 7. Technical demonstration

### 7.1 Create a bare repository on ubu1

```bash
# on ubu1
sudo mkdir -p /srv/git
sudo git init --bare /srv/git/brewbase-ops.git
sudo chown -R "$USER":"$USER" /srv/git/brewbase-ops.git
```

### 7.2 Clone, push and fetch as two developers

```bash
# on host (as "asha")
git clone ssh://asha@ubu1/srv/git/brewbase-ops.git ~/asha-clone
cd ~/asha-clone
echo "# Brewbase ops" > README.md
git add README.md && git commit -m "docs: initial README"
git push -u origin main   # -u sets the upstream tracking

# on host (as "ravi" — a second directory)
git clone ssh://ravi@ubu1/srv/git/brewbase-ops.git ~/ravi-clone
cd ~/ravi-clone
echo "port: 5432" >> config.yml
git add . && git commit -m "feat: add db port config"
git push origin main
```

### 7.3 Rejected push and recovery

```bash
# asha makes another commit while ravi is working
cd ~/asha-clone
echo "log_level: info" >> config.yml
git add . && git commit -m "feat: add log level"
git push origin main    # succeeds

# ravi tries to push his own commit
cd ~/ravi-clone
git push origin main
# ! [rejected] main -> main (non-fast-forward)

# fix: fetch, rebase, push
git fetch origin
git rebase origin/main
git push origin main    # succeeds now
```

### 7.4 Inspect remote state

```bash
git remote -v
git branch -vv
git log --oneline origin/main..main    # commits on local main not yet on remote
git log --oneline main..origin/main    # commits on remote not yet local
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_Two_Developers_One_Server_One_Broken_Clone/README.md`](../labs/LAB07_Two_Developers_One_Server_One_Broken_Clone/README.md).

- **Scenario:** Create a bare repository on ubu1, two clones, push competing changes, then diagnose a clone with a wrong URL, a deleted upstream branch and a diverged main.
- **Environment:** local-vm; free; 50–70 minutes.
- **Validation:** checker confirms both developers' commits are on the server's main and the clone tracks it over SSH.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Permission denied (publickey)` | SSH key not in `authorized_keys` or wrong user | `ssh-copy-id user@ubu1`; check `~/.ssh/authorized_keys` |
| `repository not found` | Wrong path in URL or permissions on the bare repo directory | Check `ls -la /srv/git/`; fix permissions with `chown` |
| `rejected: non-fast-forward` | Remote has commits not in local history | `git fetch`, then `git rebase origin/main`, then push |
| `no tracking information` | Branch has no upstream set | `git push -u origin main` or `git branch --set-upstream-to=origin/main` |
| `git pull` created an unexpected merge commit | `pull.rebase` defaults to merge | `git config --global pull.rebase true` to default to rebase; use `git pull --rebase` for one pull |
| `git fetch --prune` removed a tracking branch | Branch was deleted on remote | Normal; local branch still exists; `git branch -d <name>` to delete locally too |

## 10. Best practices

- **Always `git fetch` before starting work** on a shared branch.
- **Set `push.autoSetupRemote true`** (`git config --global push.autoSetupRemote true`) so `git push` on a new branch automatically sets the upstream without `-u`.
- **Use `pull.rebase true`** to default `git pull` to a rebase, keeping history linear.
- **Prefer SSH over HTTPS** for server-to-server and CI/CD scenarios; HTTPS with a credential helper is fine for interactive use.
- **Never store credentials in the remote URL** (`https://user:token@host`); the token ends up in `.git/config` in plain text.

## 11. Knowledge check

1. **(Multiple choice)** A bare repository differs from a normal repository because:
   *a) It has no working tree, only the history. b) It cannot receive pushes. c) It cannot create branches. d) It uses a different object format.
   - Correct: **a**

2. **(Multiple choice)** After `git fetch`, `origin/main` has new commits. Your local `main` has NOT moved. Which command integrates the fetched commits as a linear history?
   a) `git pull` *b) `git rebase origin/main` c) `git merge --ff-only origin/main` d) `git push origin main`
   - Correct: **b** (c also works if it is fast-forward, but b handles divergence too)

3. **(Multiple choice)** `git push -u origin main` does what that plain `git push origin main` does not?
   a) Creates the remote branch. *b) Sets the upstream tracking for the local branch. c) Force-pushes. d) Fetches before pushing.
   - Correct: **b**

4. **(Multiple choice)** A push is rejected with `non-fast-forward`. The correct sequence is:
   a) `git push --force` b) `git reset --hard origin/main` *c) `git fetch`, then integrate, then push d) `git clone` again
   - Correct: **c**

5. **(Multiple choice)** `git log origin/main..main` shows:
   a) All commits on the remote. *b) Commits on local `main` not yet on `origin/main`. c) Commits on `origin/main` not on local `main`. d) The diff between the two branches.
   - Correct: **b**

6. **(Practical)** Write the command to change the remote URL for `origin` to `ssh://asha@ubu1/srv/git/brewbase-ops.git`.
   - `git remote set-url origin ssh://asha@ubu1/srv/git/brewbase-ops.git`

7. **(Scenario)** `git branch -vv` shows `main ... [origin/main: gone]`. What does "gone" mean and what should you do?
   - The remote-tracking branch `origin/main` was deleted on the remote (or you ran `git fetch --prune` after the remote branch was removed). The local `main` still exists. If the remote branch should still exist, check the remote; if it was intentionally removed, delete the local branch with `git branch -d main` or recreate the upstream.

8. **(Practical)** Write the `git config` commands to default `git pull` to rebase and to auto-set the upstream on first push.
   - `git config --global pull.rebase true` and `git config --global push.autoSetupRemote true`

Answers with explanations: [`../exercises/L07_answers.md`](../exercises/L07_answers.md)

## 12. Practical assignment

**Connect the Brewbase operations team.** Set up a shared Git infrastructure for a three-person team:

1. On `ubu1`, create `/srv/git/brewbase-ops.git` as a bare repository. Ensure the directory is group-writable and add a `git` group that all three users belong to.
2. Clone it to two directories on your host (simulating Asha and Ravi).
3. Each clone makes two commits; push Asha's first. Ravi's push is rejected — fix it with `fetch` + `rebase`.
4. Write a one-paragraph explanation (in a file `docs/remote-workflow.md` committed in the repository) of how the team uses `fetch`, `rebase` and `push` for a shared branch.

Hints: [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Solution: [`../exercises/L07_solution.md`](../exercises/L07_solution.md)

## 13. Lesson summary

- A **bare repository** (`git init --bare`) has no working tree and is the right target for a shared server.
- A **remote** is a named URL; `origin` is the name given automatically on clone.
- **Remote-tracking branches** (`origin/main`) are local read-only snapshots updated by `git fetch`.
- `git fetch` downloads without merging; `git pull` fetches then merges (or rebases); `git push` uploads.
- A **non-fast-forward** rejection means the remote has commits you have not integrated; fix with fetch + rebase/merge.
- Prefer SSH keys for authentication; never store tokens in remote URLs.

## 14. Further learning

Optional. This lesson is complete without these.

- [Pro Git chapter 2.5](https://git-scm.com/book/en/v2/Git-Basics-Working-with-Remotes): working with remotes in depth.
- [Pro Git chapter 5](https://git-scm.com/book/en/v2/Distributed-Git-Distributed-Workflows): distributed workflows including integration-manager and benevolent-dictator patterns.
- [Atlassian: syncing](https://www.atlassian.com/git/tutorials/syncing): fetch, pull and push explained with diagrams.
