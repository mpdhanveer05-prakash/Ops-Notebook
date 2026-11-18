---
id: C09-L08
course: C09
module: C09-M3
title: GitHub, GitLab and Bitbucket Cloud compared
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C09-L07]
environment: saas-free
cost: "Free personal accounts on GitHub, GitLab.com and Bitbucket Cloud; no payment card; repositories deleted at the end"
tools: ["Git 2.4x", "gh CLI", "glab CLI", "Free personal accounts on GitHub, GitLab.com and Bitbucket Cloud"]
diagrams: [C09-D08]
labs: [C09-LAB08]
deprecations: [DEP-75, DEP-15, DEP-13]
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# GitHub, GitLab and Bitbucket Cloud compared

## 1. Lesson introduction

The bare repository on `ubu1` from C09-L07 works fine for a small trusted team on a private network. Almost every professional team also uses a hosted platform for code review, issue tracking, CI/CD pipelines and access control. Three platforms dominate: **GitHub**, **GitLab** and **Bitbucket Cloud**. They all host Git repositories but differ in structure, terminology, free-tier limits and built-in tooling.

This lesson maps the concepts across all three, pushes the Brewbase-ops repository to each, and identifies which products mentioned in older tutorials no longer exist or have changed significantly.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Clone, push, pull and manage remotes | [C09-L07](L07_Remotes_Clone_Fetch_Pull_And_Push.md) |

**Self-check:** What is the difference between a Git remote and a hosting platform?

## 3. Learning objectives

After this lesson you will be able to:

1. **Create** repositories and register SSH keys on GitHub, GitLab.com and Bitbucket Cloud.
2. **Map** equivalent concepts across the three platforms.
3. **Compare** free-tier limits and self-hosting options.
4. **Identify** retired or changed products in older tutorials.

## 4. Conceptual explanation

### 4.1 GitHub

GitHub (owned by Microsoft since 2018) is the most widely used platform for open-source and many commercial projects. Key concepts:

- **Organisation:** a shared account for a team or company; repositories belong to an organisation or a personal account.
- **Repository:** a Git repository with Issues, Projects, Actions (CI/CD, C11), Discussions and security features.
- **Pull request (PR):** the GitHub term for a request to merge a branch.
- **GitHub Actions:** built-in CI/CD (C11-L02).
- **gh CLI:** official GitHub command-line tool (`gh repo create`, `gh pr create`, `gh pr review`).

### 4.2 GitLab

GitLab (the company) offers a hosted SaaS platform (GitLab.com) and a self-hosted option (GitLab Community Edition, CE). Key concepts:

- **Group:** equivalent to a GitHub organisation; groups can be nested (subgroups).
- **Project:** a GitLab repository with issues, merge requests, a wiki and GitLab CI.
- **Merge request (MR):** the GitLab term for a pull request.
- **GitLab CI/CD:** built-in pipelines defined in `.gitlab-ci.yml` (C11-L08).
- **glab CLI:** official GitLab CLI (`glab repo create`, `glab mr create`).

### 4.3 Bitbucket Cloud

Bitbucket Cloud (owned by Atlassian) integrates tightly with Jira and Confluence. Key concepts:

- **Workspace:** the top-level container, similar to a GitHub organisation.
- **Project:** a grouping inside a workspace (not the same as a GitLab project).
- **Repository:** a Git repository.
- **Pull request:** the Bitbucket term (same word as GitHub).
- **Bitbucket Pipelines:** built-in CI/CD defined in `bitbucket-pipelines.yml` (C11-L09).

### 4.4 Concept mapping

```mermaid
%% C09-D08 Concept map across GitHub, GitLab and Bitbucket Cloud
flowchart LR
    subgraph GitHub
        GH_Org[Organisation]
        GH_Repo[Repository]
        GH_PR[Pull request]
        GH_CI[GitHub Actions]
        GH_Org --> GH_Repo
    end
    subgraph GitLab
        GL_Group[Group / Subgroup]
        GL_Project[Project]
        GL_MR[Merge request]
        GL_CI[GitLab CI/CD]
        GL_Group --> GL_Project
    end
    subgraph Bitbucket
        BB_WS[Workspace]
        BB_Proj[Project]
        BB_Repo[Repository]
        BB_PR[Pull request]
        BB_CI[Pipelines]
        BB_WS --> BB_Proj --> BB_Repo
    end
```

*Figure C09-D08: concept mapping across the three platforms.*

| Concept | GitHub | GitLab | Bitbucket Cloud |
|---|---|---|---|
| Team container | Organisation | Group (nestable) | Workspace |
| Repository grouping | — | Project | Project |
| Merge proposal | Pull request (PR) | Merge request (MR) | Pull request (PR) |
| Built-in CI | GitHub Actions | GitLab CI/CD | Bitbucket Pipelines |
| CLI | `gh` | `glab` | `bb` (limited) |

### 4.5 Deprecated and changed products

| Product | Status | Current alternative |
|---|---|---|
| Bitbucket Server | End of support 15 Feb 2024 (DEP-75) | Bitbucket Data Center (self-managed) |
| AWS CodeCommit | Closed to new customers in 2024 (DEP-15) | GitHub, GitLab, Bitbucket or CodeCatalyst |
| Google Cloud Source Repositories | Closed to new customers in 2024 (DEP-13) | GitHub, GitLab or Cloud Workstations |

When you see a tutorial that mentions these products, verify the current status before following it.

### Key terms

| Term | Meaning |
|---|---|
| Organisation / Group / Workspace | The team container on GitHub, GitLab and Bitbucket Cloud respectively |
| Pull request / Merge request | A request to merge a branch; same concept, different names |
| gh / glab | Official CLIs for GitHub and GitLab; they wrap the platform API for repository and PR operations |
| Free tier | The set of features available on a free personal or organisation account; limits change; check current terms |

## 5. Architecture and working principles

### 5.1 Pushing one repository to several remotes

A local repository can have multiple remotes. After the lab, brewbase-ops will have three:

```bash
git remote add github   git@github.com:asha/brewbase-ops.git
git remote add gitlab   git@gitlab.com:asha/brewbase-ops.git
git remote add bitbucket git@bitbucket.org:asha/brewbase-ops.git
git push github main
git push gitlab main
git push bitbucket main
```

Each remote is a separate copy. `git remote -v` lists all of them. Pushing to all three keeps them in sync, but most teams choose one platform as authoritative; the others are mirrors.

### 5.2 SSH key registration on each platform

Each platform stores public keys in a different location:

| Platform | Where to register | Key format |
|---|---|---|
| GitHub | Settings → SSH and GPG keys | `ssh-ed25519` or `ssh-rsa` |
| GitLab | User Settings → SSH Keys | Same; also supports `sk-ssh-*` |
| Bitbucket Cloud | Personal settings → SSH keys | Same |

Test each registration:

```bash
ssh -T git@github.com       # "Hi asha! You've successfully authenticated..."
ssh -T git@gitlab.com       # "Welcome to GitLab, @asha!"
ssh -T git@bitbucket.org    # "logged in as asha"
```

## 6. Real-world engineering examples

**The Atlassian shop.** A company that runs Jira chooses Bitbucket Cloud because issues link automatically to commits and pull requests through Jira's Smart Commits (`git commit -m "PROJ-123 fix: timeout"`). The development team never leaves the Jira/Bitbucket interface. When management asks why not GitHub, the answer is: "Jira integration is native and free; on GitHub it requires a paid app."

**The compliance requirement.** A European fintech cannot use US-hosted SaaS for source code due to data-residency requirements. They self-host GitLab CE on an EU server: same interface and pipeline format as GitLab.com, all data stays in-region. When engineers look up GitLab documentation online it applies directly because CE uses the same YAML format.

## 7. Technical demonstration

### 7.1 Create a repository with the gh CLI

```bash
gh auth login            # authenticate once; stores token securely
gh repo create brewbase-ops --private --source . --remote github --push
```

```text
✓ Created repository asha/brewbase-ops on GitHub
✓ Added remote https://github.com/asha/brewbase-ops.git
✓ Pushed commits to https://github.com/asha/brewbase-ops.git
```

### 7.2 Create a repository with the glab CLI

```bash
glab auth login          # authenticate once
glab repo create brewbase-ops --private
git remote add gitlab git@gitlab.com:asha/brewbase-ops.git
git push gitlab main
```

### 7.3 Verify all three remotes

```bash
git remote -v
git ls-remote github HEAD
git ls-remote gitlab HEAD
git ls-remote bitbucket HEAD
```

All three should return the same commit hash on `HEAD`.

### 7.4 Inspect free-tier limits

Free-tier limits change. The correct way to check is to visit each platform's pricing page:

- github.com/pricing
- about.gitlab.com/pricing
- bitbucket.org/product/pricing

Do not rely on documentation written more than six months ago for exact limits on private repository collaborators, Actions minutes, or CI/CD compute.

## 8. Hands-on lab

The full lab is in [`../labs/LAB08_One_Repository_On_Three_Platforms/README.md`](../labs/LAB08_One_Repository_On_Three_Platforms/README.md).

- **Objective:** register SSH keys, create a private repository on each platform, push brewbase-ops to all three as separate remotes, and complete a concept-mapping table.
- **Environment:** saas-free; free personal accounts; repositories deleted at the end; 40–55 minutes.
- **Validation:** `git remote -v` shows three remotes; `git ls-remote` on each returns the same main commit; mapping table is complete.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Permission denied (publickey)` on GitHub | Public key not registered or wrong key type | Settings → SSH keys → add public key; test with `ssh -T git@github.com` |
| Repository already exists error | Repository name taken on the platform | Choose a unique name or delete the existing one first |
| `gh pr create` fails with "no commits" | Branch has no commits ahead of the base | Make at least one commit on the branch before opening a PR |
| Push succeeds to GitHub but not GitLab | Different SSH key registered | Each platform needs the same public key (or different keys all added) |
| Bitbucket shows "app passwords" required | Bitbucket Cloud no longer supports account passwords for Git operations over HTTPS | Use SSH keys or create an app password in account settings |

## 10. Best practices

- **Register the same SSH key on all platforms** to avoid managing multiple identities.
- **Use the platform CLIs** (`gh`, `glab`) for routine operations; they are faster than the web UI for creating repositories and opening pull requests.
- **Delete test repositories** when finished; unused repositories accumulate and may eventually fall under free-tier limits.
- **Check current free-tier limits** at the platform's pricing page before choosing a tier for a team project; they change without notice.
- **Use a platform your employer already uses**, to match the team's tooling and existing integrations.

## 11. Knowledge check

1. **(Multiple choice)** On GitLab, the equivalent of a GitHub pull request is called:
   a) A pull request. b) A branch request. *c) A merge request. d) A code review.
   - Correct: **c**

2. **(Multiple choice)** Bitbucket Server's end-of-support date was:
   a) January 2023. b) December 2023. *c) February 2024. d) December 2024.
   - Correct: **c** (15 Feb 2024, DEP-75)

3. **(Multiple choice)** AWS CodeCommit:
   a) Is still accepting new customers. *b) Closed to new customers in 2024. c) Was acquired by GitHub. d) Was renamed to CodeCatalyst.
   - Correct: **b**

4. **(Multiple choice)** On GitHub, the team container that holds multiple repositories is called:
   a) A workspace. b) A group. *c) An organisation. d) A project.
   - Correct: **c**

5. **(Multiple choice)** `ssh -T git@gitlab.com` returning "Welcome to GitLab, @asha!" means:
   a) You are logged in with a password. *b) Your SSH key is registered correctly. c) You have push access to all repositories. d) Two-factor authentication is not required.
   - Correct: **b**

6. **(Practical)** Write the command to add a second remote named `gitlab` pointing to `git@gitlab.com:asha/brewbase-ops.git`.
   - `git remote add gitlab git@gitlab.com:asha/brewbase-ops.git`

7. **(Scenario)** A tutorial you found instructs you to "push to your Bitbucket Server repository". What should you check before following those instructions?
   - Bitbucket Server reached end of support in February 2024. The current self-managed option from Atlassian is Bitbucket Data Center. If the company is on Bitbucket Server, they should be migrating. If you are setting up a new instance, use Data Center or choose a different platform.

8. **(Practical)** Write the `gh` CLI command to create a private repository named `brewbase-ops` from the current directory and push it.
   - `gh repo create brewbase-ops --private --source . --remote github --push`

Answers with explanations: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 12. Practical assignment

**Push brewbase-ops to all three platforms.** Using three free personal accounts (or one account per platform if personal accounts are allowed on each), push the `brewbase-ops` repository from C09-L07 to GitHub, GitLab.com and Bitbucket Cloud as three separate remotes. Then:

1. Fill in the concept-mapping table (provided in the lab) with actual URLs from each platform.
2. Confirm the same commit hash appears at the tip of `main` on all three with `git ls-remote`.
3. Create a markdown file `docs/platforms.md` listing the three remote URLs and the date you checked free-tier limits, committed in the repository.

Hints: [`../exercises/L08_hints.md`](../exercises/L08_hints.md) · Solution: [`../exercises/L08_solution.md`](../exercises/L08_solution.md)

## 13. Lesson summary

- GitHub, GitLab and Bitbucket Cloud each provide hosted Git repositories with built-in CI/CD, issue tracking and code review, using different terminology for the same concepts.
- Key mapping: GitHub organisation ↔ GitLab group ↔ Bitbucket workspace; pull request ↔ merge request ↔ pull request; Actions ↔ GitLab CI ↔ Pipelines.
- Bitbucket Server reached end of support in February 2024; AWS CodeCommit and Google Cloud Source Repositories closed to new customers in 2024.
- SSH key registration is per-platform; test each with `ssh -T git@<host>`.
- A single repository can have multiple remotes; most teams choose one platform as authoritative.

## 14. Further learning

Optional. This lesson is complete without these.

- [GitHub Docs: getting started](https://docs.github.com/en/get-started): official GitHub documentation.
- [GitLab Docs: getting started](https://docs.gitlab.com/ee/user/): GitLab user documentation.
- [Bitbucket Cloud Docs](https://support.atlassian.com/bitbucket-cloud/): official Bitbucket Cloud documentation.
- [GitHub Skills](https://skills.github.com/): interactive courses for GitHub features.
