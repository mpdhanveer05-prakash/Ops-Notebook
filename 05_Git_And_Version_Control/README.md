# 05 - Git & Version Control

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Everything in modern operations lives in Git: application code, infrastructure, pipelines and cluster state (GitOps). Learn the commit graph, branching strategies and pull-request workflows on GitHub, GitLab and Bitbucket.

## Important concepts

- Commits, branches, HEAD, the commit graph
- Merge vs rebase; resolving conflicts
- Remotes, fetch/pull/push; forks
- Pull/merge requests and code review
- Branching strategies: trunk-based, GitHub flow, Gitflow
- Tags, releases and semantic versioning
- Protected branches, CODEOWNERS and signed commits
- Git-based workflows for IaC and GitOps

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M05-002 | [Learn Git Branching](https://learngitbranching.js.org/) | Hands-on Lab / Platform | Beginner | Practical | Free | Stage 1-2 | Interactive visual sandbox; the fastest way to build intuition for Git's commit graph |
| M05-005 | [GitHub Learn (incl. GitHub Skills interactive courses)](https://learn.github.com/skills) | Hands-on Lab / Platform | Beginner | Practical | Free (registration required) | Stage 1-3 | Free official interactive courses that run inside your own GitHub repo; ideal first CI/CD practice |
| M05-001 | [Pro Git (book)](https://git-scm.com/book/en/v2) | Book | Beginner-Intermediate | Combined | Free | Stage 1-3 | The official, free Git book; the standard reference for understanding how Git really works |
| M05-003 | [Atlassian Git Tutorials](https://www.atlassian.com/git/tutorials) | Tutorial / Guide | Beginner-Intermediate | Combined | Free | Stage 1-3 | Clear, well-illustrated tutorials on Git workflows used in industry |
| M05-004 | [GitHub Docs](https://docs.github.com/en) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Official documentation for the most widely used code hosting platform |
| M05-006 | [GitLab Docs](https://docs.gitlab.com/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Official docs for a platform widely used in enterprises and Indian IT services |
| M05-008 | [Bitbucket Cloud documentation](https://support.atlassian.com/bitbucket-cloud/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-4 | Official docs for the Git platform used by many Atlassian-centric enterprises |
| M05-007 | [Trunk Based Development](https://trunkbaseddevelopment.com/) | Standard / Framework | Intermediate | Theoretical | Free | Stage 3-4 | Definitive reference on trunk-based development, the branching model associated with elite delivery performance |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Free |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Free |

**Coverage:** 1 theoretical · 2 practical · 7 combined; 5 official docs/standards; 3 with hands-on practice.

## Practical exercises

1. Complete Learn Git Branching main and remote levels
2. Create a repo with protected main, required reviews and a CODEOWNERS file
3. Deliberately create and resolve a merge conflict; then rebase a feature branch
4. Recover a 'lost' commit with git reflog
5. Tag a release and generate a changelog

## Related projects

- **B3 - Team Git workflow repository** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b3)

## Career relevance

Universal requirement; interviewers check branching strategy reasoning and PR hygiene.

## Core vs optional

Mandatory: Git CLI, branching, PRs, conflict resolution. Optional: Git internals, Bitbucket specifics (only if your target employer uses it).
