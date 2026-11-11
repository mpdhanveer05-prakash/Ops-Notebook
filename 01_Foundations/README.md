# 01 - Computer & IT Fundamentals

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

How computers, operating systems, virtualization and client-server applications work, plus the software development lifecycle. This is the base every later module assumes; learners with a CS degree can skim it, career-changers should not skip it.

## Important concepts

- CPU, RAM, storage and I/O; processes vs threads
- What an operating system does (scheduling, memory, filesystems)
- Virtualization and hypervisors vs containers
- Client-server architecture, APIs and the request/response model
- Software development lifecycle (SDLC), agile and DevOps culture
- Cloud-native application principles (Twelve-Factor)
- Core vocabulary: IaaS/PaaS/SaaS, microservices, observability, IaC

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M01-002 | [Crash Course Computer Science (PBS Digital Studios)](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) | Video Course | Beginner | Theoretical | Free | Stage 1 | Forty short, well-produced episodes: the gentlest on-ramp for learners with zero IT background |
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Theoretical | Free | Stage 1-2 | Concise, accurate explainers from an enterprise open-source leader; good orientation reading before courses |
| M01-006 | [Atlassian DevOps Guide](https://www.atlassian.com/devops) | Tutorial / Guide | Beginner | Theoretical | Free | Stage 1-2 | Well-structured free guides on DevOps principles, the SDLC and team practices with clear diagrams |
| M01-008 | [Cloud Native Glossary](https://glossary.cncf.io/) | Reference / Tool | Beginner | Theoretical | Free | Stage 1-2 | Official CNCF plain-English glossary, translated into many languages including Hindi |
| M01-009 | [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) | Video Course | Beginner | Theoretical | Free | Stage 1 | Complete, free, exam-aligned video course; excellent for learners with no IT background and those entering infrastructure support |
| M01-001 | [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) | Course / Structured Programme | Beginner | Combined | Free | Stage 1 | The best-known free introduction to CS with rigorous problem sets; builds the programming and debugging confidence DevOps work assumes |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Combined | Free | Stage 1-2 | Short MIT course on the practical tooling every DevOps engineer uses daily; lectures, notes and exercises are free |
| M01-003 | [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) | Book | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | Free, clear, widely used university OS textbook that explains why Linux behaves as it does (memory, I/O, locks) |
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Standard / Framework | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | Short foundational methodology referenced in countless architecture, container and platform-engineering discussions |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M11-002 | [Azure Fundamentals: Describe cloud concepts (Microsoft Learn, AZ-900 path)](https://learn.microsoft.com/en-us/training/paths/microsoft-azure-fundamentals-describe-cloud-concepts/) | Course / Structured Programme | Beginner | Free |
| M03-013 | [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) | Course / Structured Programme | Beginner | Free (registration required) |
| M26-001 | [roadmap.sh DevOps Roadmap (with project ideas)](https://roadmap.sh/devops) | Roadmap / Curriculum | All levels | Free |
| M15-004 | [Introduction to DevOps and Site Reliability Engineering (LFS162)](https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/) | Course / Structured Programme | Beginner | Free (registration required) |

**Coverage:** 10 theoretical · 0 practical · 3 combined; 1 official docs/standards; 2 with hands-on practice.

## Practical exercises

1. Draw how a web request travels from a browser to a server and back, naming every component you know
2. Install VirtualBox/Hyper-V and create a Linux VM; note CPU, RAM and disk settings
3. Use Task Manager / top to watch processes, threads and memory while opening applications
4. Write a one-page summary of each Twelve-Factor principle with an example of violating it
5. Complete CS50x Week 0-2 problem sets

## Related projects

- **B1 - Linux server administration home lab** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b1)

## Career relevance

Common foundation for all seven careers; interviewers for freshers routinely test OS and process basics.

## Core vs optional

Mandatory: OS/process basics, client-server model, SDLC. Optional: deep architecture (Nand2Tetris-level).
