# C13 Infrastructure as Code with Terraform and OpenTofu

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons are not written yet. Nothing in this course has been tested end to end.
> Part C, DevOps engineering core · Level: intermediate → advanced · About 58 hours · 19 lessons · 19 labs · 6 broken-environment labs

Infrastructure that is built by hand cannot be reviewed, repeated or recovered quickly. This course teaches you to
describe infrastructure as code and change it safely. You learn Terraform and OpenTofu side by side, starting with
providers that run on your laptop (Docker, kind, a PostgreSQL state backend) so that your first fifteen labs cost
nothing, and then provision a real cloud network and VM with a budget alert and a verified cleanup. You go beyond
"plan and apply": state and locking, import and refactoring, drift, module design, multiple environments, Packer
images, `terraform test`, scanning with Trivy and Checkov, a first policy in Conftest, and a pull-request pipeline.
The last module compares Pulumi, CloudFormation/CDK and Bicep and helps you choose between Terraform and OpenTofu.

## Who this course is for

- Learners on the DevOps, Platform, Cloud and Cloud DevOps paths (core) after Cloud Fundamentals (C16) and Git (C09)
- SRE, DevSecOps and Infrastructure learners (recommended) who will review or maintain IaC
- Engineers who build cloud resources in a console today and want reproducible, reviewed environments
- Developers who have inherited a Terraform codebase and must change it without breaking production

## What you will be able to do

- Write configurations that run unchanged on Terraform and OpenTofu, and read every symbol in a plan
- Keep state safe: remote backends, locking, encryption (OpenTofu), state surgery when it is really needed
- Import existing resources, refactor with `moved` and `removed` blocks, and detect and resolve drift
- Design versioned modules and a multi-environment layout that cannot accidentally touch production
- Provision cloud networking and compute with cost tags, budget alerts and verified cleanup
- Build machine images with Packer
- Test modules with `terraform test` and mocks; scan code and plans with Trivy, Checkov and Conftest
- Run IaC through a reviewed pipeline with OIDC credentials, saved plans and scheduled drift checks
- Compare Terraform, OpenTofu, Pulumi, CloudFormation/CDK and Bicep and recommend one

## How the course is organised

| Module | Title | Lessons | Hours | Broken-environment lab |
|---|---|---|---|---|
| C13-M1 | Infrastructure as code foundations | L01-L02 | 3.5 | – (foundations) |
| C13-M2 | The configuration language | L03-L05 | 6.0 | LAB05 six reasons the plan fails |
| C13-M3 | State, collaboration and change over time | L06-L08 | 6.5 | LAB08 someone fixed it by hand |
| C13-M4 | Modules and environments | L09-L10 | 4.75 | LAB10 the dev change that hit prod |
| C13-M5 | Provisioning real infrastructure | L11-L13 | 7.0 | LAB12 the cluster came back empty |
| C13-M6 | Quality, safety and delivery | L14-L16 | 6.75 | LAB15 the pull request blocked by policy |
| C13-M7 | Other IaC tools and choosing well | L17-L19 | 5.75 | LAB19 the team switched tools on Friday |

Lesson detail: `Course_Syllabus.md` (generated). Objectives: `Learning_Objectives.md`. Optional reading:
`Further_Reading.md`.

## Time

- Lessons and labs: about 40 hours
- Practical assignments and skill validations: about 18 hours
- Project P08 (Terraform-based infrastructure): 2-3 weeks part-time on top

At 6-8 hours a week, plan on 8-9 weeks.

## Environment you need

- A computer with 8 GB RAM (16 GB for the kind multi-environment lab), 40 GB free disk
- Terraform and OpenTofu (current 1.x releases) side by side; tenv is suggested as a version manager
- Docker Engine and kind (from C12/C15 setup), Packer, TFLint, Trivy, Checkov, Conftest, Infracost (free CLI use)
- Pulumi CLI with a local backend and Python 3; cfn-lint, AWS CDK and the Bicep CLI for local validation
- One cloud account (AWS by default; Azure or Google Cloud equivalents are tabulated) for lesson L11
- A free GitHub account for the pipeline lab

**Cost.** Every lab except L11 is free and local (or on free GitHub-hosted runners). L11 uses free-tier resources,
creates a budget alert before anything else, and ends with a destroy plus a CLI check that nothing tagged remains.
A forgotten NAT gateway or larger VM would cost roughly USD 1-2 per day, which is why cleanup is a graded step.

## How to study it

1. Run every lab on both tools unless the lab says a difference is the point; note any divergence you find.
2. Read every plan before applying it. The knowledge checks ask you to predict plan output for a reason.
3. In broken-environment labs, start from the CI log or symptom; never edit the state file by hand unless the lab
   requires it, and write down each decision (revert, adopt, import, move).
4. Keep your modules in their own Git repository with tags from module 4 onward; later labs consume them.
5. Finish with skill validations C13-SV1 to SV3 and project P08.

Experienced learners can test out of modules: see `Prerequisites.md`.

## Where this course sits

- **Before:** C16 Cloud Fundamentals and C09 Git (required); C17 AWS, C06 Bash and C12 Docker (recommended)
- **Alongside:** C14 Ansible (configuration after provisioning), C11 CI/CD (pipelines, OIDC, P13)
- **After:** C17-C19 use these patterns in their labs; C20 Multi-Cloud and C23 Platform Engineering require it;
  C21 DevSecOps deepens IaC policy

## Files in this folder

| File | What it is |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course matters, how it is taught, out-of-scope topics, currency notes |
| `Prerequisites.md` | Required knowledge, self-assessment, skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated; do not edit |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |

## Status

Draft syllabus. Lessons, labs, diagrams and assessments are `planned`. Nothing has been executed or validated.
