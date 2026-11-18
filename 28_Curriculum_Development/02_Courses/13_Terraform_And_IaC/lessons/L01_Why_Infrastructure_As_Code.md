---
id: C13-L01
course: C13
module: C13-M1
title: Why infrastructure as code
level: intermediate
type: mixed
estimated_minutes: 90
prerequisites: [C16-L05, C09-L02]
environment: local-containers
cost: "Free. Local files and one Docker network; no accounts."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Terraform 1.16.x or OpenTofu 1.12.x (one of them is enough for this lab)", "Bash"]
diagrams: [C13-D01]
labs: [C13-LAB01]
deprecations: [DEP-09, DEP-10]
status: draft
last_reviewed: 2026-11-17
validated_on: null
---

# Why infrastructure as code

## 1. Lesson introduction

Brewbase's staging environment works. Nobody knows exactly why. It was built two years ago by an engineer who has since moved teams: a VM clicked together in a cloud console, a firewall rule added during an outage and never written down, a package installed by hand to fix a certificate problem, a DNS record that "someone" created. When production needs to match staging, the team opens both consoles side by side and compares them by eye. They miss a setting. The release fails in production only.

Then the region has an incident and the team must rebuild the environment elsewhere. The honest answer to "how long will that take?" is "we do not know, because we do not know what is in it".

**Infrastructure as code (IaC)** removes that situation. You write down what the infrastructure should look like in text files, keep them in Git, review changes like any other code, and let a tool make reality match the files. The environment becomes something you can read, diff, recreate and, when needed, throw away.

This course teaches IaC with two tools that read nearly the same language: **Terraform** (HashiCorp, now part of IBM) and **OpenTofu** (the open-source fork run under the Linux Foundation). This first lesson answers the questions that come before any syntax: what goes wrong with hand-built infrastructure, what "declarative" really means, where Terraform and OpenTofu sit among Ansible, Packer and GitOps tools, and why there are two of them. In the lab you provision the same small setup twice, once with a Bash script and once with a declarative configuration, and watch what happens when you run each again.

**The problem this lesson solves:** replacing environments that only exist as someone's memory and console history with descriptions that can be reviewed, repeated and recovered.

## 2. Prerequisites

- [C16-L05](../../16_Cloud_Fundamentals/lessons/L05_Cloud_Virtual_Machines_And_Cloud_Init_Bootstrapping.md): you have created a cloud VM and seen first-boot configuration. That shows what a "hand-built" server is.
- [C09-L02](../../09_Git/lessons/L02_The_Everyday_Loop_Status_Add_Commit_Log.md): you can commit and read a log. IaC lives in Git.
- A Linux shell with Docker Engine for the lab (the Docker commands are explained where used). Background on everything-as-code in general is taught in [C10-L07](../../10_DevOps_Fundamentals/lessons/L07_Infrastructure_Automation_And_Everything_As_Code.md); this lesson goes deeper on the tools.

**Self-check:**

1. A teammate says "I fixed it in the console, it works now." What information about that change exists afterwards? (Usually only the memory of the person who made it, and perhaps a provider audit log entry.)
2. What does it mean if a command is safe to run twice? (The second run leaves the system in the same state as the first and does no harm.)
3. Name two things Git gives you for text files that a console gives you for nothing. (History with authors and reasons; review by pull request; the ability to go back to a known version.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the failure modes of hand-built infrastructure: snowflake servers, configuration drift, undocumented changes and slow recovery.
2. Contrast declarative and imperative approaches and demonstrate idempotence by re-running both against partly changed infrastructure.
3. Distinguish provisioning, configuration management, image building and GitOps, and place Terraform, OpenTofu, Ansible, Packer and Argo CD/Flux on that map.
4. Explain the 2023 Terraform licence change (BSL), the OpenTofu fork (MPL 2.0, Linux Foundation, CNCF) and what each means for learners and employers.

## 4. Conceptual explanation

### 4.1 What goes wrong with hand-built infrastructure

Four failure modes recur in every team that builds by hand.

**Snowflakes.** A **snowflake server** is a machine whose configuration is unique because of how it was built and patched over time. Like a snowflake, no two are alike and none can be exactly reproduced. If it is lost, nobody can build its twin.

**Configuration drift.** **Drift** is the gap that opens between what you believe the infrastructure looks like and what it really looks like. A security group is opened "for five minutes" during an incident and stays open. A VM is resized in the console. Each change is small and reasonable; together they make the environment unknowable.

**Click-ops.** **Click-ops** is building infrastructure by clicking in a web console. A console is excellent for exploring. It is a poor way to *record* a change, because a click leaves no reviewable text, no reason and no easy way to repeat it.

**Slow recovery.** The **recovery time** after losing an environment is the time to rebuild it. For a hand-built system it is dominated by discovery: working out what was there. A system described as code can be rebuilt by running the description, and the recovery time becomes a number you can measure and rehearse.

### 4.2 Desired state, convergence and idempotence

IaC tools are built around three ideas.

**Desired state** is a description of what should exist: "there is a network called `brewbase-net`, a file `site/conf/brewbase.conf` with this content". It says nothing about the steps.

**Convergence** is the tool's job of moving the real world toward the desired state. It reads the real state, compares it with the description and does only the work needed to close the gap.

**Idempotence** means that applying the same description repeatedly gives the same result: after the first run the second run changes nothing. A description that is already satisfied leads to "no changes". This is what makes it safe to run IaC often, on a schedule, or after a failure.

### 4.3 Imperative versus declarative

An **imperative** approach lists *steps*: "create directory, append a line, create network". A Bash script is the typical example. It is easy to write and easy to understand on the first day, but it carries hidden assumptions: the directory does not exist yet, the network does not exist yet, this is the first run. Run it a second time and `mkdir` fails, the appended line is duplicated, and `docker network create` reports a conflict. To make a script safe to re-run you must add a check around every step, and the number of checks grows faster than the number of resources.

A **declarative** approach lists the *end result* and leaves the steps to the tool. Terraform and OpenTofu are declarative: you write that a network with that name should exist, and the tool decides whether to create it, change it or do nothing. Re-running is safe by design.

Declarative does not mean "no ordering". Resources can depend on one another (a container needs its network). The tool works out the order from references in your description (taught in [C13-L03](L03_Resources_Data_Sources_Dependencies_And_Meta_Arguments.md)).

### 4.4 Mutable versus immutable, pets versus cattle

A **mutable** server is changed in place: patch it, edit its config, restart it. Over time it drifts toward being a snowflake. An **immutable** server is never changed after it is created. To change it you build a new one from an updated image or description and replace the old one. Immutable infrastructure makes drift impossible to accumulate, at the price of needing a fast, reliable way to build.

The same idea is told as **pets versus cattle**. A pet has a name, is nursed back to health when ill, and the team grieves its loss. Cattle are numbered, identical, and replaced when something is wrong. IaC works best when most of your fleet is cattle. Some things are unavoidably pets (a primary database); IaC still helps you describe them and recreate them from backup.

### 4.5 The map: four jobs, different tools

People mix up four different jobs. Keep them apart.

| Job | Question it answers | Typical tools |
|---|---|---|
| **Provisioning** | Which cloud resources exist (networks, VMs, databases, DNS)? | Terraform, OpenTofu, Pulumi, CloudFormation, Bicep |
| **Configuration management** | What is installed and configured *inside* a machine? | Ansible (course C14), Puppet, Chef, Salt |
| **Image building** | What does the machine image contain before it ever boots? | Packer, cloud image builders, container builds (C12) |
| **GitOps** | What keeps a running Kubernetes cluster equal to what Git says? | Argo CD, Flux (course C15) |

They combine. A pipeline might use Packer to bake an image, Terraform or OpenTofu to create the VMs and network from that image, Ansible for the small amount of configuration left, and Argo CD to keep the applications on the cluster in line with Git. The boundaries are not hard: Terraform can run scripts, Ansible can create cloud resources. The *centre of gravity* of each tool is what matters when you choose.

### 4.6 Benefits beyond automation

Typing less is the smallest benefit. The larger ones:

- **Review.** A change to infrastructure becomes a pull request with a plan attached. Two people look at it before it happens.
- **Audit trail.** Git history shows who changed what, when and why.
- **Reuse.** A tested definition of "a web service with a health check" is used for ten services.
- **Disaster recovery.** Rebuild is a command, not an archaeology project.
- **Consistency across environments.** Dev, staging and production differ only in documented inputs.

### 4.7 Terraform, OpenTofu and the licence change

Terraform was created by HashiCorp and released as open source under the Mozilla Public License 2.0 (MPL). On 10 August 2023 HashiCorp moved Terraform and its other products to the **Business Source License (BSL) 1.1**, which is source-available but restricts use in products that compete with HashiCorp's own offerings. Versions up to 1.5.x stayed under MPL. The community response was a fork, first called OpenTF and then **OpenTofu**, which began from the last MPL code and is hosted by the **Linux Foundation**. In April 2025 OpenTofu was accepted into the **Cloud Native Computing Foundation (CNCF)** as a sandbox project. OpenTofu keeps the **MPL 2.0** licence. In February 2025 IBM completed its acquisition of HashiCorp, so Terraform is now an IBM-owned product.

What that means in practice (these facts were current when this lesson was written; check them again before an important decision):

| | Terraform | OpenTofu |
|---|---|---|
| Binary | `terraform` | `tofu` |
| Licence | BSL 1.1 (versions after 1.5.x) | MPL 2.0 |
| Governance | HashiCorp (IBM) | Linux Foundation; CNCF sandbox project |
| Default registry | registry.terraform.io | registry.opentofu.org |
| Language and workflow | HCL, `init`/`plan`/`apply` | The same, with its own additions |
| Examples of unique features | HCP Terraform, Stacks | Client-side state and plan encryption; early variable evaluation |

For a learner the consequence is mild. The two tools share the core language, the same state format and nearly the same commands. A configuration that avoids each tool's unique features runs on both. Where they differ, this course says so. For an employer, the BSL does not stop a company from using Terraform for its own infrastructure; it matters most to vendors who build products on top of it. Many job postings still say "Terraform" and treat OpenTofu as the same skill, and some name both.

**What changed:** older tutorials say "Terraform is open source". That is true only for versions up to 1.5.x. Also, **Terraform Cloud** was renamed **HCP Terraform** in 2024; it offers a free tier (500 managed resources at the time of writing) for state storage and remote runs. Other backends, including a plain local file, are free and are used in this course (taught in [C13-L07](L07_Remote_State_Locking_And_Team_Workflows.md)).

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Infrastructure as code | Infrastructure described in version-controlled text and applied by a tool | A script that happens to call cloud commands |
| Desired state | The end result you declare | A list of steps |
| Idempotent | Re-running leaves the same result; the second run changes nothing | "Does not fail" (a script can fail safely yet not be idempotent) |
| Drift | Real infrastructure differs from the description or the last known state | A bug in the tool |
| Immutable infrastructure | Replace instead of modify | Read-only disks |
| Provider (preview) | The plugin that talks to one platform's API (taught in L02) | A cloud vendor |
| BSL | Source-available licence with use restrictions | Open source |

## 5. Architecture and working principles

Every declarative IaC tool runs the same loop, however different the platforms underneath. The loop has four inputs and one output.

```mermaid
%% C13-D01 Provisioning, configuration, images and GitOps: who does what
flowchart TB
    git[("Git repository: the source of truth")]
    subgraph img["Image building (Packer, container builds)"]
        i1["Builds a VM image or container image with software baked in"]
    end
    subgraph prov["Provisioning (Terraform, OpenTofu)"]
        p1["Creates networks, VMs, databases, DNS from the image and declared inputs"]
    end
    subgraph conf["Configuration management (Ansible)"]
        c1["Adjusts what is inside a running machine"]
    end
    subgraph gitops["GitOps (Argo CD, Flux)"]
        g1["Keeps a Kubernetes cluster equal to the manifests in Git"]
    end
    git --> i1
    git --> p1
    git --> c1
    git --> g1
    i1 -->|"image ID"| p1
    p1 -->|"hosts and addresses"| c1
    p1 -->|"cluster endpoint"| g1
```

*Figure 1. Four jobs that are often confused, and what each hands to the next. Git feeds all of them.*

1. Git holds the description for every layer. Nothing should be applied that is not in Git.
2. Image building produces an artefact, such as a VM image ID or a container image digest.
3. Provisioning consumes that ID and creates the infrastructure around it, and produces addresses and endpoints.
4. Configuration management and GitOps use those outputs to adjust the inside of machines or the contents of a cluster.

**Alt text:** Four boxes labelled image building, provisioning, configuration management and GitOps are fed by one Git repository; image IDs flow to provisioning, and provisioning outputs flow to configuration management and GitOps.

### 5.1 What a declarative tool does on every run

Inside Terraform and OpenTofu the loop is:

1. **Read the description** (your `.tf` files) and build a graph of resources and their dependencies.
2. **Read the recorded state**, the tool's record of what it created last time (taught in [C13-L06](L06_Understanding_And_Managing_State.md)).
3. **Refresh** by asking each platform's API what really exists now.
4. **Compare** description and reality and compute a **plan**: the list of creates, changes and deletes needed.
5. **Apply** the plan (only after a human or a pipeline approves it) by calling the APIs in dependency order.

Step 4 is what a script lacks. A script says "do X". A declarative tool first says "here is the difference; this is what I would do", lets you read it, and does the work only if you agree. That review point is the reason IaC supports pull-request workflows.

### 5.2 Where Terraform and OpenTofu stop

They manage **API objects**: anything a platform exposes through an API and a provider plugin. They are poor at things with no stable API or with continuous behaviour, such as "keep this process alive" or "tune this kernel setting on a running machine". That is why configuration management, images and orchestrators exist alongside them.

## 6. Real-world engineering examples

**Example 1: the staging that nobody can copy.** A team of eight wants a third environment for load tests. Staging has forty hand-made resources. Rebuilding by reading the console takes three days and the copy behaves differently from the original. After the team imports staging into IaC (the technique is taught in [C13-L08](L08_Import_Refactoring_And_Drift.md)), a new environment is a new variable file and takes minutes. The gain is not speed; it is that the copy is *the same* by construction.

**Example 2: the five-minute firewall rule.** During an incident an engineer opens SSH to the whole internet "for five minutes". Nobody closes it. With IaC and a scheduled `plan`, the rule shows up as a difference the next morning: the code says the port is closed, reality says it is open. The tool reports the drift and the team decides whether to revert it or adopt it.

**Example 3: a licence question in a procurement review.** A company's legal team asks whether Terraform's BSL licence affects them. The platform team answers in two parts: using Terraform to manage the company's own infrastructure is permitted; building a product that competes with HashiCorp's is where the restriction bites. They also note OpenTofu as an MPL-licensed alternative that reads the same configurations, and record in an architecture decision which tool is the standard and why. (Illustrative scenario; the real answer depends on the licence text and legal advice, not on this course.)

## 7. Technical demonstration

All commands are for Ubuntu 24.04 with Docker Engine. The demo uses a throwaway directory `~/c13-demo01`.

### 7.1 The imperative way, run twice

```bash
mkdir -p ~/c13-demo01 && cd ~/c13-demo01
printf '%s\n' 'mkdir site' 'echo "listen_port=8080" >> site/brewbase.conf' 'docker network create c13-demo01-net' > build.sh
bash build.sh; echo "exit=$?"
bash build.sh; echo "exit=$?"
cat site/brewbase.conf
```

Expected (the network ID differs):

```text
8d1c... (network ID)
exit=0
mkdir: cannot create directory 'site': File exists
Error response from daemon: network with name c13-demo01-net already exists
exit=1
listen_port=8080
listen_port=8080
```

What this shows: the second run fails halfway, yet it also changed something (a duplicated line). A failure that leaves a half-modified system is worse than a clean failure. Clean up with `docker network rm c13-demo01-net`.

### 7.2 The declarative way: a first look at HCL

This is the same intent as a Terraform/OpenTofu configuration. You do not need to learn the syntax yet; read it as "a file named this, with this content; a network named this".

```hcl
resource "local_file" "conf" {
  filename = "${path.module}/site/brewbase.conf"
  content  = "listen_port=8080\n"
}

resource "docker_network" "net" {
  name = "c13-demo01-net"
}
```

The first `plan` for a configuration like this reads (shortened):

```text
Terraform will perform the following actions:

  # docker_network.net will be created
  + resource "docker_network" "net" { ... }

  # local_file.conf will be created
  + resource "local_file" "conf" { ... }

Plan: 2 to add, 0 to change, 0 to destroy.
```

Run `apply` again straight afterwards and the tool says `No changes. Your infrastructure matches the configuration.` Delete the file by hand and run `plan`: the tool proposes to add exactly that one file. That behaviour, not the syntax, is the lesson. The full commands and the lab files are in the lab below; the real workflow is taught in [C13-L02](L02_First_Configuration_With_Terraform_And_OpenTofu.md).

### 7.3 Which tool is installed?

```bash
terraform version
tofu version
```

```text
Terraform v1.16.7
on linux_amd64
```

OpenTofu prints `OpenTofu v1.12.12` in the same style. If a command is "not found", install the tool (C13-L02 shows two installation methods) or use only the one you have: everything in this lesson's lab works with either.

## 8. Hands-on lab

**Lab C13-LAB01: Script versus declaration.** Full instructions, scripts and the `check.sh` validator are in [`labs/LAB01_Script_Versus_Declaration/`](../labs/LAB01_Script_Versus_Declaration/README.md).

- **Objective:** build the same three resources with a script and with a declaration; re-run and damage both; record which converges.
- **Environment and cost:** local Docker and local files; free.
- **Tools:** Docker Engine, Terraform 1.16.x or OpenTofu 1.12.x.
- **Validation:** `bash check.sh` prints `PASS`/`FAIL` lines.
- **Cleanup:** `bash cleanup.sh`; verify with `docker network ls | grep c13-lab01`.

## 9. Common mistakes and troubleshooting

- **Treating a script as IaC.** A shell script that calls `aws` or `az` commands is automation, not IaC, unless it can be re-run safely and reports differences. Ask: what happens on the second run, and what happens if someone changed one thing by hand?
- **Keeping the console open "just to fix this one thing".** Each manual fix reintroduces drift. Make the fix in code, or record the console change as a ticket to be turned into code the same day.
- **Believing declarative means "no thinking about order".** Dependencies are real. They are mostly inferred from references (lesson C13-L03), but missing ones cause failures that look random.
- **Assuming the tool knows about things it did not create.** A declarative tool manages only what is in its description and record. A resource created outside the tool is invisible to it until you import it (C13-L08).
- **Mixing up the four jobs.** Using Terraform to install packages on a VM, or Ansible to maintain a hundred cloud networks, works until it does not. Use each tool for its centre of gravity.
- **Treating the licence debate as a reason to avoid IaC.** The tool choice matters far less than having IaC at all. Pick one, write down why, and keep the configurations portable between the two where you can.
- **Secrets in code.** The first temptation in a new IaC repository is to paste a password into a file. Do not commit secrets; lesson C13-L04 shows how to pass them in, and C13-L06 explains why they can still end up in state.

**Debugging procedure for "my IaC and reality disagree":** run the tool's plan and read it; check who or what changed the real object (provider audit log, console history); decide whether the code or reality is right; then fix the code and apply, or revert reality. Never "fix" by editing the record by hand unless you know why (C13-L06).

## 10. Best practices

- **Everything that can be described is described.** Start with the resources that are painful to recreate or that cause outages when they drift: networks, firewall rules, DNS, identities.
- **Review every infrastructure change** through a pull request that shows the plan. The plan is the diff for infrastructure.
- **Keep environments cattle.** Prefer replacing to patching, and rehearse a rebuild so the recovery time is a measured number.
- **Separate the jobs.** Bake what rarely changes into images, provision with Terraform or OpenTofu, configure the small remainder, and let GitOps run workloads on Kubernetes.
- **Write down the tool choice.** Record in an architecture decision why the team uses Terraform or OpenTofu, which versions, and what would trigger a change.
- **Pin versions** of the tool and of providers so that a run next month behaves like a run today (taught in C13-L02).
- **Use the console to look, not to change.** Read-only console access for most people is a good default.

## 11. Knowledge check

Answers and explanations are in [`exercises/L01_answers.md`](../exercises/L01_answers.md).

1. (Multiple choice) Which statement best describes **configuration drift**?
   a) A script that fails halfway; b) The gap between the described infrastructure and what really exists; c) A provider API changing its version; d) A server running out of disk space.
2. (Multiple choice) Which tool's centre of gravity is *building images* before machines boot?
   a) Ansible; b) Terraform; c) Packer; d) Argo CD.
3. (Conceptual) Explain why running a Bash `mkdir` and `docker network create` script a second time can leave a system *worse* than a clean failure, and what property a declarative tool has instead.
4. (Scenario) Brewbase's production firewall allows port 22 from anywhere because someone opened it during an outage last month. The Git repository says the port is closed. Describe how an IaC workflow would reveal this and what two choices the team has.
5. (Conceptual) A colleague says "Terraform is open source, so we can use it for anything." Correct this in three sentences, covering the licence, the fork and the practical effect for a company that only manages its own infrastructure.
6. (Multiple choice) Which pairing is correct? a) Terraform - keeps a Kubernetes cluster equal to Git; b) Argo CD - provisions cloud networks; c) Ansible - configures software inside machines; d) Packer - applies a plan.
7. (Practical) You run a plan twice in a row with no changes in between, and the second plan shows `No changes`. Which property is this, and why does it matter for running the tool on a schedule?
8. (Scenario) A new hire asks whether to learn Terraform or OpenTofu first. Give a recommendation with two reasons and one thing to watch for.

## 12. Practical assignment

**Context.** Brewbase wants a developer sandbox: a directory `site/` with a configuration file and a Docker network. A teammate has written `build.sh` for it and says "it works". You will show that it is fragile and replace it with a declaration.

**Requirements.**

1. Run LAB01 (or equivalent) so that you have a script version and a declarative version of the same three resources.
2. Write `comparison.md` (at most one page) that contains: a table of behaviour (first run, second run, after a manual change); one paragraph placing Terraform/OpenTofu, Ansible, Packer and Argo CD on the four-jobs map for Brewbase; and one paragraph (at most 120 words) stating which tool you would standardise on and why, naming the licence facts that influenced you.
3. Put the declarative files and `comparison.md` in a Git repository with at least two commits (the configuration first, the comparison second). Do not commit `.terraform/` or state files (add a `.gitignore`).

**Acceptance criteria (testable).**

- `terraform plan -detailed-exitcode` (or `tofu plan ...`) in the configuration folder exits with 0 after apply.
- Deleting one managed file and re-applying restores it, and a further plan exits 0.
- `comparison.md` mentions all four tools and the words `BSL` and `MPL`.
- `git log --oneline` shows at least two commits and `git status` shows no `.terraform/` or `*.tfstate` tracked.

Hints are in [`exercises/L01_hints.md`](../exercises/L01_hints.md); the reference solution and marking notes are in [`exercises/L01_solution.md`](../exercises/L01_solution.md).

## 13. Lesson summary

- Hand-built infrastructure fails in four ways: snowflakes, drift, undocumented changes and slow recovery.
- IaC describes the desired state in version-controlled text; a tool converges reality toward it.
- Idempotence means a second run changes nothing, which is what makes frequent and scheduled runs safe.
- Imperative scripts list steps and assume a clean start; declarative tools list the end result and compute the steps.
- Provisioning (Terraform, OpenTofu), configuration (Ansible), images (Packer) and GitOps (Argo CD, Flux) are four jobs that combine.
- The benefits beyond automation are review, audit trail, reuse and faster disaster recovery.
- Terraform moved to the BSL in August 2023; OpenTofu is the MPL 2.0 fork under the Linux Foundation and CNCF; the two share most of the language, and this course teaches both.
- HCP Terraform is the renamed Terraform Cloud; it is optional, and free backends exist.

## 14. Further learning

Optional.

- **Terraform documentation** (HashiCorp): https://developer.hashicorp.com/terraform/docs
- **OpenTofu documentation** (OpenTofu, Linux Foundation): https://opentofu.org/docs/
- **OpenGitOps principles** (OpenGitOps, CNCF): https://opengitops.dev/ - a precise statement of the GitOps idea from section 4.5.
- **HashiCorp Terraform tutorials**: https://developer.hashicorp.com/terraform/tutorials
