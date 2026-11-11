# C07 PowerShell for Automation: Prerequisites

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

C07 starts at beginner level. No previous PowerShell is needed, but you should be comfortable at a command line and
have met basic programming ideas (a variable, a loop, a condition) in any language or course.

## Required knowledge

| You should be able to... | Taught in |
|---|---|
| Explain files, directories, paths, processes and environment variables | C01 |
| Use a terminal to run commands and read output and errors | C01 |
| Create and run a virtual machine (needed from module 5) | C01 |

## Recommended knowledge

| Helpful to have | Taught in | If you skip it |
|---|---|---|
| Windows Server basics: services, event logs, domains | C03 (C03-L05, C03-L07, C03-L09) | Modules 5-7 explain the Windows context briefly; take C03 in parallel |
| Regular-expression syntax | C06 | C07-L09 shows PowerShell's regex operators; look up syntax as needed |
| YAML and JSON syntax | C06 | C07-L09 uses examples you can follow |
| cron and systemd timers | C06 | C07-L16 gives exact unit files |
| HTTP methods, status codes and headers | C04-L14 | C07-L10 includes a short refresher |
| SSH keys and the SSH protocol | C04-L16 | C07-L15 gives exact steps |
| Git basics (commit, branch) | C09 | Recommended from C07-L06 for keeping BrewOps under version control |

## Self-assessment (10 questions)

1. What is an environment variable? Give an example.
2. What is the difference between an absolute and a relative path?
3. In pseudocode, write a loop that prints the numbers 1 to 5.
4. What does an `if` statement do?
5. What is a function, and why would you write one?
6. What is the difference between a program's standard output and its error output?
7. What does an exit code of 0 normally mean?
8. What is JSON used for?
9. Why should a password never be written directly in a script?
10. What does it mean to run a command "as administrator" (or with `sudo`)?

### Answer key

1. A named value in a process's environment that programs can read, for example `PATH` or `HOME` (`$env:PATH` in PowerShell).
2. An absolute path starts from the root (`C:\` or `/`); a relative path is interpreted from the current directory.
3. For example: `for i from 1 to 5: print i` (any correct loop form).
4. It runs a block of code only when a condition is true (optionally another block when it is false).
5. A named, reusable block of code that takes inputs and returns outputs; it avoids repetition and makes code testable.
6. Standard output carries normal results; error output carries error messages, so they can be handled separately.
7. Success.
8. Exchanging structured data (objects, lists, values) between programs, for example in APIs and configuration files.
9. Scripts are copied, committed to repositories and logged; anyone who reads the file gets the password.
10. The command runs with elevated privileges and can change system-wide settings.

**Scoring:** if you got **fewer than 6 right**, take **C01** first. If you missed 3-5, spend a few hours on any
introductory programming material (for example the first module of C05 or C06) before C07 module 2.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Host | 8 GB RAM (16 GB recommended for modules 5-7), 60 GB free disk |
| PowerShell | PowerShell 7 current LTS on Windows, Linux or macOS; Windows PowerShell 5.1 on a Windows machine |
| Editor | Visual Studio Code with the PowerShell extension |
| Modules | Pester 5, PSScriptAnalyzer, Microsoft.PowerShell.SecretManagement and SecretStore, powershell-yaml, Az (module 6) |
| VMs | Ubuntu Server 24.04; two Windows Server 2025 evaluation VMs (from C03 or the supplied build script) |
| Containers | Docker Engine or a Docker Desktop alternative with Compose v2, for the Brewbase orders-api |
| Accounts | Azure free account or Azure for Students (C07-LAB18 only; a budget alert is set in the lab). A GitHub account is optional for the C07-L20 CI workflow |

## Skip guidance for experienced learners

| If you can already... | Consider skipping | Prove it with |
|---|---|---|
| Use PowerShell interactively, build pipelines with calculated properties | M1 | C07-LAB02 without hints |
| Write advanced functions with parameter validation, `-WhatIf` and try/catch | M2 | C07-SV1 |
| Call REST APIs with pagination and retries | M3 L09-L10 (do L11 secrets) | C07-LAB10 |
| Build and publish modules and write Pester tests | M4 | C07-LAB13 |
| Use WinRM remoting and JEA | C07-L14 (do L15 SSH remoting) | C07-LAB14 |

Everyone should complete **C07-L18** (Az and the AzureRM migration), **C07-L19** (signing and logging) and **C07-L20**
(the production toolkit): they cover the most common gaps in self-taught PowerShell.
