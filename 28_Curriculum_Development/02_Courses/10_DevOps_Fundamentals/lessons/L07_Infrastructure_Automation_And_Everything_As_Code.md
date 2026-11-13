---
id: C10-L07
course: C10
module: C10-M3
title: Infrastructure automation and everything as code
level: beginner
type: concept
estimated_minutes: 90
prerequisites: [C10-L06]
environment: local
cost: "Free"
tools: ["Bash (Git Bash on Windows)", "Python 3.8 or newer (examples recorded with CPython 3.13.17)", "A text editor"]
diagrams: [C10-D07]
labs: []
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Infrastructure automation and everything as code

## 1. Lesson introduction

Brewbase has a server called `web-prod-01`. It was set up three years ago by an engineer who has since left. Nobody remembers every step: some of the settings came from a wiki page, some from a chat message, and a few were fixed by hand at night and never written down. It works. Everybody is afraid of it. When the disk fills up and the machine must be rebuilt, the team discovers that the wiki page and the running server disagree in at least a dozen places, and nobody knows which side is right.

A server like this is called a **snowflake**: unique, impossible to reproduce exactly, and risky to touch. This lesson is about how to stop making them. The answer is a family of practices that treat the setup of infrastructure, servers, networks, configuration, pipelines and even policies as **code**: written in files, kept in version control, reviewed, tested, and applied by tools instead of by hand.

You will learn what **infrastructure as code** (IaC), **configuration management** and **GitOps** are and what problem each solves. You will compare **mutable and immutable** infrastructure and the "pets versus cattle" metaphor, see how **environment parity** and **twelve-factor configuration** reduce deployment surprises, and, most practically, learn how to decide **which parts of a manual runbook to automate first**. The tools themselves are taught later: Terraform and OpenTofu in C13, Ansible in C14, Docker images in C12, GitOps with Kubernetes in C15 and policy as code in C21. This lesson is the map; those courses are the territory.

**The problem this lesson solves:** environments that are built by hand drift apart from each other and from any written record. When something breaks, you cannot tell what changed; when something is lost, you cannot rebuild it; and when you need a copy for testing, you cannot make one you trust.

## 2. Prerequisites

- C10-L06: continuous integration and delivery. The pipeline you met there delivers code; this lesson is about delivering and changing the platform the code runs on.
- Basic comfort in a shell: creating files, running scripts (C02 or C06 level).
- Git basics (C09): commit, branch, pull request.

**Self-check:**

1. What is a script? (A text file of commands that a computer runs in order.)
2. Why do we keep files in Git? (To record every change, who made it, and to be able to go back and review.)
3. What does "idempotent" mean? (An operation that gives the same result whether you run it once or many times. If you do not know yet, section 4.2 explains it.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain infrastructure as code, configuration management and GitOps, and the problem each solves.
2. Compare mutable and immutable infrastructure and the "pets versus cattle" operating models.
3. Describe how environment parity and twelve-factor configuration reduce deployment surprises.
4. Identify which parts of a manual runbook should be automated first and justify the order.

## 4. Conceptual explanation

### 4.1 Snowflake servers and configuration drift

A **snowflake server** is a machine whose configuration has been built up by hand over time and cannot be reproduced reliably. Its state lives in the machine itself and in the memory of the people who touched it.

The mechanism behind it is **configuration drift**: the gradual divergence of a system's real state from its intended state (or of several supposedly identical systems from each other). Drift is not caused by anyone being careless. It accumulates through reasonable actions: a hotfix applied at 2 a.m., a package upgraded on one server and not the other, a setting changed during an incident and forgotten, a manual change that fixed a problem but was never recorded.

Drift has three costs:

1. **Unreproducible failure.** The bug appears only on `web-prod-01` and nobody can recreate it elsewhere.
2. **Unsafe change.** Nobody knows what depends on the quirks, so every change is a gamble.
3. **Slow recovery.** Rebuilding means rediscovering the configuration, under pressure.

A manual **runbook** (a document of steps for a task) is better than nothing but has the same weakness as any hand process: people skip steps, mis-type, misread, and the document goes out of date. The practices below move knowledge out of the document and the person and into something a machine can run and compare.

### 4.2 Infrastructure as code: declarative and imperative

**Infrastructure as code (IaC)** means defining infrastructure in machine-readable files, kept in version control, and creating or changing the real infrastructure by running a tool on those files. The result is a repeatable, reviewable, testable process.

There are two styles, and it helps to know both:

- **Imperative:** you write the *steps*. "Create the network. Create the server. Install the package. Start the service." A shell script is imperative. You are responsible for handling the case where a step has already been done.
- **Declarative:** you write the *desired end state*. "There is one server of this size with this package installed and this service running." A tool compares what you declared with what exists and works out the steps. You are responsible for describing the state; the tool is responsible for how to reach it.

Both are legitimate. Declarative tools (Terraform and OpenTofu, Kubernetes manifests, many configuration management tools) are popular because they make the end state reviewable and make drift detectable: a tool can show the difference between what is declared and what exists.

A property worth understanding is **idempotence**: running the same operation once or many times leaves the system in the same state. `mkdir -p site` is idempotent: running it again changes nothing. `echo "listen 8080;" >> nginx.conf` is not: every run appends another line. Declarative tools are designed to be idempotent. In a shell script you must build idempotence in yourself, by checking before changing; you will see this in section 7.1.

(C13 owns the practice of Terraform and OpenTofu and the declarative workflow of plan, apply and state; here you only need the idea.)

### 4.3 Configuration management and image-based delivery

IaC tools are strong at *creating* infrastructure: networks, servers, databases. A second family of tools is strong at the *contents* of a machine: packages, files, users, services. These are **configuration management** tools (Ansible, Puppet, Chef, Salt and others; C14 teaches Ansible). They describe how a machine should be configured and bring it into that state, typically idempotently, and can be run again to correct drift.

A third approach avoids configuring running machines at all. **Image-based delivery** builds the whole machine image or container image in advance, with the software and configuration inside it, and deploys the image. When something must change, you build a new image and replace the old one. Container images (C12) are the most common form. The image is the artifact of the previous lesson: built once, versioned and promoted.

The three approaches complement each other. A common arrangement: IaC creates the network and the cluster; images contain the application; configuration management (or the platform) handles whatever is left on the hosts.

### 4.4 Mutable and immutable infrastructure; pets and cattle

**Mutable infrastructure** is changed in place: you log in or run a tool against the running server to upgrade a package or edit a file. Over time, each server's history diverges.

**Immutable infrastructure** is never modified after it is deployed. To change something, you build a new version (a new image), deploy new instances from it and remove the old ones. If you need to know what is on a server, you read the image version.

| | Mutable | Immutable |
|---|---|---|
| How a change is made | Modify the running server | Build a new image, replace the server |
| Drift | Likely, needs detection and correction | Eliminated by design (the server is never changed) |
| Rollback | Undo changes, which may be hard | Redeploy the previous image |
| Debugging a live server | Common | Discouraged; recreate or look at logs and metrics |
| Cost | Cheap to begin, expensive over time | Needs an image pipeline and good externalised state |

The **pets versus cattle** metaphor, popularised in the early 2010s, captures the same contrast in operating models. A **pet** has a name, is cared for individually, and is nursed back to health when ill: `web-prod-01`. **Cattle** are numbered, identical, and replaced when one is sick: `web-7f3a`, `web-92bc`. Treating servers as cattle requires that anything important (data, configuration) lives outside the individual server and that replacing one is cheap and automatic. The metaphor is a simplification, and it has limits: a database holds state and cannot be treated as casually as a web server, and some systems legitimately remain pets. The goal is not to have no pets, but to know which are which and to have as few as you can afford.

### 4.5 GitOps: Git as the source of truth

**GitOps** is an operating model in which the desired state of a system is stored declaratively in Git, and an automated process makes the real system match it. The OpenGitOps project states four principles, summarised here in our own words:

1. **Declarative:** the desired state is described as the end state, not a list of steps.
2. **Versioned and immutable:** the desired state is stored in a way that keeps history and prevents silent rewriting (Git is the usual choice).
3. **Pulled automatically:** software agents pull the desired state from the store, rather than a person or an outside pipeline pushing changes into the system.
4. **Continuously reconciled:** agents compare actual state with desired state continuously and correct differences.

The effect is that a change to production is a pull request to a repository: reviewed, approved, recorded, and revertible. The agent inside the environment does the work, so the pipeline does not need powerful credentials to production, and drift is corrected rather than merely detected. Kubernetes tools such as Argo CD and Flux implement this model (C15 teaches them).

GitOps is not magic. It requires that everything important is described declaratively, that secrets are handled separately and safely, and that people accept that manual changes will be overwritten. The last point is cultural: "I fixed it by hand" must become "I opened a pull request".

### 4.6 Policy as code (in one paragraph)

**Policy as code** writes rules, such as "no storage bucket may be public", "every service must have an owner label" or "images must come from our registry", in a machine-readable language, so that they are checked automatically on every change instead of in a review meeting. The rules live in Git, are tested, and run in the pipeline and in the platform. It extends the same idea to compliance and security, with the benefit that the evidence of the check is the pipeline log. C21 teaches the tools and the practice.

### 4.7 Twelve-factor configuration and environment parity

The **twelve-factor app** is a set of principles for building software that is easy to deploy and operate, written by developers at Heroku in about 2011 and later opened for community revision. Several of its factors bear directly on this lesson:

- **Config (factor III):** store configuration in the environment, not in the code. Anything that varies between deployments (database address, credentials, feature flags) is supplied at run time, so the same artifact runs everywhere.
- **Build, release, run (factor V):** keep the stages strictly separate; a release is a build combined with a config, and releases are immutable and versioned.
- **Dev/prod parity (factor X):** keep development, staging and production as similar as possible: the same kinds of backing services, the same versions, a short gap between writing code and deploying it.
- **Disposability (factor IX)** and **processes (factor VI):** processes start fast, stop gracefully and hold no important state locally, which is what makes them replaceable cattle.

**Environment parity** reduces surprises because bugs that appear only in production usually come from differences: a different database version, a missing environment variable, a different operating system, data volumes a thousand times larger. If every environment is created from the same code, differences are explicit parameters (size, count, address) rather than accidents. It does not have to be perfect: production may be bigger and have real data. The aim is that differences are known, small and recorded in code.

### 4.8 Automate toil first: frequency, pain, risk

You cannot automate everything at once, and not everything is worth automating. A useful working definition of **toil**, adapted from the Google SRE book, is operational work that is manual, repetitive, automatable, tactical, produces no lasting value, and grows with the size of the service (C22 covers it in depth). Toil is what automation should target first.

To choose between candidates, score each step of your runbooks on three scales, and multiply:

- **Frequency:** how often is it done? (times per month)
- **Pain:** how long does it take, how tedious or error-prone is it? (1 low to 5 high)
- **Risk:** what is the damage if it goes wrong? (1 low to 5 high)

**Priority = frequency × pain × risk.** A step done thirty times a month with moderate pain and low risk may outrank a rare, painful one, because the total hours and the total chances of error are large. The score is a conversation starter, not a verdict. Two adjustments keep it honest:

- A rare but high-risk, high-pain step (restore a database from backup, rotate a key) may be worth automating, or at least rehearsing, even though its score is low, because the cost of doing it wrong for the first time during an incident is huge. Use judgement and mark such steps as "must be rehearsed".
- Automating a bad process just makes the bad process faster (C10-L02). Remove steps that should not exist before you script them.

Order the automation by score, start with something small, and review the effect: hours saved, errors avoided, and whether the automation itself is reliable and understood by the team.

## 5. Architecture and working principles

### 5.1 The ladder from runbook to reconciliation

Teams rarely jump from a wiki page to a GitOps platform. They climb a ladder, and each rung reduces a class of problems. The diagram shows the four rungs.

```mermaid
%% C10-D07 From runbook to code (manual, scripted, declarative, reconciled)
%% Used in: C10-L07. Alt text: Four steps on a ladder of automation: a manual runbook followed by a person, a script that a person runs, a declarative description of the desired state that a tool applies, and a reconciled state where a controller continuously compares Git with reality and corrects drift. Each step lowers the chance of drift and raises the need for review and tests.
flowchart LR
    M["1. Manual runbook<br/>a person follows steps<br/>drift likely, no record"]
    S["2. Scripted<br/>a person runs a script<br/>repeatable, still run by hand"]
    D["3. Declarative<br/>desired state in files in Git<br/>a tool plans and applies"]
    R["4. Reconciled<br/>a controller keeps comparing<br/>Git with reality and corrects drift"]
    M -->|"automate the most frequent,<br/>painful, risky steps first"| S
    S -->|"describe the end state,<br/>not the steps"| D
    D -->|"pull and reconcile<br/>continuously (GitOps)"| R
    R -.->|"incident or drift found:<br/>fix the code, not the server"| D
```

*Figure C10-D07. From runbook to code: four rungs of automation, and the loop back when drift is found.*

How to read it:

1. **Manual runbook.** A person follows written steps. It is cheap to start and easy to skip steps or let the document rot. Drift is likely and there is no record beyond the document.
2. **Scripted.** The steps are in a script that a person runs. The result is repeatable if the script is idempotent and the person runs it; changes are now in version control and can be reviewed.
3. **Declarative.** The desired end state is in files. A tool plans the difference between the declared and the real state and applies it, so drift can be seen and the effect of a change previewed.
4. **Reconciled.** A controller inside the environment continuously compares Git with reality and corrects the difference (GitOps). Manual changes are reverted unless they are made through Git.
5. **The dotted loop.** When an incident or drift is found, the fix goes into the code and flows down again. Fixing the server by hand puts you back on rung 1.

*Alt text: Four steps on a ladder of automation: a manual runbook followed by a person, a script that a person runs, a declarative description of the desired state that a tool applies, and a reconciled state where a controller continuously compares Git with reality and corrects drift. Each step lowers the chance of drift and raises the need for review and tests.*

A team does not need rung 4 everywhere. A rarely changed internal tool may be perfectly well served by a script on rung 2. What matters is that every system is on a rung chosen deliberately, and that the most important systems are not on rung 1.

### 5.2 The reconciliation loop

Rung 4 is built on a simple idea, the **reconciliation loop** (also called a control loop), which you will meet again in Kubernetes:

1. Read the **desired state** (from Git).
2. Observe the **actual state** (from the system).
3. Compute the difference.
4. Act to reduce the difference.
5. Repeat, forever.

A thermostat works the same way: desired temperature, actual temperature, switch the heating on or off, repeat. The loop is **level-triggered**, not event-triggered: it does not rely on being told that something changed, it simply keeps comparing. That is why it also repairs changes made behind its back. Section 7.3 shows a ten-line version.

### 5.3 Where state and secrets go

"Everything as code" has two limits that are frequent sources of mistakes.

- **State that must survive.** Cattle can be replaced because nothing important lives on them. Databases, uploaded files and queues hold state, so they live on durable, backed-up storage or managed services, and replacing the compute does not replace the data. Describing a database in code creates it; it does not back it up.
- **Secrets.** Passwords, keys and tokens must not be stored in plain text in Git. The code refers to a secret by name; the value comes from a secrets manager or an encrypted mechanism supplied at run time. C21 covers this in detail. A repository that holds a credential should be treated as compromised, and the credential rotated.

### 5.4 Testing infrastructure code

Infrastructure code is code and deserves checks in the same pipeline as application code (L06):

- **Format and static checks** (linting): fast, run on every change.
- **Plan or dry run:** show what would change without changing it; attach the output to the pull request so a reviewer sees the effect.
- **Policy checks:** automated rules (section 4.6).
- **Apply to a test environment** created from the same code, then check that it works; destroy it afterwards.
- **Drift detection:** a scheduled comparison between declared and actual state, alerting when they differ.

### 5.5 Applying the ladder to Brewbase

Brewbase has `web-prod-01` built by hand (rung 1), a deployment script that copies archives (rung 2), and wants to move the platform to a state where a new environment is created from code. A sensible path:

1. Write the existing runbook down accurately by following it on a fresh machine; fix the places where it is wrong. (This alone often reveals the drift.)
2. Score the steps (section 4.8) and script the top few as idempotent scripts, kept in Git.
3. Move provisioning into declarative IaC and the application into an image that the pipeline builds once.
4. Create a staging environment from the same code, with different parameters only, and compare it with production.
5. Introduce reconciliation for the most important environment; make manual change a policy breach, with a break-glass route for emergencies that is audited and followed by a pull request.

Each step delivers value by itself, and none of them needs to wait for the next.

## 6. Real-world engineering examples

These are illustrative scenarios, not accounts of any named company.

### 6.1 The rebuild that exposed the snowflake

A retailer's only application server failed. The team restored it from a backup, but the service did not come back: an environment variable set by hand two years earlier was not in the backup, and a patched library had been replaced by the restore with an older version. It took eleven hours to find. Afterwards they wrote the configuration as code and rebuilt the server from it, twice, in a test environment, until the two builds matched. The next failure, nine months later, took forty minutes to recover from. (The times are illustrative.)

### 6.2 Replacing, not repairing

A team ran thirty web servers from one image. When a security patch was released, they built a new image, started ten servers from it, checked the metrics, then replaced the other twenty over an hour. There was no server where "the patch failed halfway", because no server was patched in place. When the new image had a defect, rollback was to start servers from the previous image, which was still in the registry. This is the practical meaning of immutable infrastructure.

### 6.3 GitOps and the 'quick fix'

A platform team moved a cluster to reconciliation. In the first week an engineer changed a setting directly in the cluster to fix an incident; ten minutes later the controller reverted it and the incident restarted. The engineer was annoyed, and the team realised the process lacked a fast, safe route to change. They added an emergency path: a pull request with a single required reviewer and a pipeline that completes in minutes, plus a documented break-glass procedure that disables reconciliation for one namespace with an audit entry and an automatic expiry. The tool had not been wrong; the process had been incomplete.

### 6.4 The automation that nobody trusted

A team scripted its server build, but the script was written by one person, ran only from her laptop, and failed in different ways each time. The team went back to doing the steps by hand. The lesson was not that automation fails; it was that automation is itself software. It needs review, tests, a shared place to run, logs and an owner.

## 7. Technical demonstration

Three small demonstrations: idempotence, ranking a runbook by priority, and a reconciliation loop. All use Bash and Python 3 and need no installation. Run them in an empty scratch folder.

### 7.1 Idempotent or not

```bash
mkdir -p ~/c10-l07-demo && cd ~/c10-l07-demo
cat > setup_manual.sh <<'EOF'
#!/usr/bin/env bash
# Imperative and NOT idempotent: appends every time it runs.
set -euo pipefail
mkdir -p site
echo "listen 8080;" >> site/nginx.conf
echo "worker_processes 2;" >> site/nginx.conf
EOF
bash setup_manual.sh; bash setup_manual.sh
cat site/nginx.conf
```

```text
listen 8080;
worker_processes 2;
listen 8080;
worker_processes 2;
```

Running the script twice duplicated the settings. A server configured this way gets different results depending on how many times someone ran the step. Now the idempotent version, which describes the desired content and changes only what differs:

```bash
rm -f site/nginx.conf
cat > setup_idem.sh <<'EOF'
#!/usr/bin/env bash
# Idempotent: compare with the desired content, change only if different.
set -euo pipefail
mkdir -p site
desired=$'listen 8080;\nworker_processes 2;'
if [ -f site/nginx.conf ] && [ "$(cat site/nginx.conf)" = "$desired" ]; then
  echo "unchanged"
else
  printf '%s\n' "$desired" > site/nginx.conf
  echo "changed"
fi
EOF
bash setup_idem.sh; bash setup_idem.sh; bash setup_idem.sh
cat site/nginx.conf
```

```text
changed
unchanged
unchanged
listen 8080;
worker_processes 2;
```

What to notice: the first run reports `changed`, later runs `unchanged`, and the file is the same each time. `$'...\n...'` is Bash's way of writing a string with a newline; `$(cat file)` reads the file; `set -euo pipefail` stops on errors, unset variables and failed pipes. The pattern **check, then change, then report** is what declarative tools do for you at scale. (These commands were run in Git Bash on Windows; the first `rm -f` removes the file from the previous experiment.)

### 7.2 Rank a runbook by frequency × pain × risk

```bash
cat > priority.py <<'EOF'
import csv
import io

DATA = """step,frequency,pain,risk
Create a server from the wiki page,4,5,4
Copy the release archive to production,20,2,4
Restart the orders-api service,15,1,2
Rotate the database password,1,3,5
Add a customer to the support portal,30,2,1
"""
rows = list(csv.DictReader(io.StringIO(DATA)))
for r in rows:
    r["score"] = int(r["frequency"]) * int(r["pain"]) * int(r["risk"])
for r in sorted(rows, key=lambda r: r["score"], reverse=True):
    print(f"{r['score']:4d}  {r['step']}")
EOF
python3 priority.py      # python on Windows Git Bash
```

```text
 160  Copy the release archive to production
  80  Create a server from the wiki page
  60  Add a customer to the support portal
  30  Restart the orders-api service
  15  Rotate the database password
```

Check one by hand: 20 × 2 × 4 = 160, so copying the release archive tops the list: it is frequent and risky. "Create a server from the wiki page" scores 4 × 5 × 4 = 80, rarer but very painful, and it is the one that builds the snowflakes, so many teams would automate it early despite the score. **Rotate the database password** scores lowest (15) but a wrong rotation can take the service down; this is the "rare but high-risk" case that you rehearse or automate by judgement. The score ranks candidates; it does not make the decision.

### 7.3 A reconciliation loop in thirty lines

This program keeps a folder, `actual`, equal to a dictionary, `DESIRED`, that stands in for the files in Git. It first brings the state into line, then something "changes production by hand", and the loop repairs it.

```bash
cat > reconcile.py <<'EOF'
import os

DESIRED = {"orders-api": "2.14.0", "inventory-api": "1.9.2", "web": "3.3.1"}
STATE = "actual"


def read_actual():
    out = {}
    for name in os.listdir(STATE):
        with open(os.path.join(STATE, name)) as f:
            out[name] = f.read().strip()
    return out


def write(name, version):
    with open(os.path.join(STATE, name), "w") as f:
        f.write(version + "\n")


def reconcile():
    now = read_actual()
    for name, version in DESIRED.items():
        if now.get(name) != version:
            print(f"drift: {name} is {now.get(name)!r}, desired {version!r} -> fixing")
            write(name, version)
    for name in set(now) - set(DESIRED):
        print(f"drift: {name} is not in Git -> removing")
        os.remove(os.path.join(STATE, name))
    if read_actual() == DESIRED:
        print("in sync")


os.makedirs(STATE, exist_ok=True)
print("first pass")
reconcile()
write("orders-api", "2.13.9")    # someone changes production by hand
write("debug-tool", "0.1")       # and installs something that is not in Git
print("after a manual change")
reconcile()
print("next pass")
reconcile()
EOF
python3 reconcile.py
```

```text
first pass
drift: orders-api is None, desired '2.14.0' -> fixing
drift: inventory-api is None, desired '1.9.2' -> fixing
drift: web is None, desired '3.3.1' -> fixing
in sync
after a manual change
drift: orders-api is '2.13.9', desired '2.14.0' -> fixing
drift: debug-tool is not in Git -> removing
in sync
next pass
in sync
```

The loop does not care *how* the state differs, only that it does. The last pass changes nothing, which is idempotence again. A real controller runs this on a timer or on events, against real APIs, and has to handle failures and partial progress, but the shape is the same. Delete the `actual` folder when you are done.

## 8. Hands-on lab

This lesson has **no lab**, by design: it is a concept lesson, and the tool practice belongs to C12 (images), C13 (Terraform and OpenTofu), C14 (Ansible) and C15 (GitOps). Instead, work through the three demonstrations in section 7 yourself, change the data in 7.2 to a runbook you know, and complete the practical assignment, which asks you to rank a runbook and write two idempotent steps.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A script run twice breaks the system | It is imperative and not idempotent | Check before changing; use `mkdir -p`, `ln -sf`, compare content; or use a declarative tool |
| The code says one thing, the server another | Manual changes (drift) | Detect drift on a schedule; correct it from code; treat a manual change as a bug to be written into code |
| A secret is in Git | Convenience | Rotate the secret immediately; use a secrets manager or run-time injection; add secret scanning |
| "Immutable" servers are patched by hand | Habit or an urgent incident | Build a new image and replace; if urgent, patch and then rebuild the image the same day |
| Production and staging behave differently | Environments built separately, parity lost | Create both from the same code; make differences explicit parameters; compare regularly |
| Everything is automated but nobody understands it | Automation as a black box | Document, review, pair; keep tools few; make the automation part of the team's normal work |
| Team automates the easiest task, not the best one | No prioritisation | Score by frequency × pain × risk; review the score with the people who do the work |
| Reconciliation reverts an emergency fix | No fast route through Git | Create an emergency pull request path and an audited break-glass procedure |
| Data lost when a server was replaced | State stored on the instance | Move state to durable storage or a managed service; test restore |
| "We have IaC" but plans never match reality | Resources created outside the code | Import or remove them; restrict console write access; drift detection |

## 10. Best practices

1. **Treat infrastructure as code:** in version control, reviewed through pull requests, tested in a pipeline, applied by a tool.
2. **Prefer declarative descriptions** where a good tool exists; where you script, make every step idempotent (check, then change).
3. **Replace rather than repair** where you can: build a new image and swap; keep a short list of pets and know why they are pets.
4. **Keep configuration out of the artifact** and out of the code; supply it at run time from the environment or a config service.
5. **Create every environment from the same code**; make the differences explicit parameters and review them.
6. **Never put secrets in Git.** Use a secrets manager or injection at run time; rotate any secret that has been committed.
7. **Keep state on durable storage, with tested restores.** Code that creates a database is not a backup.
8. **Detect drift on a schedule** and treat a manual production change as a defect to be written into code.
9. **Prioritise automation by frequency × pain × risk**, rehearse rare high-risk steps, and remove steps that should not exist before scripting them.
10. **Give emergencies a fast, audited route through the code** (an emergency pull request or a break-glass procedure) so that people do not bypass the system.

## 11. Knowledge check

Answers in `exercises/L07_answers.md`.

1. **(Multiple choice)** Which best describes configuration drift?
   a) A server running slowly because of high load
   b) The gradual divergence between a system's real state and its intended state, or between supposedly identical systems
   c) A change in network latency over time
   d) A failed deployment

2. **(Conceptual)** Explain the difference between declarative and imperative infrastructure definitions with one example each. Why does a declarative style make drift easier to detect?

3. **(Multiple choice)** A script contains `echo "export MODE=prod" >> ~/.profile`. What is wrong with running it twice, and what is the property called that it lacks?
   a) It fails the second time; atomicity
   b) It adds a duplicate line each run; idempotence
   c) It deletes the file; durability
   d) It needs root; least privilege

4. **(Conceptual)** Compare mutable and immutable infrastructure on how changes are made, how drift arises and how rollback works. State one precondition for immutable infrastructure.

5. **(Scenario)** A team moves a cluster to GitOps reconciliation. During an outage an engineer edits a setting by hand, and ten minutes later it is reverted. Explain why it happened and what the team should add to its process.

6. **(Conceptual)** List the four OpenGitOps principles in your own words and say which one makes drift correct itself.

7. **(Scenario)** Which twelve-factor principles are broken when a team compiles a different artifact for each environment and stores the production database password in a file in the repository? Name the factor for each and give the fix.

8. **(Practical)** Score these runbook steps by frequency × pain × risk and give the order: (a) restart a service: 20 per month, pain 1, risk 2; (b) rebuild a test environment: 2 per month, pain 5, risk 2; (c) rotate a key: 1 per month, pain 3, risk 5. Then say which one you would still rehearse or automate despite its score, and why.

9. **(Practical)** Write a Bash snippet that makes sure the line `MODE=prod` is in a file `app.env`, adding it only if it is not already there, and say what it prints on the first and second run.

## 12. Practical assignment

**Scenario.** Brewbase's release and support runbook has nine manual steps. The engineering manager has time to automate three. You advise which, and you prove you can write the first kind of automation: an idempotent step.

**The runbook (data):**

| # | Step | Times per month | Minutes each | Notes |
|---|---|---|---|---|
| 1 | Create a VM for a new test environment | 3 | 45 | Wrong size chosen twice last quarter |
| 2 | Install packages on the VM from a wiki page | 3 | 30 | Packages missed three times |
| 3 | Copy the release archive to production and unpack it | 16 | 10 | Wrong version copied once |
| 4 | Edit the NGINX config by hand for a new store hostname | 6 | 15 | A typo caused a 20-minute outage once |
| 5 | Restart services in the right order after a release | 16 | 5 | Wrong order caused errors twice |
| 6 | Add a new engineer's SSH key to servers | 4 | 20 | An old key was never removed |
| 7 | Rotate the database password | 0.33 | 60 | Caused an outage once |
| 8 | Check disk space on five servers | 20 | 10 | A full disk was missed once |
| 9 | Restore the database from backup to prove the backup works | 0.25 | 90 | Never rehearsed in the past year |

**Tasks.**

1. Give each step a pain score and a risk score (1 to 5), with one sentence of justification each, using the minutes and notes. Compute frequency × pain × risk and rank the steps. (Show the arithmetic.)
2. Choose the three steps you would automate first. Justify with the scores and with one other factor (for example, which step builds snowflakes, or which one other steps depend on).
3. Identify one step that you would **redesign or remove** instead of scripting (for example, by baking it into an image), and one step that you would **rehearse** even though its score is low.
4. For steps 4 and 6 (whether or not you chose them), write idempotent Bash scripts and show each run twice: the first run reports `changed`, the second `unchanged`. Use files in a scratch folder; do not touch real servers.
5. Place the current state of each of the three chosen steps on the ladder of section 5.1 (rung 1 to 4) and name the target rung.

**Acceptance criteria:**

1. All nine steps have pain and risk scores with reasons, and the scores are correctly multiplied and ranked.
2. Three steps are chosen with reasons that refer to both scores and at least one non-score factor.
3. One redesign or remove choice and one rehearse choice are named and justified.
4. Both scripts use `set -euo pipefail`, check before changing, and the shown output reads `changed` then `unchanged` (the second run changes nothing; show `cat` of the file after each run).
5. No secret, real host name or real key appears in your files (use obviously fake values).
6. Each chosen step has a current rung and a target rung.

Hints: `exercises/L07_hints.md`. Reference solution and marking notes: `exercises/L07_solution.md`.

## 13. Lesson summary

- **Snowflake servers** and **configuration drift** come from manual, undocumented change. They make failures unreproducible, change unsafe and recovery slow.
- **Infrastructure as code** defines infrastructure in versioned files and applies it with tools. **Declarative** definitions state the end state; **imperative** ones state steps. **Idempotence** (same result however many times it runs) is the property that makes automation safe to rerun.
- **Configuration management** (C14) brings machines to a configured state; **image-based delivery** (C12) builds the configured machine in advance and replaces rather than repairs.
- **Immutable infrastructure** is never changed in place; **cattle** are replaceable, **pets** are individually cared for. Keep state and secrets outside the instances.
- **GitOps** stores the desired state in Git, pulled and continuously reconciled by an agent: four principles (declarative, versioned and immutable, pulled automatically, continuously reconciled). Manual changes are reverted unless made through Git, so give emergencies a fast route.
- **Policy as code** puts rules in machine-checked form (C21).
- **Twelve-factor** configuration (config in the environment, build/release/run separation, dev/prod parity) lets one artifact run everywhere with fewer surprises.
- **Automate toil first**, by frequency × pain × risk, rehearse rare high-risk steps, and do not automate a step that should be removed.

**Next:** C10-L08 widens the view: DevSecOps, SRE and platform engineering as extensions of DevOps, and how change approval should work.

## 14. Further learning

All optional.

- **The Twelve-Factor App** (Adam Wiggins, Heroku; community-maintained): the original factors on configuration, build/release/run and dev/prod parity. https://12factor.net/
- **Red Hat Topics** (Red Hat): concise explainers of infrastructure as code, automation and related ideas; the examples lean toward Red Hat products. https://www.redhat.com/en/topics
- **Site Reliability Engineering** (Google, free online): the chapter on eliminating toil defines it and explains why to automate it. https://sre.google/sre-book/table-of-contents/
- **Introduction to DevOps and Site Reliability Engineering (LFS162)** (The Linux Foundation): a free introduction (registration required) that connects infrastructure as code, configuration management and CI/CD. https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/
