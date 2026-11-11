# C01 Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

None. C01 is the zero-knowledge entry point of the curriculum. You need only everyday computer skills:

| You should already be able to... | If not |
|---|---|
| Install and uninstall an application on your computer | Ask a friend to show you once; C01-L05 walks through installing a hypervisor step by step |
| Download a file and find it in your Downloads folder | Covered informally in C01-L05 and formally in C01-L07 |
| Copy and paste text between a web page and another window | Practise before starting; every lab needs it |
| Read English technical instructions slowly and carefully | The course uses short sentences and defines every term before use |

## Recommended (helpful, not required)

| Knowledge | Where it is taught if you lack it |
|---|---|
| Typing comfortably | Not taught; any free typing tutor helps |
| Having opened a terminal or command prompt once | C01-L07 (first commands), C02-L03 (the shell properly) |
| Basic spreadsheet use (rows, columns, filtering) | Makes C01-L14 (SQL) feel familiar, but it is explained from scratch |

## Self-assessment (10 questions)

Answer without searching. The answer key is below.

1. What is the difference between RAM and an SSD?
2. A file is 2,048 bytes. Roughly how many kilobytes is that?
3. What is a process?
4. What does a hypervisor do?
5. Is `C:\Users\asha\notes.txt` an absolute or a relative path?
6. In a web request, what does the server send back to the client?
7. What does an HTTP status code of 404 mean?
8. In a database table, what is a primary key for?
9. Name two stages of the software development lifecycle.
10. A web page does not load. Name two different things that might be the cause.

### Answer key

1. RAM is fast, temporary working memory that is cleared when power is lost; an SSD is slower, persistent storage that keeps files when the computer is off.
2. About 2 KB (2 KiB exactly, or 2.048 kB in decimal units).
3. A running instance of a program, with its own memory and an ID, managed by the operating system.
4. It lets one physical computer run several virtual machines, sharing out CPU, memory, disk and network.
5. Absolute: it starts from the root of the drive.
6. A response: a status code, headers and usually some content (HTML, JSON, an image...).
7. The requested resource was not found.
8. To identify each row uniquely.
9. Any two of: planning/requirements, design, build/development, testing, release/deployment, operations, monitoring/feedback.
10. Any two distinct layers, for example: no network connection, the server is down, the service is not running, wrong address or port, DNS failure, application error, database problem, disk full.

### What your score means

- **0-6 correct:** take the whole course in order. This is exactly who it is designed for.
- **7-8 correct:** take the whole course, but you may move quickly through C01-M1 lessons by doing only the labs and knowledge checks.
- **9-10 correct:** use the skip guidance below. Still do the labs that build your VM (C01-L05) and the troubleshooting capstone (C01-L18), because C02 assumes them.

## Hardware, software and accounts

| Item | Requirement | Notes |
|---|---|---|
| Computer | Windows 11, macOS (current or previous release) or a Linux desktop | Windows 10 is out of support (DEP-40c); it may work but is not covered |
| CPU | 64-bit with hardware virtualisation (Intel VT-x, AMD-V or Apple Silicon) | C01-L05 shows how to check and enable it |
| Memory | 8 GB minimum, 16 GB recommended | With 8 GB, give the VM 3-4 GB and close other applications; or use Multipass with Ubuntu Server |
| Disk | 40 GB free | The VM disk grows to about 25 GB; snapshots add more |
| Hypervisor | VirtualBox 7.x, Hyper-V or UTM | All free. Record the exact version in your lab notebook |
| Guest OS | Ubuntu 24.04 LTS Desktop ISO (amd64, or arm64 on Apple Silicon) | Free download, about 6 GB |
| Browser | Any current Chrome, Edge, Firefox or Safari | For developer tools in C01-L10 |
| Accounts | None | No cloud account, no payment card |
| Permissions | Administrator rights on the computer | Needed to install the hypervisor; on a work laptop, ask IT first |

**Low-spec alternative:** if your computer cannot run a desktop VM, use Multipass (or WSL2 on Windows 11) with Ubuntu Server 24.04 for C01-M3 to C01-M6, and use your host's own GUI tools for the process-viewing parts of C01-L08. Lab write-ups will mark the steps that differ.

## Skip guidance for experienced learners

| If you can already... | You may test out of | By passing |
|---|---|---|
| Explain CPU, memory hierarchy, kernel vs user space and system calls | C01-M1 | Module M1 knowledge checks at 80% |
| Install a Linux VM, use snapshots and fix VM networking | C01-M2 | C01-SV1 |
| Explain processes, threads, services and why an app fails to start | C01-M3 | M3 knowledge checks and C01-LAB09 |
| Call APIs with curl and run a simple server | C01-M4 | C01-LAB12 (including its troubleshooting part) |
| Write SELECT/JOIN/GROUP BY queries | C01-L13, C01-L14 | C01-SV3 |
| Work in an IT or software organisation | C01-L16, C01-L17 | Their knowledge checks |

Learners with a computer science degree or two or more years in IT support can usually pass C01-SV1 to C01-SV3 directly and start C02. Do not skip C01-L18 if you have never diagnosed a failing service: C02's troubleshooting labs assume the layered method it teaches.
