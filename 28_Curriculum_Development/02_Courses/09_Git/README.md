# C09 Git and Version Control

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and setup scripts are not written yet. Nothing in this course has been tested.
> Part B · Technical foundations · Core course for every career path · Owns project P03

## In one paragraph

In modern operations, almost everything is a file in a Git repository: application code, Terraform, Ansible playbooks, pipeline definitions, Kubernetes manifests and the desired state that GitOps tools apply. If you cannot branch, review, release and undo safely, you cannot take part in that work. This course starts with why version control exists and what Git actually stores, so that commands stop being magic. It then builds the everyday loop, branching, merging, rebasing and conflict resolution, sharing work through remotes, and pull/merge requests with code review on **GitHub, GitLab and Bitbucket Cloud**. It ends with releases and semantic versioning, repairing history, branching strategies, repository rules and a simulated week on a team.

## Who it is for

- Learners who finished **C02** and are heading into any engineering path. Git is required by C10, C11 and C13.
- Operators and administrators who need to work in infrastructure and pipeline repositories.
- People who already `add`, `commit` and `push` but freeze at a conflict, a rebase or a detached HEAD.
- Team leads choosing a branching strategy and repository rules.

## What you will be able to do

- Use the everyday Git workflow and write commits that follow a convention.
- Explain Git's objects and refs and predict what any command will do to the graph.
- Branch, merge, rebase, cherry-pick and resolve conflicts with confidence.
- Collaborate through remotes, forks and pull/merge requests on all three major platforms, and review other people's changes.
- Tag releases with semantic versions and generate changelogs.
- Recover lost commits, revert bad merges, bisect regressions and handle a leaked secret.
- Choose and justify a branching strategy, and enforce it with protected branches, CODEOWNERS, templates and signed commits.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C09-M1 | Version control foundations | L01-L03 | (foundations) |
| C09-M2 | Branching and integrating work | L04-L06 | The half-finished merge |
| C09-M3 | Remotes and hosting platforms | L07-L09 | Two developers, one server, one broken clone |
| C09-M4 | Releases and repairing history | L10-L11 | A bad day in the repository |
| C09-M5 | Team workflows and repository management | L12-L15 | A week on the brewbase-ops team |

15 lessons, 15 labs, 3 skill validations. The full design is in `syllabus.yaml`; `Course_Syllabus.md` is generated from it.

## Time

About **40 hours**: roughly 30 hours of lessons with labs, plus practical assignments, knowledge checks and skill validations. At 6-8 hours a week, plan for five to six weeks. Project P03 adds two to four days.

## What you need

- Git 2.4x on your host computer and on the **ubu1** VM from C02 (which also acts as your own Git server over SSH).
- A code editor with a merge view (VS Code or similar).
- Free personal accounts on **GitHub**, **GitLab.com** and **Bitbucket Cloud** for modules 3 and 5. No payment card is needed. The `gh` and `glab` command-line tools are installed during the labs.
- A second identity for code review (a study partner or a second free account; see `Prerequisites.md`).

## How to study it

1. **Draw the graph.** Before and after every lab step, sketch or print `git log --oneline --graph --all`. Most confusion disappears once you can see the graph.
2. Use the course's own scripts and configuration from C02 and C06 as your project, so the history means something to you.
3. Never practise destructive commands on the only copy of something you care about; labs give you disposable repositories.
4. In troubleshooting labs, the rule is "lose nothing": every commit that existed before must still be reachable afterwards unless the task says otherwise.
5. Finish with C09-SV1 to C09-SV3 and project P03.

## Where it leads

C09 is required by **C10 DevOps Fundamentals**, **C11 CI/CD** (pipelines run on these repositories) and **C13 Terraform**, and recommended for C08, C12 and C15 (GitOps). It also supports **C06**, whose toolkit you keep in Git.

## Files in this folder

| File | Purpose |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course exists, job-market evidence, teaching approach, scope and currency notes |
| `Prerequisites.md` | Entry requirements, self-assessment, setup and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated from `syllabus.yaml`; do not edit by hand |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |
