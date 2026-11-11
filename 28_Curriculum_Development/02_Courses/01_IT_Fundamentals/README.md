# C01 Understanding Computers and Information Technology

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet. Nothing in this course has been tested.
> Part A · IT foundations · Core course for every career path

## In one paragraph

Before you can automate a server, deploy a container or debug an outage, you need a working picture of what a computer is and what happens inside it. This course starts from zero. You will inspect your own computer's hardware, install your first virtual machine, watch processes and threads come and go, send requests to an API, write your first SQL, and run a tiny client-server application that you then break and repair. By the end you will think about systems in layers, which is exactly how engineers diagnose problems.

## Who it is for

- People with **no IT background** who want to start a DevOps, cloud, SRE, platform, security or infrastructure career.
- Students and office workers who use computers every day but have never looked underneath.
- IT support staff who want the vocabulary that engineering courses assume.
- Anyone unsure whether they can skip it: take the self-assessment in [Prerequisites.md](Prerequisites.md).

## What you will be able to do

- Describe how the CPU, memory, storage and I/O work together, using your own computer as the example.
- Explain what an operating system does, from system calls to services.
- Install, size, snapshot and repair an Ubuntu 24.04 LTS virtual machine.
- Find and interpret files, processes, threads and services on Windows, macOS and Linux.
- Call an API with `curl`, read JSON, and run a client-server application across a VM boundary.
- Create tables and query them with SQL, and connect to a PostgreSQL server.
- Follow a feature through the software development lifecycle and an enterprise IT estate.
- Diagnose a failing service layer by layer and write an incident note.

## How the course is organised

| Module | Title | Lessons | What you do |
|---|---|---|---|
| C01-M1 | How a computer works | L01-L03 | Measure data, inventory your hardware, profile your OS |
| C01-M2 | Virtual machines: your personal lab | L04-L06 | Install Ubuntu in a VM, then rescue three broken VMs |
| C01-M3 | Files, programs and processes | L07-L09 | Explore filesystems, watch processes, fix apps that will not start |
| C01-M4 | Client-server and application communication | L10-L12 | Trace web requests, call APIs, build and break `brewbase-mini` |
| C01-M5 | Data and databases | L13-L15 | Fix encoding problems, write SQL in SQLite, connect to PostgreSQL |
| C01-M6 | How organisations build and run software | L16-L18 | SDLC, enterprise infrastructure, and a layered troubleshooting capstone |

The full lesson-by-lesson design is in `syllabus.yaml`; the readable version, `Course_Syllabus.md`, is generated from it.

## Time

About **40 hours**: roughly 32 hours of lessons with their labs, plus knowledge checks, practical assignments and the skill validations. At 6-8 hours a week, plan for five to seven weeks.

## What you need

- A Windows 11, macOS or Linux computer you have administrator rights on.
- 8 GB RAM minimum (16 GB recommended), 40 GB free disk, hardware virtualisation enabled.
- One free hypervisor: VirtualBox 7.x, Hyper-V (Windows 11 Pro/Enterprise) or UTM (Apple Silicon). Multipass is the low-memory fallback.
- An internet connection to download Ubuntu 24.04 LTS (about 6 GB).
- No cloud account, no payment card, no paid software.

## How to study it

1. Do the modules in order. Every lab builds on the VM from C01-L05.
2. Keep a **lab notebook** (a plain text or Markdown file) from the first lesson. You will use it for incident notes.
3. In troubleshooting labs, resist restoring a snapshot straight away. The point is to find the cause.
4. Pass each lesson's knowledge check before moving on; retake as often as you like.
5. Finish with the skill validations C01-SV1 to C01-SV3. They, not the reading, show you are ready for C02.

## Where it leads

C01 is required by C02 Linux Administration, C03 Windows Server, C04 Networking, C07 PowerShell and C10 DevOps Fundamentals. After C01 most learners go to **C02** and **C04**.

## Files in this folder

| File | Purpose |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course exists, how it is taught, what is out of scope |
| `Prerequisites.md` | Entry requirements, self-assessment, setup and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated from `syllabus.yaml`; do not edit by hand |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |
