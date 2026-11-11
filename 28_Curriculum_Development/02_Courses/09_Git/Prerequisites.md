# C09 Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

C09 requires **C02 Linux Administration from Scratch**. Specifically:

| You need to be able to... | Taught in |
|---|---|
| Work at the shell prompt and get help on commands | C02-L03 |
| Navigate, create, move and delete files; use pipes and redirection | C02-L04, C02-L05 |
| Edit a text file with nano or basic vim (Git opens an editor for messages) | C02-L05 |
| Install software with apt or dnf | C02-L09 |
| Create an SSH key pair, install a public key and log in with it | C02-L19 |
| Explain the software development lifecycle and why teams share work | C01-L16 |

## Recommended

| Knowledge | Where it is taught | Why it helps |
|---|---|---|
| Some scripts or configuration files of your own to version | C02-L24, C06 | Labs version your own work, which makes history meaningful |
| Basic Bash (variables, exit codes) | C06-L03 | `git bisect run` and hooks call small scripts |

## Self-assessment (10 questions)

Answer without searching. The answer key follows.

1. What problem does version control solve that "copy the folder and rename it" does not?
2. In Git, what is the difference between the working tree and the staging area?
3. What does `git commit` record?
4. What is a branch in Git, technically?
5. What is the difference between `git fetch` and `git pull`?
6. Two people changed the same line of the same file on different branches. What happens when you merge?
7. What is a pull request (or merge request) for?
8. Why is it risky to rebase a branch other people are using?
9. A release is tagged `v2.3.1`. The next release adds a new feature without breaking anything. What version should it be under Semantic Versioning?
10. You pushed a commit that contains a password. Is deleting it in a new commit enough? Why or why not?

### Answer key

1. It records who changed what, when and why, lets several people work in parallel and merge their work, and lets you return to any earlier state reliably.
2. The working tree is the files you edit; the staging area (index) holds the changes you have chosen to include in the next commit.
3. A snapshot of the staged project state, with author, time, message and a link to its parent commit(s).
4. A movable pointer (a ref) to a commit.
5. `fetch` downloads new commits and updates remote-tracking branches without changing your branch; `pull` fetches and then merges (or rebases) into your current branch.
6. A merge conflict: Git stops and asks you to choose or combine the changes.
7. To propose a change from one branch into another so it can be reviewed, discussed, checked and then merged.
8. Rebasing rewrites commits with new IDs; others still have the old ones, so their history diverges and work can be lost or duplicated.
9. `v2.4.0`.
10. No. The password is still in history and in every clone. Rotate the password first, then remove it from history if required.

### What your score means

- **Fewer than 4 correct and no shell experience:** take **C02** first (at least C02-L03 to C02-L05 and C02-L19). C09 assumes you are comfortable in a terminal.
- **Fewer than 4 correct but comfortable in a shell:** start C09 from the beginning. It is designed for you.
- **4-7 correct:** start C09 from the beginning; you will move quickly through C09-L01 and C09-L02.
- **8-10 correct:** see the skip guidance below.

## Hardware, software and accounts

| Item | Requirement | Notes |
|---|---|---|
| Host computer | Any Windows 11, macOS or Linux computer | Git is light; no extra RAM needed beyond C02's lab |
| VM | ubu1 (Ubuntu Server 24.04 LTS) from C02-L02 | Used as a bare-repository server over SSH in C09-L07 |
| Git | Git 2.4x on host and VM | Git for Windows (includes Git Bash and Git Credential Manager), Xcode command-line tools or Homebrew on macOS, distribution package on Linux |
| Editor | VS Code or another editor with a three-way merge view | Configured as merge tool in C09-L05 |
| CLIs | `gh` (GitHub CLI) and `glab` (GitLab CLI) | Installed in C09-L08 |
| Accounts | Free personal accounts on GitHub, GitLab.com and Bitbucket Cloud | Needed from C09-L08; no payment card. Enable two-factor authentication on each |
| Second identity | A study partner, or a second free account where the platform's terms allow it | For reviews in C09-L09, C09-L13 and the teammate bot in C09-L15 |
| Cost | Free | Delete practice repositories you do not need at the end of each platform lab |

**If you cannot create platform accounts** (for example on a restricted work machine), you can complete M1, M2, M4 and C09-L07, C09-L12 and C09-L14 entirely locally. A local alternative for the platform labs is under consideration (see `open_questions` in `syllabus.yaml`).

## Skip guidance for experienced learners

| If you can already... | You may test out of | By passing |
|---|---|---|
| Configure Git properly and use add/commit/log/diff fluently | C09-L01, C09-L02 | C09-LAB02 checker |
| Explain blobs, trees, commits, refs and HEAD | C09-L03 | C09-LAB03 checker |
| Merge, rebase interactively, cherry-pick and resolve conflicts | C09-M2 | C09-SV1 |
| Work with remotes, forks and PR/MR review on GitHub and GitLab | C09-L07 to C09-L09 | C09-LAB07 without hints and one reviewed request on each platform |
| Use reflog, revert, reset and bisect confidently | C09-L11 | C09-SV2 |
| Configure rulesets/protected branches, CODEOWNERS and signing | C09-L13 | C09-SV3 |

Experienced developers can attempt **C09-SV1 to C09-SV3 directly** and then go to project P03. Even if you skip, read C09-L08 if you have used only one platform (employers differ: GitHub and GitLab at product companies, Bitbucket in many Atlassian-centric enterprises) and C09-L12 for the strategy reasoning interviewers ask about.
