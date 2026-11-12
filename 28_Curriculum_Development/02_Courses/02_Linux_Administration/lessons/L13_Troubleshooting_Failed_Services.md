---
id: C02-L13
course: C02
module: C02-M4
title: Troubleshooting failed services
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L12]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 LTS (ubu1) with systemd 255", "Rocky Linux 9 (rocky1) with systemd 252", "systemctl, journalctl, systemd-analyze, systemd-run", "ss (iproute2 6.1)", "curl 8.5", "Python 3.12 (Ubuntu) / 3.9 (Rocky)", "The course orders-api stub in labs/LAB13_Brewbase_Orders_Will_Not_Start/files"]
diagrams: [C02-D09]
labs: [C02-LAB13]
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Troubleshooting failed services

## 1. Lesson introduction

At 07:55 the Brewbase order screens stop accepting orders. The monitoring check says `GET http://127.0.0.1:3000/healthz` gets no answer on ubu1. You log in and type the command everybody types first: `sudo systemctl restart brewbase-orders`. It prints nothing, which feels like success. Ten seconds later the health check still fails. You restart again. And again. The fourth time systemd answers `Job for brewbase-orders.service failed because start of the service was attempted too often`, and now even your restarts are refused.

That sequence is the most common way junior administrators lose the first half hour of an incident. Restarting is not a diagnosis. A service that will not start is telling you *why*, in three places: its status, its journal and the evidence you can collect by repeating its start-up yourself. In C02-L11 you built `brewbase-orders.service`; in C02-L12 you learned to filter the journal. This lesson joins them into a **repeatable diagnosis routine**: status, journal, configuration, manual reproduction, dependencies, fix, verify. You will learn to read the small words in `systemctl status` (`Result: exit-code`, `status=203/EXEC`, `start-limit-hit`) that point straight at the cause, and to fix it in a way that does not hide the next problem.

Every Linux interview loop for DevOps, SRE and platform roles includes some version of "this service will not start, fix it". The lab in this lesson gives you six such rounds, each with a different cause, and asks for an incident note every time.

## 2. Prerequisites

- You can write and manage a systemd service unit, including `User=`, `EnvironmentFile=`, `Restart=` and drop-ins created with `systemctl edit` (C02-L11).
- You can query the journal by unit, boot and priority with `journalctl -u`, `-b` and `-p` (C02-L12).
- You can read `ls -l` permissions and change ownership with `chown` (C02-L07).
- You know what a process, a PID and an exit status are, and what signals do (C02-L10).
- You know the layered checklist and the incident-note habit from C01-L18.
- ubu1 runs, you can `sudo`, and the course `labs` folder is on it (C02-LAB02).

**Self-check:**

1. What is the difference between `systemctl enable` and `systemctl start`?
2. Which command shows only the journal lines of `brewbase-orders.service` from the current boot?
3. A program exits with status 1. Did it succeed?

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** a repeatable service-diagnosis routine (status, journal, configuration, manual reproduction, dependencies, fix, verify) to a failing systemd unit.
2. **Interpret** systemd failure results (`exit-code`, `signal`, `timeout`, `resources`, `start-limit-hit`, `oom-kill`) and the journal evidence that goes with each.
3. **Diagnose** port conflicts, missing files, wrong users and permissions, and bad environment configuration behind a failing unit.
4. **Check** unit files with `systemd-analyze verify`, find which process holds a port with `ss -ltnp`, and recover from `start-limit-hit` with `systemctl reset-failed`.
5. **Recognise** dependency failures and ordering cycles in the journal.
6. **Write** an incident note that separates symptom, cause, fix and prevention, and avoid fixes that hide problems.

## 4. Conceptual explanation

### 4.1 The diagnosis routine

A **routine** is a fixed order of questions you ask every time, so that you do not skip a step under pressure. For a systemd service it has seven steps. Learn the order; the commands follow in section 7.

| Step | Question | Main tools |
|---|---|---|
| 0 | What exactly does the user or monitor see? Can I reproduce it? | `curl`, the client the user used |
| 1 **Status** | Does the unit load? Is it running, restarting or failed? What was the last result and exit status? | `systemctl status UNIT` |
| 2 **Journal** | What did the program and systemd write when it failed? | `journalctl -u UNIT -b`, `journalctl -xeu UNIT` |
| 3 **Configuration** | What does the unit actually run, as whom, with which settings and files? | `systemctl cat`, `systemd-analyze verify`, `ls -l` on the files it uses |
| 4 **Reproduce** | Does the same start-up fail when I run it by hand, as the service user, with the service's environment? | `systemd-run --uid=... --pty`, `sudo -u USER` |
| 5 **Dependencies** | Is something it needs missing or occupied: a port, another unit, a mount, the network? | `ss -ltnp`, `systemctl list-dependencies`, `findmnt` |
| 6 **Fix** | What is the one change that removes the cause? | your editor, `chown`, `systemctl daemon-reload`, `reset-failed` |
| 7 **Verify** | Does the client's request work now, and does systemd agree? | `curl`, `systemctl status`, a second look at the journal |

Three rules make the routine work:

- **Evidence before changes.** Steps 1 to 5 only *look*. A restart adds new journal lines and resets counters; it does not destroy the old lines, but it buries them and can push the unit into a rate limit (section 4.4).
- **The first error is the important one.** A failing service usually produces a chain of messages: the program's own complaint, then systemd's "Main process exited", then "Failed with result", then "Scheduled restart job", and after a few rounds "Start request repeated too quickly". Read the chain **upwards** until you find the earliest line that explains the others.
- **Verify as the client.** `active (running)` means a process exists. It does not prove the service answers. The ticket said the health check failed, so the last test is the health check.

### 4.2 Reading `systemctl status`

`systemctl status` packs most of step 1 into a few lines. Here is a failed `brewbase-orders` (Ubuntu 24.04, systemd 255; the line layout is systemd's, the values are an example):

```text
× brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: loaded (/etc/systemd/system/brewbase-orders.service; enabled; preset: enabled)
    Drop-In: /etc/systemd/system/brewbase-orders.service.d
             └─10-port.conf
     Active: failed (Result: exit-code) since Thu 2026-11-12 08:01:14 UTC; 9s ago
   Duration: 312ms
    Process: 4120 ExecStart=/usr/bin/python3 /opt/brewbase/orders_api.py (code=exited, status=1/FAILURE)
   Main PID: 4120 (code=exited, status=1/FAILURE)
        CPU: 98ms
```

| Field | What it tells you |
|---|---|
| Symbol at the start | `●` active or inactive, `×` failed, `↻` restarting (systemd draws these with colour on a terminal) |
| `Loaded:` | Whether systemd could read and accept the unit file: `loaded`, `not-found` (no such unit), `bad-setting` (the file has a setting systemd refuses), `masked`. The path shows *which* file, and `enabled`/`disabled` shows the boot setting |
| `Drop-In:` | Every drop-in file merged into the unit. A drop-in you did not expect is a strong clue |
| `Active:` | The state: `active (running)`, `activating (auto-restart)` (waiting to restart), `failed`, `inactive (dead)`; and in brackets the **Result** of the last run |
| `Process:` / `Main PID:` | The command that ran, its PID and how it ended: `code=exited, status=N` (the program called exit with N) or `code=killed, status=9/KILL` (a signal ended it) |
| The last lines | The most recent journal lines for the unit; often enough, but only ten |

Two words matter most: **Result** and **status**. They answer "how did it end?" and "what did it say when it ended?".

### 4.3 systemd failure results and their evidence

When a service stops in a way systemd counts as a failure, it records a **result**. Each result points to a different family of causes and to a different kind of journal evidence:

| Result | Meaning | Typical journal evidence | Typical causes |
|---|---|---|---|
| `exit-code` | The main process exited with a non-zero status | The program's own error line, then `Main process exited, code=exited, status=1/FAILURE` | Bad configuration, a file it cannot open, a port in use, a missing dependency |
| `exit-code` with `status=2xx/NAME` | systemd failed while *preparing* to run the program; the program never started | `Failed at step EXEC spawning ...`, `status=203/EXEC`; `217/USER`; `200/CHDIR` | `ExecStart=` path wrong or not executable (203), `User=` does not exist (217), `WorkingDirectory=` missing (200) |
| `signal` | The main process was killed by a signal | `code=killed, status=9/KILL` or `status=11/SEGV` (or `core-dump` as the result) | Someone ran `kill -9`, the program crashed |
| `timeout` | It did not finish starting (or stopping) in time | `start operation timed out. Terminating.` | `Type=notify` program never signalled ready, a start-up that waits for an unreachable database |
| `resources` | systemd could not set up what the unit asked for | `Failed to load environment files: No such file or directory`, `Failed to spawn 'start' task` | A missing `EnvironmentFile=`, a mount or directory it should create |
| `oom-kill` | The kernel's out-of-memory killer killed a process of the unit | `A process of this unit has been killed by the OOM killer.` | A memory leak hitting `MemoryMax=` or a whole-system shortage (C02-L16) |
| `start-limit-hit` | systemd refused to start it again because it started too often too quickly | `Start request repeated too quickly.` | **A consequence, not a cause:** a crash loop of one of the above |

The `2xx` statuses are systemd's own exit codes, chosen so that they cannot be mistaken for the program's. If you see `status=203/EXEC`, do not look at Python or at the application: the program was never executed.

> **What changed:** older guides tell you to look in `/var/log/messages` or `/var/log/syslog` for service errors. Those files still exist (rsyslog, C02-L12), but the journal is the primary record on both Ubuntu 24.04 and Rocky Linux 9, and `journalctl -u` is the reliable way to see one unit's lines with systemd's own messages in between.

### 4.4 Restart loops and `start-limit-hit`

`brewbase-orders.service` has `Restart=on-failure` and `RestartSec=2` (C02-L11). When the program exits with an error, systemd waits two seconds and starts it again. That is useful for a crash that happens once a month; it is useless for a configuration error, which fails the same way every time. To stop an endless loop, systemd counts starts:

- `StartLimitIntervalSec=` and `StartLimitBurst=` (in the `[Unit]` section) set the rule. The system-wide defaults are 10 seconds and 5 starts; the course unit sets 60 seconds and 5 starts so that the loop is easy to watch.
- If the unit is started more than `StartLimitBurst` times within the interval, the next start is refused and the unit enters `failed` with **`Result: start-limit-hit`**. Manual `systemctl start` and `restart` count too, which is why the fourth panicked restart in section 1 was refused.
- The counter clears when the interval has passed, or immediately with **`systemctl reset-failed UNIT`**, which also clears the `failed` state.

The lesson for diagnosis: `start-limit-hit` is never the cause. Scroll up in the journal to the first run of the loop and read what the program said there. The routine's order (fix, *then* `reset-failed`, *then* start once) avoids hitting the limit again.

### 4.5 Four families of causes

Almost every "will not start" incident on a single server falls into one of four families. The lab gives you at least one fault from each.

**1. Missing or wrong files.** The unit points at something that is not there: the program in `ExecStart=` (result `exit-code`, `status=203/EXEC`), the `EnvironmentFile=` (result `resources`), the `WorkingDirectory=` (`status=200/CHDIR`), or a file the program itself opens (the program's own error). Evidence: the path in the error message, then `ls -l PATH`. A common trigger is a unit file copied from another server, where the interpreter lived in `/usr/local/bin` or the application in another directory. A leading `-` in `EnvironmentFile=-/etc/brewbase/orders.env` makes the file optional; that hides this error, so use it only for files that really are optional.

**2. Wrong user or permissions.** The service runs as `User=brewbase`, not as root and not as you. Anything it must read or write has to allow that user. Typical evidence is `Permission denied` from the program, often after a restore from backup or a manual `mkdir` as root left a directory owned by root. `User=` naming an account that does not exist gives `status=217/USER`. Evidence: `ls -ld` on each directory in the path, compared with the `User=` and `Group=` in `systemctl cat`.

**3. Port conflicts.** Only one socket can listen on a given address and port. If something else already holds `127.0.0.1:3000` (an old copy of the service started by hand, a debug server, a second service with the same default port), the program's `bind` fails with `Address already in use`. Evidence: `sudo ss -ltnp 'sport = :3000'` shows the listening socket with the **PID and program name** that hold it. `sudo` matters: without it, `ss` cannot show processes that belong to other users.

**4. Bad environment configuration.** The unit starts the program correctly, but a setting it reads is invalid: a typo in a value, a missing variable, a value in the wrong format. The program's fail-fast message (C01-L18) is your evidence. One trap deserves a name. In an **EnvironmentFile**, a line that *starts* with `#` is a comment, but a `#` later in the line is **part of the value**: systemd keeps the interior of a line verbatim. So

```text
ORDERS_LOG_LEVEL=info   # was debug until BB-2190
```

sets the variable to `info   # was debug until BB-2190`, which the program rejects. If you test the same file by sourcing it in Bash (`. orders.env`), Bash treats the `#` as a comment and everything works, which is why reproducing with *the service's* parser (section 7.4) matters. Also remember the precedence from C02-L11: a variable set in an `EnvironmentFile=` overrides the same variable set with `Environment=`.

### 4.6 Dependencies and ordering

systemd separates two ideas you met in C02-L11:

- **Ordering** (`After=`, `Before=`) only says *when*: "if both start, start B after A".
- **Requirement** (`Wants=`, `Requires=`, `BindsTo=`) says *whether*: `Requires=A` means "start A when you start me, and if A fails, do not start me".

Two failure patterns come from them:

- **Dependency failure.** If a unit `Requires=` another unit that fails, systemd does not even try to run it. The journal says `Dependency failed for ...` and the job ends with result `dependency`. The fix is in the *other* unit; `systemctl list-dependencies UNIT` shows what it pulls in, and `systemctl status` of each one shows which failed.
- **Ordering cycle.** If A is ordered after B and B after A (often through a chain of three units and a careless `After=`), there is no valid order. systemd breaks the cycle by **deleting one of the start jobs**, and logs `Found ordering cycle on ...`, a list of `Found dependency on ...` lines, and `Job X/start deleted to break ordering cycle starting with Y/start`. The symptom is a service that silently does not start at boot. `systemd-analyze verify UNIT` reports cycles too.

### 4.7 Fixes that hide problems

Under pressure it is tempting to make the error message go away rather than to remove its cause. Each of these "works" and leaves a worse server:

| Tempting fix | What it hides or breaks | Do this instead |
|---|---|---|
| `Restart=always` with a short `RestartSec` | A configuration error becomes an endless, noisy loop; real crashes are lost in it; the server burns CPU | Keep `Restart=on-failure`; fix the cause; let start limits stop real loops |
| `User=root` (or removing `User=`) | Permission errors disappear because root may do anything; any bug in the service is now a root bug (C02-L06) | Give the service account ownership of exactly what it needs |
| `chmod 777` on a directory | Any local user may now replace the service's files or logs | `chown brewbase:brewbase DIR` and `chmod 750` |
| `EnvironmentFile=-...` to silence `resources` | The service starts with default settings that may be wrong in production | Restore or recreate the file |
| Killing whatever holds the port with `kill -9` | The other process may be important; it may come back at the next boot | Find *what* it is (`ss -ltnp`, then `systemctl status PID`) and stop it properly, or choose another port deliberately |
| Deleting the whole drop-in directory | Removes intended overrides too (here, the port) | Remove or correct the one broken drop-in |

### 4.8 The incident note for a service failure

You know the blameless incident note from C01-L06 and C01-L18. For a failed service, keep four parts strictly separate, because people mix them up:

- **Symptom:** what the user or monitor saw, with the time ("08:01 health check on ubu1 gets no answer; order screens show 'cannot reach orders'").
- **Cause:** the condition in the system, with the evidence that proves it ("the EnvironmentFile line `ORDERS_LOG_LEVEL=info   # was debug` made the value invalid; journal: `FATAL ORDERS_LOG_LEVEL must be one of ...`; after five starts the unit hit its start limit").
- **Fix:** exactly what you changed, in order ("moved the comment to its own line; `systemctl reset-failed`; one restart; health 200 at 08:19").
- **Prevention:** what would stop it recurring or catch it sooner ("a deployment check that starts the program with the new settings before restarting the service; a comment style rule for settings files; an alert on `start-limit-hit`").

"Restarted the service" is a fix only if you can say why the restart removed the cause; usually it did not.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Diagnosis routine | A fixed order of read-only checks before any change | Trying fixes until one works |
| Result | systemd's record of how a unit's last run ended (`exit-code`, `signal`, `timeout`, `resources`, `oom-kill`, `start-limit-hit`) | The program's exit status |
| Exit status | The number a process returns when it exits; 0 is success | The result (a status of 1 gives result `exit-code`) |
| `2xx` exit status | systemd's own codes for failures while preparing to run the program (203 EXEC, 217 USER, 200 CHDIR) | Program errors |
| Crash loop | A service that fails, is restarted, and fails again the same way | A one-off crash |
| Start limit | The maximum number of starts in an interval; exceeding it gives `start-limit-hit` | A cause (it is a consequence) |
| `reset-failed` | Clears a unit's failed state and its start-limit counter | `restart` |
| Port conflict | Two programs trying to listen on the same address and port | A firewall block (C02-L20) |
| Ordering cycle | Units ordered before and after each other, so systemd deletes a start job to break the loop | A dependency failure |
| Fix that hides a problem | A change that silences the error without removing its cause | A workaround recorded as temporary |

## 5. Architecture and working principles

### 5.1 The routine as a flow

```mermaid
%% C02-D09 Service troubleshooting routine
flowchart TD
    A["Symptom reproduced<br/>curl /healthz fails"] --> B["1 Status<br/>systemctl status UNIT"]
    B --> C{"Loaded: loaded?"}
    C -->|"no: bad-setting / not-found"| V["systemd-analyze verify UNIT<br/>systemctl cat UNIT"]
    V --> F
    C -->|yes| D["2 Journal<br/>journalctl -u UNIT -b<br/>journalctl -xeu UNIT"]
    D --> E["Read Result and status=<br/>exit-code · signal · timeout<br/>resources · oom-kill · start-limit-hit"]
    E --> G["3 Configuration<br/>ExecStart, User, EnvironmentFile,<br/>drop-ins, file ownership"]
    G --> H["4 Reproduce by hand<br/>as the service user,<br/>with the service's environment"]
    H --> I["5 Dependencies<br/>ss -ltnp for ports,<br/>list-dependencies, other units"]
    I --> F["6 Fix ONE cause<br/>daemon-reload if units changed"]
    F --> R["reset-failed if start-limit-hit<br/>then restart once"]
    R --> T{"7 Verify as the client<br/>health 200? status active?"}
    T -->|no: new evidence| B
    T -->|yes| N["Incident note<br/>symptom · evidence · cause · fix · prevention"]
```

*Figure C02-D09: the service troubleshooting routine used in this lesson and in C02-LAB13.*

1. Reproduce the symptom as the client sees it, and note the time.
2. Read `systemctl status`. If the unit does not even load (`bad-setting`, `not-found`), go straight to `systemd-analyze verify` and `systemctl cat`: the problem is in the unit files.
3. Otherwise read the journal for the unit and boot, and name the **Result** and **status**.
4. Read the configuration the unit uses, then reproduce the start by hand as the service user with the service's own environment.
5. Check dependencies: ports, other units, mounts.
6. Make one fix; reload units if you edited them; clear a start limit; start once.
7. Verify as the client. If it still fails, there is new evidence: go round again. When it works, write the note.

*Alt text: A flow for a failing systemd service. Reproduce the symptom, then read systemctl status; a unit that does not load leads to systemd-analyze verify, otherwise the Result and exit status point to the journal. Read the configuration, reproduce the start by hand as the service user, check dependencies such as ports and other units, make one fix, reset the failed state, restart and verify as the client, then write the incident note.*

### 5.2 What systemd does when you start a service

Knowing the order of events inside `systemctl start` tells you which step a given error belongs to:

1. **Load.** systemd reads the unit file and every drop-in (`systemctl cat` shows the merged result). A setting it refuses makes the unit `bad-setting`, and nothing else happens.
2. **Dependencies.** It queues start jobs for units this one `Wants=` or `Requires=`, and orders them by `After=`/`Before=`. A failed requirement ends here with `dependency`; a cycle deletes a job.
3. **Prepare the execution environment.** In a new child process it reads `EnvironmentFile=` files (missing: `resources`), switches to `User=` and `Group=` (unknown user: `217/USER`), changes to `WorkingDirectory=` (`200/CHDIR`), applies sandboxing and resource limits, and looks up the `ExecStart=` program (`203/EXEC`).
4. **Exec.** The child replaces itself with your program. From here, errors are the **program's** errors: it writes them to standard output or standard error, which systemd sends to the journal.
5. **Watch.** For `Type=simple`, the unit is `active (running)` as soon as the program has been executed. If the main process exits non-zero or is killed, systemd records the result, and `Restart=` decides whether to try again after `RestartSec=`, subject to the start limit.

A useful consequence: `2xx` statuses and `resources` come from step 3 and mean "fix the unit or the files it points at"; `status=1` with a program message comes from step 4 and means "read what the program said".

### 5.3 Working principles

- **The unit, the program and its environment are three different suspects.** Status tells you which one failed: unit not loaded, systemd preparation failed, or the program exited.
- **Systemd tells you how; the program tells you why.** `Result: exit-code` is how it ended; the line just above it in the journal is usually why.
- **A crash loop repeats the same evidence.** Look at the *first* iteration after the change that broke it (`journalctl -u UNIT --since "08:00"`), not the last.
- **The service is not you.** It runs as another user, with another environment, another working directory and, with `PrivateTmp=yes`, another `/tmp`. Reproduce as the service, not as yourself.

## 6. Real-world engineering examples

**The interpreter that moved.** A team builds a new Ubuntu 24.04 image and copies its service units from the old Ubuntu 20.04 servers, where an engineer once compiled Python into `/usr/local/bin`. On the new image every Python service fails at boot with `status=203/EXEC`. The on-call engineer at first suspects the application release that went out the same day; the `203` (systemd could not execute the program at all) points away from the application and to the unit. The prevention item: units are generated from a template in the configuration-management repository (C14), with the interpreter path checked on each image.

**The log directory after a restore.** A storage problem forces a restore of `/var/log` from backup on a payments host. The restore runs as root and recreates the application's log directory owned by root. The payment service, running as its own account, crash-loops with `Permission denied` until it hits its start limit. Under pressure someone proposes `User=root` "just for today". The incident lead refuses: the evidence (`ls -ld` and the service's `User=`) shows a one-line ownership fix. Prevention: the restore runbook ends with "reset ownership from the package or config-management definition, then verify each service".

**The debug server on the production port.** During an investigation an engineer starts `python3 -m http.server 8080` on a shared host to look at some files, and forgets it. Weeks later the web application is redeployed and cannot bind port 8080. `ss -ltnp` names the culprit in seconds: a `python3` process owned by a personal account. The fix is to stop that process, not to move the application to another port. Prevention: no ad-hoc servers on production hosts; a periodic report of listening sockets compared with the expected list (C02-L21 hardening).

## 7. Technical demonstration

Everything below runs on **ubu1 (Ubuntu Server 24.04)**. The same commands work on rocky1; the differences are noted. The demonstration installs a healthy `brewbase-orders`, breaks it with one chosen fault, and walks the routine.

> **About the outputs:** the `brewbase-orders: FATAL` lines and JSON were produced by running the course stub with Python. The systemd and `ss` outputs follow the formats of systemd 255 and iproute2 6.1 on Ubuntu 24.04, but have not yet been captured from a VM by the authors; PIDs, times and spacing will differ.

### 7.1 Install a healthy service and look at "good"

```bash
# Ubuntu 24.04 (ubu1)
cd ~/c02-labs/LAB13_Brewbase_Orders_Will_Not_Start
sudo bash files/install.sh
systemctl status brewbase-orders --no-pager
```

```text
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2210, "cached_renders": 1}
install.sh: brewbase-orders is installed and healthy on 127.0.0.1:3000
● brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: loaded (/etc/systemd/system/brewbase-orders.service; enabled; preset: enabled)
    Drop-In: /etc/systemd/system/brewbase-orders.service.d
             └─10-port.conf
     Active: active (running) since Thu 2026-11-12 08:00:02 UTC; 5s ago
   Main PID: 2210 (python3)
      Tasks: 2 (limit: 2268)
     Memory: 14.1M (max: 256.0M available: 241.8M)
        CPU: 120ms
     CGroup: /system.slice/brewbase-orders.service
             └─2210 /usr/bin/python3 /opt/brewbase/orders_api.py
```

`Tasks: 2` is the main thread plus the stub's background "menu render" thread. `Memory` shows the 256 MB `MemoryMax=` from the unit. Keep this picture in mind: it is what every round of the lab must return to.

### 7.2 Break it, and reproduce the symptom

```bash
# Ubuntu 24.04
LAB13_FAULT=startlimit bash setup.sh
curl -i http://127.0.0.1:3000/healthz
```

```text
curl: (7) Failed to connect to 127.0.0.1 port 3000 after 0 ms: Couldn't connect to server
```

"Couldn't connect" means ubu1 answered and nothing listens on port 3000 (C01-L18). Notebook: `08:01 curl /healthz -> connection refused`.

### 7.3 Steps 1 and 2: status and journal

```bash
# Ubuntu 24.04
systemctl status brewbase-orders --no-pager
```

```text
× brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: loaded (/etc/systemd/system/brewbase-orders.service; enabled; preset: enabled)
    Drop-In: /etc/systemd/system/brewbase-orders.service.d
             └─10-port.conf
     Active: failed (Result: start-limit-hit) since Thu 2026-11-12 08:00:41 UTC; 52s ago
   Duration: 141ms
    Process: 2398 ExecStart=/usr/bin/python3 /opt/brewbase/orders_api.py (code=exited, status=1/FAILURE)
   Main PID: 2398 (code=exited, status=1/FAILURE)
```

The unit loads, so the files parse. It failed with `start-limit-hit`, which we know is a consequence; the last run exited with `status=1`, so the program itself complained. Now the journal, newest at the bottom:

```bash
# Ubuntu 24.04
journalctl -u brewbase-orders -b --no-pager -n 12
```

```text
Nov 12 08:00:39 ubu1 systemd[1]: Started brewbase-orders.service - Brewbase orders API (C02 course stub).
Nov 12 08:00:39 ubu1 python3[2398]: brewbase-orders: FATAL ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'info   # was debug until BB-2190'
Nov 12 08:00:39 ubu1 systemd[1]: brewbase-orders.service: Main process exited, code=exited, status=1/FAILURE
Nov 12 08:00:39 ubu1 systemd[1]: brewbase-orders.service: Failed with result 'exit-code'.
Nov 12 08:00:41 ubu1 systemd[1]: brewbase-orders.service: Scheduled restart job, restart counter is at 5.
Nov 12 08:00:41 ubu1 systemd[1]: brewbase-orders.service: Start request repeated too quickly.
Nov 12 08:00:41 ubu1 systemd[1]: brewbase-orders.service: Failed with result 'start-limit-hit'.
Nov 12 08:00:41 ubu1 systemd[1]: Failed to start brewbase-orders.service - Brewbase orders API (C02 course stub).
```

Read it upwards: start limit, because of a loop, because each run exited 1, because of the `FATAL` line. The program even quotes the bad value with the comment inside it. Flags worth knowing:

- `-u UNIT` filters by unit; `-b` limits to the current boot; `-n 12` shows the last 12 lines; `--no-pager` prints instead of opening `less`.
- `journalctl -xeu brewbase-orders` jumps to the end (`-e`) and adds explanatory catalogue text (`-x`) to systemd's messages, such as what "start-limit-hit" means and which command clears it. Use it when a systemd message is unfamiliar.
- If you see `Hint: You are currently not seeing messages from other users and the system`, add `sudo` (or join the `adm` group on Ubuntu, `wheel`/`systemd-journal` on Rocky).

### 7.4 Steps 3 and 4: configuration, then reproduce as the service

```bash
# Ubuntu 24.04
systemctl cat brewbase-orders
sudo cat /etc/brewbase/orders.env
```

```text
# /etc/systemd/system/brewbase-orders.service
# brewbase-orders.service - installed by a C02 lab script
[Unit]
...
[Service]
Type=simple
User=brewbase
Group=brewbase
EnvironmentFile=/etc/brewbase/orders.env
ExecStart=/usr/bin/python3 /opt/brewbase/orders_api.py
...
# /etc/systemd/system/brewbase-orders.service.d/10-port.conf
[Service]
Environment=ORDERS_PORT=3000

# /etc/brewbase/orders.env - settings for brewbase-orders.service (read by systemd, EnvironmentFile=)
ORDERS_BIND=127.0.0.1
ORDERS_LOG_DIR=/var/log/brewbase
ORDERS_LOG_LEVEL=info   # was debug until BB-2190
```

The most faithful way to reproduce a service's start is to let systemd do it, in the foreground, with the same user and the same files. `systemd-run` creates a temporary (transient) unit:

```bash
# Ubuntu 24.04 and Rocky 9
sudo systemd-run --pty --uid=brewbase \
  -p EnvironmentFile=/etc/brewbase/orders.env -E ORDERS_PORT=3000 \
  /usr/bin/python3 /opt/brewbase/orders_api.py
```

```text
Running as unit: run-u1234.service; invocation ID: 6c1f...
Press ^] three times within 1s to disconnect TTY.
brewbase-orders: FATAL ORDERS_LOG_LEVEL must be one of debug, info, warning, error, got 'info   # was debug until BB-2190'
Finished with result: exit-code
Main processes terminated with: code=exited/status=1
```

- `--pty` attaches your terminal, so you see the output and can stop it with Ctrl+C.
- `--uid=brewbase` runs it as the service account; `-p EnvironmentFile=...` reads the file with **systemd's** parser; `-E NAME=value` sets one variable, here the port from the drop-in.

The quicker, less faithful alternative is `sudo -u brewbase env ORDERS_PORT=3000 ... python3 /opt/brewbase/orders_api.py` after loading the variables yourself. It is fine for permission questions (`sudo -u brewbase touch /var/log/brewbase/test` answers "can the service write here?" in one line), but if you load the env file with Bash's `. orders.env`, Bash strips the trailing comment and the bug **does not reproduce**. That difference is itself evidence: "works in my shell, fails in the service" points at the environment.

The fix: move the comment to its own line, then clear the start limit and start once.

```bash
# Ubuntu 24.04
sudoedit /etc/brewbase/orders.env        # ORDERS_LOG_LEVEL=info, comment on the line above
sudo systemctl reset-failed brewbase-orders
sudo systemctl start brewbase-orders
curl -s http://127.0.0.1:3000/healthz
```

```text
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2471, "cached_renders": 1}
```

`daemon-reload` was not needed: the env file is read at every start, not when units are loaded. It is needed after editing the unit or a drop-in.

### 7.5 Step 5 and the other fault families: what the evidence looks like

You will meet each of these in the lab. Here is the evidence that identifies each one, so that you recognise it when you see it.

**Port held by another process.** The program says why in the journal:

```text
python3[2602]: brewbase-orders: FATAL cannot listen on 127.0.0.1:3000: Address already in use
```

Find the holder. `ss` options: `-l` listening sockets, `-t` TCP, `-n` numbers instead of names, `-p` the process (needs `sudo` for other users' processes); the filter `'sport = :3000'` keeps only source port 3000.

```bash
# Ubuntu 24.04 and Rocky 9
sudo ss -ltnp 'sport = :3000'
systemctl status 2544 --no-pager | head -n 3
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
LISTEN 0      5          127.0.0.1:3000      0.0.0.0:*     users:(("python3",pid=2544,fd=3))
● orders-debug.service - /usr/bin/python3 -m http.server 3000 --bind 127.0.0.1 --directory /usr/share/doc
     Loaded: loaded (/run/systemd/transient/orders-debug.service; transient)
     Active: active (running) since Thu 2026-11-12 08:20:11 UTC; 3min ago
```

`systemctl status PID` tells you which unit a process belongs to, so you can stop it properly (`sudo systemctl stop orders-debug`) instead of killing a PID that a service manager might restart.

**Program missing (`203/EXEC`).**

```text
systemd[1]: brewbase-orders.service: Failed to locate executable /usr/local/bin/python3: No such file or directory
systemd[1]: brewbase-orders.service: Failed at step EXEC spawning /usr/local/bin/python3: No such file or directory
systemd[1]: brewbase-orders.service: Main process exited, code=exited, status=203/EXEC
```

Check with `ls -l /usr/local/bin/python3` and `command -v python3`; fix `ExecStart=` with `sudo systemctl edit --full brewbase-orders` (or your editor), then `sudo systemctl daemon-reload`.

**EnvironmentFile missing (`resources`).**

```text
systemd[1]: brewbase-orders.service: Failed to load environment files: No such file or directory
systemd[1]: brewbase-orders.service: Failed to spawn 'start' task: No such file or directory
systemd[1]: brewbase-orders.service: Failed with result 'resources'.
```

`ls -l /etc/brewbase/` shows what is there instead (in the lab, a renamed copy).

**Directory not writable by the service user.**

```text
python3[2711]: brewbase-orders: FATAL cannot write to /var/log/brewbase/orders.log: Permission denied (running as uid 998)
```

```bash
# Ubuntu 24.04 and Rocky 9
ls -ld /var/log/brewbase
sudo -u brewbase test -w /var/log/brewbase && echo writable || echo "NOT writable"
```

```text
drwxr-xr-x 2 root root 4096 Nov 12 08:30 /var/log/brewbase
NOT writable
```

Fix the owner, not the mode: `sudo chown brewbase:brewbase /var/log/brewbase && sudo chmod 750 /var/log/brewbase`. On **Rocky Linux**, if ownership and mode are right and the error remains, also check the SELinux label with `ls -Zd` (C02-L08).

**A drop-in that breaks the unit (`bad-setting`).** Here the status shows the problem before anything runs:

```text
× brewbase-orders.service - Brewbase orders API (C02 course stub)
     Loaded: bad-setting (Reason: Unit brewbase-orders.service has a bad unit file setting.)
    Drop-In: /etc/systemd/system/brewbase-orders.service.d
             └─10-port.conf, 20-debug.conf
```

```bash
# Ubuntu 24.04 and Rocky 9
sudo systemd-analyze verify /etc/systemd/system/brewbase-orders.service
```

```text
brewbase-orders.service: Service has more than one ExecStart= setting, which is only allowed for Type=oneshot services. Refusing.
Unit brewbase-orders.service has a bad unit file setting.
```

A drop-in **adds** to list-type settings such as `ExecStart=`. To replace the command, a drop-in must first clear it with an empty `ExecStart=` line and then set the new one (C02-L11). Fix or remove the one drop-in, then `daemon-reload`. `systemd-analyze verify` is also the check to run *before* reloading any unit you have edited.

### 7.6 Dependency failures and ordering cycles, safely

You can watch both patterns with two throw-away units that only run `/bin/true` or `/bin/false`. Create them on ubu1:

```bash
# Ubuntu 24.04 and Rocky 9
printf '[Unit]\nDescription=demo A\n[Service]\nType=oneshot\nExecStart=/bin/false\n' | sudo tee /etc/systemd/system/demo-a.service
printf '[Unit]\nDescription=demo B\nRequires=demo-a.service\nAfter=demo-a.service\n[Service]\nType=oneshot\nExecStart=/bin/true\n' | sudo tee /etc/systemd/system/demo-b.service
sudo systemctl daemon-reload
sudo systemctl start demo-b.service
journalctl -b --no-pager -n 6 | grep demo
```

```text
A dependency job for demo-b.service failed. See 'journalctl -xe' for details.
systemd[1]: Starting demo-a.service - demo A...
systemd[1]: demo-a.service: Main process exited, code=exited, status=1/FAILURE
systemd[1]: demo-a.service: Failed with result 'exit-code'.
systemd[1]: Failed to start demo-a.service - demo A.
systemd[1]: Dependency failed for demo-b.service - demo B.
systemd[1]: demo-b.service: Job demo-b.service/start failed with result 'dependency'.
```

demo-b never ran; its fix is in demo-a. Now add `After=demo-b.service` to demo-a (A after B, and B after A) and verify:

```bash
# Ubuntu 24.04 and Rocky 9
sudo sed -i 's/^Description=demo A/&\nAfter=demo-b.service/' /etc/systemd/system/demo-a.service
sudo systemd-analyze verify /etc/systemd/system/demo-b.service
```

```text
demo-b.service: Found ordering cycle on demo-a.service/start
demo-b.service: Found dependency on demo-b.service/start
demo-b.service: Job demo-a.service/start deleted to break ordering cycle starting with demo-b.service/start
```

(The exact wording varies slightly between systemd versions.) Remove the demo units afterwards: `sudo rm /etc/systemd/system/demo-{a,b}.service && sudo systemctl daemon-reload && sudo systemctl reset-failed`.

### 7.7 Step 7: verify, then write the note

```bash
# Ubuntu 24.04
curl -s http://127.0.0.1:3000/healthz
systemctl is-active brewbase-orders; systemctl is-enabled brewbase-orders
journalctl -u brewbase-orders -n 3 --no-pager
```

```text
{"status": "ok", "service": "brewbase-orders", "version": "c02-stub-1", "pid": 2471, "cached_renders": 4}
active
enabled
Nov 12 08:19:02 ubu1 python3[2471]: 2026-11-12T08:19:02 INFO brewbase-orders c02-stub-1 listening on http://127.0.0.1:3000 (log level info, cache bounded)
```

The client test passes, systemd agrees, and the newest journal line is a clean start. The note for this round:

```text
Incident BB-2201 brewbase-orders down after maintenance          2026-11-12   ubu1
Symptom:    08:01 /healthz refused; order screens cannot reach orders.
Evidence:   status: failed (Result: start-limit-hit), last run status=1/FAILURE.
            journal 08:00:39: FATAL ORDERS_LOG_LEVEL must be one of ..., got 'info   # was debug until BB-2190'
            systemd-run --uid=brewbase -p EnvironmentFile=... reproduces it; Bash sourcing does not.
Cause:      a trailing comment added to /etc/brewbase/orders.env became part of the value
            (EnvironmentFile treats only lines starting with # as comments). Each start exited 1;
            after 5 starts in 60 s systemd refused further starts.
Fix:        08:17 comment moved to its own line; reset-failed; one start; 08:19 /healthz 200.
Prevention: validate settings changes by starting the program with them (systemd-run) before the
            restart; settings-file style rule "comments on their own line"; alert on start-limit-hit.
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB13_Brewbase_Orders_Will_Not_Start/README.md`](../labs/LAB13_Brewbase_Orders_Will_Not_Start/README.md). Summary:

- **Objective:** fix `brewbase-orders.service` from the symptom "the health check fails", six times, each with a different cause, without restoring snapshots; write an incident note each round.
- **Environment and cost:** ubu1 (Ubuntu Server 24.04), repeatable on rocky1; free; 20-30 minutes per round.
- **You will:** run `setup.sh`, which installs a fresh, healthy service and applies one random fault (wrong `ExecStart=` path, missing `EnvironmentFile`, port held by another process, log directory not writable by the service user, a broken drop-in, a crash loop that ends in `start-limit-hit`). Walk the routine, fix the cause, verify, write the note, then `setup.sh --reveal`.
- **Validation:** `check.sh` confirms the unit loads, is active and enabled, runs as `brewbase` with `Restart=on-failure`, has a valid environment file and a correctly owned log directory, that no stray server holds the port, and that `/healthz` and a test order succeed from the service's own Main PID. It also fails on "hiding" fixes such as `User=root` or a world-writable directory.

## 9. Common mistakes and troubleshooting

| Mistake | Why it hurts | Better |
|---|---|---|
| Restarting repeatedly before reading anything | Buries the first error, triggers `start-limit-hit` | Status and journal first; one start after the fix |
| Reading only the last journal line | The last lines of a loop are systemd's, not the cause | Read upwards to the program's first message |
| Treating `start-limit-hit` as the problem | It is a symptom of a loop | Find what each run of the loop said |
| Editing a unit and forgetting `daemon-reload` | systemd keeps using the old version; status warns `unit file changed on disk` | `sudo systemctl daemon-reload` after unit or drop-in edits |
| Testing as yourself or as root | Your user and shell differ from the service's | `systemd-run --uid=... -p EnvironmentFile=...` or `sudo -u USER` |
| `ss -ltnp` without `sudo` | The process column is empty for other users' sockets | `sudo ss -ltnp` |
| Editing files in `/usr/lib/systemd/system` | Package updates overwrite them | Drop-ins in `/etc/systemd/system/UNIT.d/` (`systemctl edit`) |
| Using `systemctl edit` and adding `ExecStart=` without clearing it | `bad-setting`: more than one ExecStart | First an empty `ExecStart=`, then the new one |

**Production failures to recognise:**

- **Fails only at boot.** Starts fine by hand, fails after reboot: usually ordering. The service starts before something it needs (a mount, the network being configured, a database). Look at `journalctl -b -u UNIT` for the boot, and at `After=`/`Wants=`. `After=network.target` does not mean "the network is configured"; services that need an address at start use `network-online.target` (C02-L18).
- **Works, then dies after minutes.** Look for `oom-kill` (C02-L16, C02-L17), `signal` results, or a watchdog.
- **"Active" but not answering.** The process is alive but stuck or listening elsewhere: `ss -ltnp` and the application log.

**Security mistakes:** running the service as root to get past a permission error; making directories world-writable; leaving debug servers running; pasting secrets into `Environment=` lines that `systemctl show` reveals to any user (keep secrets in a root-readable `EnvironmentFile` or use credentials features, C21).

## 10. Best practices

- Make services **fail fast with a clear message** and a non-zero exit status (the stub does: `FATAL` plus the bad value). It turns hours into minutes.
- Keep `Restart=on-failure` with a sensible `RestartSec=` and leave the start limit in place; alert when a unit enters `failed`.
- **Validate before you reload:** `systemd-analyze verify` for units; for application settings, start the program once with the new settings (`systemd-run`) before restarting the real service.
- Prefer **drop-ins** over editing vendor units; name them by purpose (`10-port.conf`, `20-limits.conf`) and remove debugging drop-ins when the investigation ends.
- Give each service its own account and **own exactly the paths it writes**; let systemd create them with `LogsDirectory=`, `StateDirectory=` or `RuntimeDirectory=` (C02-L11), which removes a whole class of ownership faults.
- Record every incident with symptom, evidence, cause, fix and prevention, and turn repeated causes into checks (C22 owns incident practice in depth).

## 11. Knowledge check

1. **(Multiple choice)** `systemctl status` shows `Main PID: 812 (code=exited, status=203/EXEC)`. Where is the problem most likely?
   a) In the application's Python code b) In the program path in `ExecStart=` c) In the firewall d) In the database
2. **(Multiple choice)** Which command clears a unit's `start-limit-hit` state?
   a) `systemctl daemon-reload` b) `systemctl reset-failed UNIT` c) `systemctl enable UNIT` d) `journalctl --vacuum-size=1M`
3. **(Conceptual)** Explain why `start-limit-hit` is a consequence and not a cause, and where in the journal you find the cause.
4. **(Command output)** What does this line tell you, and what is your next command?
   `LISTEN 0 5 127.0.0.1:3000 0.0.0.0:* users:(("python3",pid=2544,fd=3))`, while `systemctl status brewbase-orders` shows a crash loop with `Address already in use`.
5. **(Practical)** Write the command that reproduces `brewbase-orders`' start as the `brewbase` user, with systemd reading `/etc/brewbase/orders.env` and the port set to 3000, in your terminal.
6. **(Scenario)** A service fails with `Permission denied` on `/var/lib/app/state.db`. A colleague suggests `User=root`. Give two reasons against, and the evidence you would collect and the fix you would make instead.
7. **(Scenario)** After you add a drop-in with `ExecStart=/usr/bin/python3 -X dev /opt/brewbase/orders_api.py`, the unit shows `Loaded: bad-setting`. Why, and what are two correct fixes?
8. **(Conceptual)** A unit has `Requires=db.service` and `After=db.service`. `db.service` fails. What does the unit's journal show, and where do you look next?
9. **(Practical)** Rewrite this incident-note entry so that symptom, cause and fix are separate and evidence-based: "Orders was broken because of config, restarted it a few times and fixed the file, works now."

Answers with explanations: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 12. Practical assignment

**A failure catalogue and runbook for brewbase-orders.**

Complete all six rounds of C02-LAB13 (on ubu1; at least two of them again on rocky1). Then produce, in your lab notebook or repository:

1. **Six incident notes**, one per fault, each with symptom (with time), evidence (command plus the key output line), cause, fix (in order) and prevention.
2. **A failure catalogue**: a table with one row per fault: the `Result`, the exit status, the first journal line that names the cause, the command that confirmed it, and the fix.
3. **A one-page runbook** titled "brewbase-orders health check fails" that follows the seven-step routine, with the exact commands for ubu1 and any difference on rocky1.
4. **A prevention change you actually made**: for example, a drop-in that uses `LogsDirectory=brewbase` so systemd owns the log directory, or a short script `validate-orders-env.sh` that refuses an env file with a `#` after a value. Show it working.

**Acceptance criteria:**

- `bash check.sh` printed `All checks passed.` at the end of each round (one screenshot or log per round).
- Each note's cause matches `setup.sh --reveal` for that round, and each piece of evidence is a real output line, not a paraphrase.
- The catalogue distinguishes `exit-code`, `resources`, `bad-setting` and `start-limit-hit` correctly.
- The runbook never restarts before reading status and journal, and includes `reset-failed` at the right point.
- The prevention change is shown before and after (a failing test, then a passing one), and introduces no `User=root`, `chmod 777` or `Restart=always`.

Hints (open only after a real attempt): [`../exercises/L13_hints.md`](../exercises/L13_hints.md) · Reference solution (open last): [`../exercises/L13_solution.md`](../exercises/L13_solution.md)

## 13. Lesson summary

- Diagnose a failing service with a fixed routine: **status, journal, configuration, reproduce, dependencies, fix, verify**, collecting evidence before any change.
- `systemctl status` tells you whether the unit **loaded**, its **Result** and the **exit status**; `2xx` statuses mean systemd could not even run the program.
- Results point to causes: `exit-code` (read the program's message), `resources` (missing files systemd needs), `signal`, `timeout`, `oom-kill`, and `start-limit-hit`, which is always a consequence of a loop.
- Most failures are missing files, wrong users or permissions, port conflicts or bad environment values; `ss -ltnp`, `ls -ld`, `sudo -u` and `systemd-run --uid` find them.
- `systemd-analyze verify` catches bad unit and drop-in settings and ordering cycles; `daemon-reload` after unit edits; `reset-failed` before restarting a rate-limited unit.
- Fixes that hide problems (`Restart=always`, `User=root`, `chmod 777`, optional env files, `kill -9`) make the next incident worse.
- Write every incident up as symptom, evidence, cause, fix and prevention.

## 14. Further learning

Optional. This lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `systemd.service`, `systemd.exec` and `systemd.unit` man pages define every setting, result and exit code used here.
- [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) (SadServers): several free scenarios start from a service that will not start, in a browser, under time pressure.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the systemd page's troubleshooting sections are mostly distribution-neutral and a good reference for unusual unit failures.
