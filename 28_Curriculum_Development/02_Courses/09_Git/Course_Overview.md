# C09 Course Overview: Git and Version Control

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Teams change systems constantly, and every change needs answers to the same questions: what changed, who changed it, why, was it reviewed, which version is running, and how do we get back to the last good state? Version control answers them for code, and DevOps practice extends it to everything else: infrastructure as code, configuration, pipeline definitions, documentation and, with GitOps, the desired state of whole clusters. Git is the tool, and GitHub, GitLab and Bitbucket Cloud are where teams review and govern changes.

Most learners pick up Git as a handful of memorised commands. That works until something unusual happens (a conflict mid-rebase, a rejected push, a lost commit, a secret pushed to a shared branch), and then the fix found online often makes it worse. C09 is designed to prevent that. It teaches the object model and the commit graph early, so that every later command can be predicted. Then it practises the unusual situations deliberately, in broken repositories built by setup scripts.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C02 (shell, files, SSH keys) | C09, Part B, core on all seven paths | C10 DevOps Fundamentals, C11 CI/CD and C13 Terraform (require C09); C08 Go, C12 Docker and C15 Kubernetes (recommend C09) |

C09 **owns** (`Curriculum_Design_Principles.md` §4): Git, branching strategies, pull/merge requests, tags, semantic versioning, and GitHub/GitLab/Bitbucket Cloud repository features. C11 builds pipelines on these repositories; C15 uses Git as the source of truth for GitOps; C21 owns secret scanning and supply-chain security.

## What the job market says

The research module guide for Git calls it a "universal requirement" and notes that "interviewers check branching strategy reasoning and PR hygiene". Git itself is so universally assumed that the 381-posting analysis (`00_Master_Research/Job_Market_Skills_Analysis.md`) does not report it as a separate percentage, but the skills built on it are prominent:

| Signal | International | India | Link to this course |
|---|---|---|---|
| Terraform / OpenTofu (infrastructure in repositories) | 35.9% | 61.9% | Branching, review and tagging of IaC repos (C13 builds on C09) |
| Argo CD / GitOps | about 12% (23% of Platform roles) | 25.7% | Git as the source of truth; strategy and protection lessons |
| GitHub Actions | - | 21.0% | Status checks, required checks and tags that pipelines consume (C11) |
| Troubleshooting / debugging | 43.8% | 61.0% | Four broken-repository labs and a rescue validation (C09-SV2) |
| IAM / least privilege | 17.8% | 31.4% | Protected branches, CODEOWNERS, signed commits |

India's IT-services employers lean on Atlassian and Microsoft tooling, product companies on GitHub and GitLab, which is why all three platforms are covered rather than GitHub alone.

## What learners build

- A Git setup that behaves the same on Windows, macOS and Linux (identity, default branch, line endings).
- The **brewbase-ops** repository, holding the learner's own C02 and C06 scripts, which carries through every lab.
- A self-hosted bare repository on ubu1 over SSH, shared by two simulated developers.
- The same repository on GitHub, GitLab.com and Bitbucket Cloud, with reviewed and merged requests on each.
- Releases v1.0.0 and v1.0.1 with annotated tags, a changelog and a release branch.
- A protected organisation repository with rulesets, CODEOWNERS, templates and signed commits.
- A rehearsal of a team week that becomes the starting point for project **P03 Git collaboration workflow** (seed brief B3).

## How the course is taught

- **Problem first.** For example: "a teammate says they pushed a fix yesterday; it is not on main and their branch is gone".
- **Graph first.** Every lesson shows the commit graph before and after each command, using our own diagrams (C09-D02 to C09-D07) and `git log --graph`.
- **Build it small, then the real tool.** In C09-L03 learners make a commit from plumbing commands before relying on `git commit`; in C09-L07 they host a bare repository on their own server before using a hosting platform.
- **Theory and practice balance.** About 30% explanation, 70% hands-on; every lesson has a lab.
- **Lab tiers.** `local` and `local-vm` for all Git mechanics; `cloud-free` (free personal accounts on GitHub, GitLab.com and Bitbucket Cloud, no payment card) only for platform features. Platform labs list what to delete at the end.
- **Troubleshooting labs** (C09-LAB05, 07, 11, 15) start from repositories broken by a setup script or a misbehaving teammate bot, with the rule "lose nothing". Each ends with an incident note.
- **Brewbase.** The repository content is the learner's Brewbase operations toolkit; change sets, releases and the team simulation use Brewbase features and fixes.

## Deliberately out of scope (and who owns it)

| Topic | Treatment here | Owner |
|---|---|---|
| CI/CD pipelines (GitHub Actions, GitLab CI, Bitbucket Pipelines, Jenkins) | Status checks shown as "a check that must pass"; pipelines named only | C11 |
| DevOps culture and DORA metrics | Strategy lesson links delivery performance in outline | C10 |
| GitOps tools (Argo CD, Flux) | Git as source of truth mentioned | C15 |
| Secret scanning, dependency bots, supply-chain signing (Sigstore, SLSA) | Leaked-secret response and signed commits only | C21 |
| Writing the scripts kept in the repository | Reused from C02 and C06 | C02, C06 |
| Platform engineering, repository templates at organisation scale | Single-repository governance only | C23 |

## Currency notes

- **Bitbucket Server** reached end of support with Atlassian Server products on 2024-02-15 (DEP-75). The course teaches **Bitbucket Cloud**; Bitbucket Data Center is named as the remaining self-managed option.
- **AWS CodeCommit** closed to new customers in July 2024 but **reopened** on 2025-11-24 (DEP-15); older articles announcing its end are out of date.
- **Google Cloud Source Repositories** is closed to new customers (DEP-13); Secure Source Manager or GitHub/GitLab are the alternatives.
- **Modern commands.** `git switch` and `git restore` are taught as the primary commands; overloaded `git checkout` is explained for reading older material.
- **Default branch** is configured as `main` with `init.defaultBranch`; older guides use `master`.
- **Signing** uses SSH keys (supported by Git and the major platforms) as the simpler default, with GPG as the alternative.
- **Free-plan features change** (rulesets, approval rules, merge checks). Labs state the date they were checked and ask learners to confirm current limits.

## Assessment approach

Knowledge checks focus on reading and predicting the commit graph. Competence is shown by three skill validations: branching, integration and conflict resolution with a correct version tag (C09-SV1, junior), a timed repository rescue with three unseen problems (C09-SV2, intermediate, troubleshooting), and setting up a governed team repository with a reviewed, signed change and a release (C09-SV3, junior). The capstone is project P03.

## Quality and honesty

This syllabus is a **draft**. No lesson, lab, setup script or teammate bot exists yet and nothing has been executed. Hour estimates are design targets to be checked when labs are run and recorded with date, OS, Git version and platform plan details (`Curriculum_Design_Principles.md` §10).
