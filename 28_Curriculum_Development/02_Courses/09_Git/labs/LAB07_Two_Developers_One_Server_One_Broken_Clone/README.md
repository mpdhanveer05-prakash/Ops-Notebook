# LAB07 — Two Developers, One Server, One Broken Clone

**Course:** C09 · **Lab ID:** C09-LAB07 · **Automation:** manual  
**Tier:** local-vm · **Cost:** Free · **Time:** 50–70 minutes

## Scenario

Create a bare repository on `ubu1` and two clones on your host (simulating Asha and Ravi). Both push competing changes. Then a setup script gives Ravi's clone three problems to diagnose and fix:

1. The remote URL points to an HTTPS address that the server does not support.
2. The upstream branch (`origin/main`) was deleted on the remote.
3. Ravi's local `main` has diverged from the server's.

Starting from "the push fails and git status looks strange", restore a working push without losing any commit.

## Setup

```bash
# on ubu1
git init --bare /srv/git/brewbase-ops.git

# on host
git clone ssh://USER@ubu1/srv/git/brewbase-ops.git ~/asha-clone
git clone ssh://USER@ubu1/srv/git/brewbase-ops.git ~/ravi-clone

# seed commits from both clones, then:
bash setup.sh   # introduces the three problems into ravi-clone
```

## Tasks

1. In `ravi-clone`, run `git remote -v` and `git push`. Identify the URL problem.
2. Fix the URL with `git remote set-url`.
3. Run `git fetch --prune`. Observe that `origin/main` is "gone".
4. Re-push `main` to recreate the remote branch and reset the upstream.
5. The local `main` diverges from the server — integrate with `git fetch` + `git rebase`.
6. Push successfully. Confirm Asha's commits and Ravi's commits both appear in `git log`.

## Success criteria

- `git remote -v` in `ravi-clone` shows an SSH URL.
- `git log --oneline origin/main` matches `git log --oneline main`.
- Both developers' commit messages appear in the log.
- No lost commits.

## Cleanup

```bash
bash cleanup.sh
```
