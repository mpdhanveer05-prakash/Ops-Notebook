# C02 Linux Administration from Scratch

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and break scripts are not written yet. Nothing in this course has been tested.
> Part B · Technical foundations · Core course for every career path · Owns project P01

## In one paragraph

Almost every system a DevOps, SRE, cloud or platform engineer touches runs on Linux, and the people who hire them check it the hard way: "this server is broken, fix it". This course takes you from your first shell prompt to administering Ubuntu Server 24.04 LTS and Rocky Linux 9 with confidence. You will manage files, users and permissions, install software, run applications as systemd services, read logs, grow storage with LVM, configure networking and SSH, harden a server and bring back one that will not boot. From the second module on, every module ends with a lab that starts from a deliberately broken server and a symptom, so troubleshooting becomes your habit, not a chapter you read.

## Who it is for

- Learners who finished **C01** and are starting any career path in this programme.
- Windows administrators and IT support engineers moving to Linux.
- Developers who deploy to Linux servers but have never administered one.
- Anyone preparing for Linux troubleshooting interview rounds.

## What you will be able to do

- Build and rebuild Ubuntu and Rocky Linux servers, including from a cloud-init file.
- Work fluently in the shell: navigation, files, links, `find`, pipes, redirection and archives.
- Manage users, groups, sudo rules, permissions, special bits, ACLs, AppArmor and SELinux.
- Install and audit software with `apt` and `dnf`, including signed third-party repositories.
- Write and harden systemd services, limit their resources and investigate them with `journalctl`.
- Add disks, create filesystems, persist mounts and grow storage online with LVM.
- Configure static networking and key-only SSH, and diagnose why a server cannot be reached.
- Harden a server to a baseline and read its performance with standard tools.
- Recover an unbootable system and regain lost admin access.
- Automate an administrative task with a short, safe Bash script.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C02-M1 | Meet Linux and its shell | L01-L03 | (setup module) |
| C02-M2 | Files and the filesystem | L04-L05 | Repair a broken release directory |
| C02-M3 | Users, groups and permissions | L06-L08 | Five ways to be denied |
| C02-M4 | Software, processes and services | L09-L13 | brewbase-orders will not start |
| C02-M5 | Storage and memory | L14-L17 | The server that ran out of everything |
| C02-M6 | Networking and remote administration | L18-L20 | Locked out of rocky1 |
| C02-M7 | Security, performance and boot | L21-L23 | rocky1 will not boot |
| C02-M8 | Automating and operating a server | L24-L25 | Inherit a neglected server |

25 lessons, 24 labs, 4 skill validations. The full design is in `syllabus.yaml`; `Course_Syllabus.md` is generated from it.

## Time

About **75 hours**: roughly 54 hours of lessons with their labs, plus practical assignments, knowledge checks and skill validations. At 8-10 hours a week, plan for eight to ten weeks. Project P01 adds one to two weeks.

## What you need

- The computer you used for C01: 8 GB RAM minimum (16 GB recommended), 40 GB free disk, virtualisation enabled.
- A hypervisor (VirtualBox 7.x, Hyper-V, UTM or Multipass).
- Two server VMs you build in C02-L02: **ubu1** (Ubuntu Server 24.04 LTS) and **rocky1** (Rocky Linux 9), 2 vCPU and 2 GB RAM each. Extra small virtual disks are added in module 5.
- Optional, free: SadServers and OverTheWire Bandit in a browser for extra practice.
- No cloud account and no payment card.

## How to study it

1. Build the lab in C02-L02 carefully and keep your **lab inventory** up to date; every later lab assumes it.
2. Type commands rather than pasting them until module 4. You will remember them.
3. Take a snapshot before each lab, but in troubleshooting labs **do not restore it** until you have found the cause. Restoring is not fixing.
4. Write an incident note for every broken-environment lab: symptom, evidence, cause, fix, prevention. These notes become part of your P01 portfolio.
5. Do each lab on Ubuntu first, then repeat the parts marked "Rocky" to see where the families differ.
6. Finish with C02-SV1 to C02-SV4 and project P01.

## Where it leads

C02 is required by C05 Python, C06 Bash, C09 Git, C14 Ansible, C12 Docker and others. Typical next steps: **C06 Bash** (depth in scripting, scheduling and text processing), **C04 Networking** if not done yet, and **C09 Git**.

## Files in this folder

| File | Purpose |
|---|---|
| `syllabus.yaml` | Source of truth for the course design |
| `Course_Overview.md` | Why the course exists, job-market evidence, teaching approach, scope boundaries, currency notes |
| `Prerequisites.md` | Entry requirements, self-assessment, setup and skip guidance |
| `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md` | Generated from `syllabus.yaml`; do not edit by hand |
| `lessons/`, `labs/`, `exercises/`, `assessments/`, `diagrams/` | Filled in later phases |
