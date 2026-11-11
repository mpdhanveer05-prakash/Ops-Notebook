# C07 PowerShell for Automation

> Status: **draft** (syllabus only; no lessons written yet) · Version 0.1 · Updated 2026-11-11
> Level: beginner → intermediate · About 62 hours · 7 modules · 20 lessons · 20 labs
> Source of truth: [`syllabus.yaml`](syllabus.yaml). `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated from it.

## What this course is

PowerShell is the automation language of Windows and Azure, and PowerShell 7 runs on Linux and macOS too. This course
teaches it as an engineer's tool, not a list of cmdlets: you will answer operational questions with object pipelines,
write advanced functions that behave like built-in cmdlets, call REST APIs safely, package your work as a tested module,
run it across Windows and Linux machines over WinRM and SSH, schedule it, describe servers declaratively with DSC, and
automate Azure with the Az module. Along the way you build **BrewOps**, a toolkit for operating the Brewbase reference
application, and ship it as a signed, versioned release whose tests pass on Windows and Linux.

## Who it is for

- Infrastructure-path learners (core course) automating Windows and mixed estates.
- Cloud learners choosing Azure, where Az PowerShell and runbooks are common.
- Windows administrators ready to move from one-liners to tested, reusable tools.
- Linux-first engineers who need to automate Windows hosts or maintain colleagues' PowerShell.

## What you will be able to do

- Choose between Windows PowerShell 5.1 and PowerShell 7 and install PowerShell 7 on Windows and Linux.
- Compose object pipelines to answer questions about systems quickly.
- Write advanced functions with validation, pipeline input, `-WhatIf` and robust error handling.
- Process CSV, JSON, XML and YAML and call REST APIs with authentication, pagination and retries.
- Keep secrets out of scripts with SecretManagement.
- Package a module, publish it with PSResourceGet and test it with Pester and PSScriptAnalyzer.
- Run commands across Windows and Linux with WinRM and SSH remoting, and restrict access with JEA.
- Schedule unattended automation on Windows and Linux with logs, locks and correct exit codes.
- Apply declarative configuration with DSC and automate Azure with Az (and migrate retired AzureRM scripts).
- Sign scripts and explain execution policy, logging and Constrained Language Mode.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C07-M1 | PowerShell the shell | L01-L03 | (foundations) |
| C07-M2 | The language | L04-L08 | LAB08 the script that says "done" but did nothing |
| C07-M3 | Working with data and services | L09-L11 | LAB10 the empty orders report |
| C07-M4 | Modules, packaging and testing | L12-L13 | LAB13 passes on Windows, fails on Linux |
| C07-M5 | Remote and scheduled automation | L14-L16 | LAB15 remoting worked yesterday |
| C07-M6 | Configuration and cloud automation | L17-L18 | LAB18 legacy AzureRM script |
| C07-M7 | Secure, ship and operate automation | L19-L20 | LAB19 the signed script will not run |

Skill validations: C07-SV1 a tested advanced function, C07-SV2 a safe REST workflow, C07-SV3 fix broken remote automation.

## Time

About 50 hours of lessons and labs plus about 12 hours of assignments and skill validations. At 8 hours a week, plan on
eight weeks. Modules 1-4 need only your own computer; modules 5-7 need VMs.

## Environment you need

- Any 64-bit computer with 8 GB RAM (16 GB recommended for modules 5-7).
- **PowerShell 7, current LTS release** (record the exact version; PowerShell 7.4 LTS support ended in November 2026).
- Windows PowerShell 5.1 on any Windows machine, for comparison and DSC 1.1.
- Visual Studio Code with the PowerShell extension; Pester 5 and PSScriptAnalyzer.
- An Ubuntu Server 24.04 VM (or WSL2 for early modules).
- Two Windows Server 2025 evaluation VMs for WinRM, JEA and DSC labs: reuse the C03 lab or the supplied build script.
- Docker Engine or Docker Desktop alternative with Compose v2, for the Brewbase orders-api used as a REST target.
- An Azure free account or Azure for Students credits for one lab (C07-LAB18).

**Cost:** free for everything except C07-LAB18, which costs under USD 0.10 if you delete the resource group the same
day. The lab includes a budget alert and a verified cleanup.

## How to study it

1. Type the examples; do not paste them. PowerShell's discoverability (`Get-Help`, `Get-Member`) sticks only with use.
2. Run every lab on Windows **and** Linux when the lab says so: cross-platform bugs are a course theme.
3. Keep BrewOps in a Git repository from C07-L06 onward (Git is taught in C09) and commit after each lab.
4. Use the provided Pester tests as your feedback loop; write your own from C07-L13.
5. For broken labs, read the error record fully (`$Error[0] | Format-List * -Force`) before changing anything.

## Where it fits

- **Before:** C01 (required). C03 recommended (or in parallel) for Windows context; C06 recommended for regex, YAML and scheduling.
- **After:** C18 Azure, C24 Infrastructure (fleet automation), C14 Ansible (compare with DSC), C11 CI/CD.
- **Paths:** core for Infrastructure; recommended for Cloud; optional for others.

## Status and honesty note

Draft syllabus. No lesson, lab, test or diagram exists yet and nothing has been tested. Versions will be recorded in
each lab when written.
