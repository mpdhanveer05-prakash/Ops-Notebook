# C05 Python for DevOps and Automation: Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in |
|---|---|
| Use a Linux terminal: navigate directories, list, copy, move and edit files | C02 (Linux fundamentals and file operations) |
| Explain processes, exit codes and environment variables | C02 (processes), C01 (OS concepts) |
| Install packages with `apt`/`dnf` and use `sudo` | C02 (package management) |
| Read logs with `less`, `tail`, `grep` and `journalctl` | C02 (logs and journald) |
| Start, stop and inspect a systemd service | C02 (services and systemd); needed from C05-L09 |

C02 does not have a published syllabus yet, so its lesson IDs are not listed here. They will be added when it exists.

## Recommended prior knowledge

| Helpful to know | Taught in | Used in |
|---|---|---|
| Regular expression syntax | C06 (regex) | C05-L07 (a refresher is included) |
| YAML and JSON syntax, `jq` | C06 (YAML/JSON primer, jq/yq) | C05-L10, C05-L11, C05-L15 |
| HTTP methods, status codes, headers, TLS | C04 (HTTP/HTTPS, TLS) | C05-L12 to C05-L14 |
| cron and systemd timers | C06 (cron and systemd timers) | C05-L21 |
| Git basics: commit, branch, tag | C09 | Course repository from C05-L01; tags in C05-L18 |
| Docker and Compose basics | C12 | Optional in C05-L22 only |

## Self-assessment

Answer without looking anything up. The answer key is below.

1. What does the exit code of a command tell you, and what value usually means success?
2. You run `cat app.log | grep ERROR | wc -l`. What does the output mean?
3. Which command shows the last 50 lines of a file and keeps showing new lines as they arrive?
4. What is an environment variable, and how do you display the value of `HOME`?
5. A service called `orders` will not start. Name two commands you would run first.
6. What is the difference between a relative and an absolute path? Give an example of each.
7. In `-rw-r----- 1 app ops 512 notes.txt`, who can read the file?
8. Which of these is valid JSON: `{name: "web"}` or `{"name": "web"}`?
9. What does HTTP status 404 mean, and how is it different from 500?
10. You install a tool with `sudo pip install` on Ubuntu 24.04 and get an "externally-managed-environment" error. Roughly what is the system telling you?

### Answer key

1. Whether the command succeeded; 0 means success and any non-zero value is a failure or a specific condition.
2. The number of lines in `app.log` that contain the text `ERROR`.
3. `tail -n 50 -f app.log` (or `tail -f`, which shows the last 10 lines by default).
4. A named value in a process's environment that child processes inherit; `echo "$HOME"` or `printenv HOME`.
5. Any two of: `systemctl status orders`, `journalctl -u orders`, `journalctl -xe`, checking the unit file.
6. An absolute path starts at `/` (for example `/var/log/syslog`); a relative path is resolved from the current directory (for example `logs/app.log`).
7. The owner `app` and members of the group `ops`. Others cannot read it.
8. `{"name": "web"}`. JSON keys must be double-quoted strings.
9. 404: the server is working but the requested resource does not exist (a client-side error class). 500: the server failed while handling the request.
10. The OS manages its own Python packages and refuses to let pip change them. Install into a virtual environment, or use `pipx`/`uv`. (C05-L01 and C05-L17 explain this.)

### What your score means

- **Questions 1-7 are required.** If you got fewer than 6 of them right, take **C02 Linux Administration** first (at least its terminal, files, processes, services and logs lessons).
- **Questions 8-9 are recommended.** If you missed them, you can still start. Read the refreshers in C05-L10 and C05-L12, or take the YAML/JSON primer in C06 and the HTTP lessons in C04.
- **Question 10 is a preview.** You are not expected to know it.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Computer | 8 GB RAM minimum (16 GB recommended), 20 GB free disk. Any OS that can run Ubuntu 24.04 natively, in a VM or in WSL2 |
| Operating system | Ubuntu 24.04 LTS (primary). Rocky Linux 9 works with `dnf` instead of `apt`. macOS works for most labs but is not the reference |
| Python | A currently supported CPython, 3.12 or newer. Each lab states the version it was written against |
| Tools | `uv` (recommended) or `pip` + `venv`, `pipx`, Git, an editor (VS Code with the Python extension, or any editor you know) |
| Local VM | Multipass, VirtualBox, Hyper-V or UTM for C05-LAB21 |
| Containers (optional) | Docker Engine, Docker Desktop alternative or Podman with Compose v2, for C05-LAB22 only |
| Accounts | None required. A GitHub account is useful for keeping your course repository. An AWS account is optional and only for the read-only stretch in C05-LAB20 |
| Cost | Free |

## Skip guidance for experienced learners

| If you can already... | You may skip | Prove it by |
|---|---|---|
| Write Python functions, use lists and dicts, and import modules | C05-M1 (C05-L01 to C05-L05) | Completing the C05-LAB05 assignment unaided in under 45 minutes |
| Parse logs with `re`, use `pathlib` and `subprocess` safely, and use `logging` | C05-M2 | Passing C05-SV1 |
| Call paginated APIs with retries and verify webhook signatures | C05-M4 | Passing C05-SV2 |
| Package a tool with `pyproject.toml` and test it with pytest mocks | C05-L15 to C05-L18 | Building and testing the C05-LAB18 package from the provided starter in under 90 minutes |

Do not skip the troubleshooting labs (C05-LAB08, C05-LAB11, C05-LAB13, C05-LAB17, C05-LAB21) even if you skip their lessons. They are short, and they practise the debugging that interviews test.

Experienced developers new to operations should still take C05-L09 (subprocess), C05-L20 (cloud SDKs) and C05-L21 (running unattended): they cover operations concerns that general Python courses leave out.
