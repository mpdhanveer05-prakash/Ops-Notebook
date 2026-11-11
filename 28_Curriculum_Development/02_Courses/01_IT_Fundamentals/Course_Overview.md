# C01 Course Overview: Understanding Computers and Information Technology

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem this course solves

Engineering courses usually assume that learners already know what a process is, why a server "listens on a port", what a virtual disk file is, or why a database refuses a connection. Career changers do not, and they are the learners most likely to give up when a Linux or Docker lesson stacks three unexplained terms in one sentence.

C01 removes that gap. It gives every learner, whatever their path, the same mental model of a computer system as a stack of layers: hardware, operating system, processes, network endpoints, applications and data. Every later course adds detail to one of those layers. Troubleshooting, the skill employers ask for most often after the big platforms, is mostly the habit of checking those layers in order, so we start building that habit here.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| Nothing. C01 is the zero-knowledge entry point. | C01 (Part A, core on all seven paths) | C02 Linux, C04 Networking, C03 Windows Server, C07 PowerShell, C10 DevOps Fundamentals |

C01 **owns** these topics for the whole curriculum (`Curriculum_Design_Principles.md` §4): computer architecture, operating-system concepts, processes and threads, virtualisation concepts, client-server architecture, the SDLC, and data and databases basics. Later courses refresh them in a paragraph and link back to the lesson here.

## What the job market says

From the 381 postings analysed on 2026-11-11 (`00_Master_Research/Job_Market_Skills_Analysis.md`):

- **Troubleshooting/debugging** appears in 43.8% of international and 61.0% of Indian postings. Junior roles are scarce and "tested on fundamentals (coding, troubleshooting) rather than tool stacks".
- **Linux** is named in 26.8% of international postings (38% of SRE roles) and 41.0% of Indian ones, and is under-counted because it is assumed. C01 prepares the VM and OS concepts that C02 builds on.
- **Networking fundamentals** appear in 69.5% of Indian postings. C01 introduces clients, servers, addresses and ports only in outline and hands over to C04.
- The research module guide notes that interviewers for freshers "routinely test OS and process basics".

So C01 spends its depth on operating systems, processes, client-server behaviour and diagnosis, and keeps history, hardware trivia and number systems short.

## What learners build

- A documented **hardware inventory** of their own computer and a VM sizing plan.
- A working **Ubuntu 24.04 LTS virtual machine** with snapshots: the lab for C01 and the starting point for C02.
- **brewbase-mini**, a roughly 40-line client-server application written by us in the Python standard library, which learners run, extend with an endpoint, reach across the VM boundary and then break.
- A small **Brewbase menu and orders database**, first in SQLite, then in PostgreSQL.
- A set of **incident notes** from the troubleshooting labs, which become the first entries in a portfolio.

## How the course is taught

- **Problem first.** Each lesson opens with a situation ("your laptop says the disk is 476 GB but the box said 512 GB", "the menu page will not load") and only then explains the mechanism.
- **Analogy, then the accurate version.** We allow kitchen and post-office analogies for a first picture, then replace them with the real technical explanation and terms.
- **Theory and practice balance.** About 40% explanation, 60% hands-on. Fifteen of eighteen lessons have a lab; the three concept lessons (virtualisation, SDLC, enterprise IT) have diagram and mapping exercises instead.
- **Lab tiers.** Everything is local: `local` (the learner's own OS), `local-vm` (the Ubuntu guest) and one `browser` lab (developer tools). Nothing needs a cloud account.
- **Troubleshooting from module 2 on.** Six labs start from a broken environment produced by a setup script: three sick VMs, applications that will not start, the unreachable server, garbled data files, a refused database connection, and the layered capstone. Each ends with a written incident note.
- **Brewbase.** Labs use the Brewbase coffee-shop domain (`01_Master_Curriculum/Reference_Application.md`) at a very small scale: a menu, orders and one tiny service. The full multi-service system appears in C05, C06 and later.
- **Build it small, then the real tool.** Learners store orders in memory, then in a SQLite file, then in a PostgreSQL server, and see what each step adds.

## Deliberately out of scope (and who owns it)

| Topic | Why not here | Owner |
|---|---|---|
| Linux administration (shell, users, permissions, systemd, packages) | C01 only peeks at `ps`, `top`, `systemctl status` | C02 |
| Protocol detail (OSI/TCP-IP, subnetting, DNS internals, HTTP headers, TLS) | Introduced only as addresses, ports and requests | C04 |
| Programming | Learners run and edit provided code; they do not write programs | C05 (Python), C06 (Bash) |
| YAML and JSON syntax rules | Shown side by side only | C06-L14 |
| Containers in practice | Compared with VMs conceptually | C12 |
| Cloud service and deployment models | Cloud is presented as "rented VMs" in outline | C16 |
| Windows Server, Active Directory | Named in the enterprise tour | C03 |
| Storage engineering, backups, enterprise design | Named in the enterprise tour | C24 |
| DevOps culture, CALMS, DORA | The SDLC lesson points to it | C10 |
| Version control | Named in the SDLC lesson | C09 |
| Incident management practice | C01 introduces the incident note only | C22 |

## Currency notes

- **Windows 10** reached end of support on 2025-10-14 (DEP-40c). Labs assume a Windows 11, current macOS or current Linux host, and L03 teaches learners to check their own OS support status.
- **Ubuntu 20.04** is out of standard support (DEP-40a); the course uses **Ubuntu 24.04 LTS**.
- **VMware**: free ESXi was removed in 2024 and returned in a limited form in 2025 (DEP-28a); Workstation Pro became free in late 2024 (DEP-28b). We use VirtualBox, Hyper-V or UTM as primary options and explain the licensing change so learners can read older guides safely.
- **Redis** changed licence and the community forked **Valkey** (DEP-25); Brewbase uses Valkey, and L15 names both.
- **Azure AD** is now **Microsoft Entra ID** (DEP-18), as named in the enterprise tour.
- Free browser playgrounds such as Play with Docker and Katacoda have closed; that is one reason this course builds a local VM from the start.

## How learners are assessed

- **Knowledge checks** after every lesson (multiple choice plus one scenario question) with explained answers; 80% to pass, unlimited retakes.
- **Practical assignments** in each lesson, for example "size a VM for a host with 8 GB RAM and justify it" or "add a `/specials` endpoint to brewbase-mini".
- **Three skill validations**, all checked in a working environment rather than by reading:
  - C01-SV1 builds a VM to a written specification (script-checked);
  - C01-SV2 restores a broken brewbase-mini with two unseen faults (troubleshooting, script plus incident-note rubric);
  - C01-SV3 answers business questions in SQL.
- An optional **walkthrough recording** tracing one order from browser click to database row.

Completing C01 does not make anyone job-ready on its own; it makes the next courses readable.

## Design decisions worth knowing

- **Ubuntu Desktop, not Server, in C01.** Zero-knowledge learners need graphical process and resource viewers before the command line. C02 switches to Ubuntu Server 24.04 LTS and Rocky Linux 9.
- **No programming required.** brewbase-mini is provided; learners read it, run it and make one guided edit by copying a pattern. Writing code starts in C05 and C06.
- **SQL is taught here,** not in a later course, because the principles give data and databases basics to C01 and every Brewbase course assumes a learner can read a `SELECT`.

## Quality and honesty

This syllabus is a **draft**. No lesson, lab or script exists yet and nothing has been run. Hour estimates are design targets to be checked when the labs are executed and recorded with dates, OS and tool versions (`Curriculum_Design_Principles.md` §10).
