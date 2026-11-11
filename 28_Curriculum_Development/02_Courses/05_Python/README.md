# C05 Python for DevOps and Automation

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet. Nothing in this course has been tested.
> Part B, Technical foundations · Core on all seven career paths · Level: foundation → intermediate · About 78 hours

Python is the language that most DevOps, SRE and cloud job postings ask for (about 60% of international and 67% of Indian postings in our research). This course teaches it from the very first line of code, but every example is an operations task: checking disks, reading logs, running commands, parsing YAML, calling APIs, receiving webhooks and talking to a cloud. By the end you will have written, tested and packaged a small operations toolkit for the Brewbase reference system that a colleague could install and run.

## Who this course is for

- Linux users who have never programmed and need Python for an operations, DevOps or SRE role.
- System administrators who automate with Bash and need a language for APIs, structured data and tests.
- Developers moving into infrastructure work who want the operations side of the standard library.
- Anyone on a path in this programme: Python is core for every path.

You need the Linux basics from C02 first. C06 (Bash, regex, YAML/JSON syntax) is recommended alongside or before this course.

## What you will be able to do

- Write and debug Python scripts that automate routine operations checks.
- Process files, directories and logs, including regex-based log parsing, and report as JSON.
- Run system commands safely with `subprocess`, with timeouts and correct exit codes.
- Read, validate, transform and generate JSON, YAML and templated configuration.
- Build REST API clients that cope with pagination, rate limits, retries and timeouts.
- Send webhooks, and receive them with signature verification.
- Build command-line tools with tests, lint and type checks, and package them for installation.
- Use a cloud SDK safely, tested offline with a local mock.
- Diagnose broken automation: bad environments, silent failures, jobs that only fail under a scheduler.

## How the course is organised

| Module | Title | Lessons | Hours (lessons + labs) |
|---|---|---|---|
| C05-M1 | First programs for operations work | C05-L01 to C05-L05 | 10.5 |
| C05-M2 | Files, logs, processes and failure handling | C05-L06 to C05-L09 | 9.0 |
| C05-M3 | Structured data and configuration | C05-L10 to C05-L11 | 4.5 |
| C05-M4 | HTTP, REST APIs and webhooks | C05-L12 to C05-L14 | 7.0 |
| C05-M5 | Tools people can trust: CLIs, tests and packaging | C05-L15 to C05-L18 | 9.5 |
| C05-M6 | Automating infrastructure and the cloud | C05-L19 to C05-L22 | 11.0 |

22 lessons, each with a lab. From module 2 on, every module has at least one lab that starts from a broken script or environment and a symptom, and you diagnose it:

- C05-LAB08 "The script that always says OK" (swallowed exceptions)
- C05-LAB11 "The config generator that broke staging" (YAML type coercion)
- C05-LAB13 "The report that is always a bit short" (pagination and rate limits)
- C05-LAB17 "Works on my machine" (environments and dependencies)
- C05-LAB21 "Fine in my terminal, broken at 02:00" (systemd timer job)

The full lesson-by-lesson design is in `Course_Syllabus.md` (generated from `syllabus.yaml`).

## Time

About 78 hours in total: 51.5 hours of lessons with their labs, about 22 hours of practical assignments and knowledge checks, and about 4.5 hours of skill validations. Learners with some programming experience can test out of module 1 (see `Prerequisites.md`).

Suggested pace: 8-10 hours a week for 8-10 weeks.

## Environment you need

- Ubuntu 24.04 LTS: native, in a VM, or WSL2 on Windows 11.
- A currently supported CPython (3.12 or newer); each lab records the exact version it was written against.
- `uv` (or `pip` with `venv`), Git, and an editor (VS Code with the Python extension works well).
- A local VM (Multipass, VirtualBox, Hyper-V or UTM) for C05-LAB21.
- Docker Engine or Podman only for the optional containerised Brewbase in C05-LAB22; single-file mocks are provided for everything else.

Cost: free. The cloud SDK lesson uses the `moto` local mock; an optional stretch makes read-only calls to your own AWS account at no cost.

## How to study it

1. Read the lesson's problem statement first and try to predict the approach.
2. Type the code yourself; do not paste it. Reading tracebacks is part of the skill.
3. Do the lab, then the practical assignment, before checking the solution.
4. Keep one Git repository for the whole course. Your `brewctl` and `brewops` tools grow lesson by lesson and become part of project P02.
5. Take the troubleshooting labs without hints first and write the incident note even when you fix the fault quickly.
6. Attempt the skill validations (C05-SV1 to C05-SV4) when you finish the related modules.

## Assessment

- Knowledge checks at the end of each lesson (self-diagnosis only).
- Four timed skill validations: a log report tool (junior), an API and webhook integration (intermediate), a broken automation repository (intermediate, troubleshooting), and an offline cloud inventory (intermediate).
- Optional capstone extending the `brewops` toolkit.

## Where this course leads

- C06 Bash and C11 CI/CD use your Python tools in pipelines.
- C08 Go assumes you can program at the level of C05-M5.
- Cloud courses (C17-C19), SRE (C22) and Observability (C25) expect Python automation.

## Status

Draft syllabus written 2026-11-11. Lessons, labs, diagrams and assessments are planned and not yet written or tested. Open questions for the curriculum coordinator are listed at the end of `syllabus.yaml`.
