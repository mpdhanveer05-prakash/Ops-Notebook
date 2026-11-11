---
id: C01-L18
course: C01
module: C01-M6
title: Thinking in layers - diagnosing a failing system
level: beginner
type: hands-on
estimated_minutes: 135
prerequisites: [C01-L15, C01-L06, C01-L09]
environment: local-vm
cost: "Free"
tools: ["The Ubuntu 24.04 Desktop VM c01-ubuntu from C01-L05", "Python 3.12 (preinstalled)", "systemd 255 (systemctl, journalctl)", "curl 8.5 (installed in C01-L11)", "ss, df, du, ls, stat, hostname (preinstalled)", "brewbase-mini v2 from labs/_shared/brewbase-mini/v2", "Your hypervisor's network settings (VirtualBox 7.x, Hyper-V or UTM)", "A text editor for the incident note"]
diagrams: [C01-D15]
labs: [C01-LAB18]
browser: {runtime: simulation, mode: practice, engine: SIM-NET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Thinking in layers - diagnosing a failing system

## 1. Lesson introduction

It is 07:40 on a Saturday. The Brewbase counter screens show an error where the menu should be, the first customers are queuing, and a message arrives: "The menu page does not load. Please fix it." That one sentence is all you have.

There are two ways to respond. The first is to start doing things: restart the service, reboot the VM, reinstall the application, edit a setting that "looks wrong". Sometimes that works, and then nobody knows why, the same fault returns next Saturday, and the reboot destroyed the evidence that would have explained it. Sometimes it makes things worse: a reinstall that wipes the orders database turns a ten-minute outage into lost data.

The second is to **think in layers**. Every lesson of this course has added one layer of the same picture: the virtual hardware your VM runs on (C01-L04 to L06), the operating system and its disks (C01-L03, L07), processes and services (C01-L08, L09), network ports (C01-L10 to L12), the application and its API (C01-L11, L12), and the data it stores (C01-L13 to L15). A request for the menu page needs *all* of them to work. Diagnosis is the habit of asking, layer by layer and in a fixed order, "is this one healthy?", collecting evidence as you go, and only then changing the one thing the evidence points to.

**The problem this lesson solves:** without a method, troubleshooting is guessing, and guessing under pressure is slow and risky. With a layered checklist you can walk up to a system you have never seen, find the failing layer in minutes, fix it with one change, prove the fix from the user's side, and write down what happened so that it does not happen again. Employers test exactly this skill in interviews, and it is the foundation of the incident practice in C22.

## 2. Prerequisites

- You can read `systemctl status` and `journalctl -u NAME` for a service, and you know what *enabled* and *active* mean (C01-L09).
- You can check what listens on a port with `ss -ltn`, and you know the difference between `127.0.0.1` and `0.0.0.0` (C01-L12).
- You can send requests with curl and read status codes (C01-L11).
- You know that a database is a file (SQLite) or a server, and why a database can refuse a client (C01-L14, C01-L15).
- You have written an incident note with the template from C01-L06 and used its diagnosis routine.
- You know files have an owner and permissions, and that `ls -l` shows them (C01-L07, C01-L09).
- Your course VM `c01-ubuntu` runs, has curl, and has the course `labs` folder at `~/c01-labs` (C01-LAB11). If you use VirtualBox, the port-forwarding rule host `127.0.0.1:8080` → guest `8080` from C01-LAB12 is still useful.

**Self-check:**
1. A service shows `enabled` and `inactive (dead)`. Is it running now? Will it start after a reboot?
2. `curl http://127.0.0.1:8080/` prints `Failed to connect ... Couldn't connect to server`. Which layers can you already rule *out*, and which are still suspects?
3. Name two pieces of information that a reboot would destroy.

## 3. Learning objectives

After this lesson you will be able to:

1. **Distinguish** a symptom from its cause, and **explain** why the order of the layered checklist matters.
2. **Apply** a layer-by-layer checklist (virtual hardware and network, operating system, process, port, application, data) to a failing service.
3. **Gather** evidence with the tools from this course (status, error messages, logs, resource usage, listening ports, data files) before changing anything.
4. **Restore** a broken brewbase-mini v2 service, changing one thing at a time, and **verify** the fix from the client's side.
5. **Write** a blameless incident note with symptom, timeline, cause, fix and at least one prevention idea.

## 4. Conceptual explanation

### 4.1 Symptom and cause

A **symptom** is what someone experiences: "the menu page does not load", "orders fail", "it is slow". A **cause** is the condition in the system that produces it: "the service's data disk is full", "the settings file says port 8081". The two are rarely on the same layer, and one symptom can have many causes:

| Symptom | Possible causes (each on a different layer) |
|---|---|
| "The menu page does not load" | VM network down · data disk full so the service cannot start · service stopped · service on the wrong port or address · application error · database unreadable |

Two mistakes follow from mixing them up:

- **Fixing the symptom.** Restarting a service that crashed because its disk was full "fixes" it for a minute. The cause is still there.
- **Stopping at the first cause.** Real incidents often have more than one fault. The lab in this lesson always applies two, because "I fixed something and it is still broken" is a situation you must learn to handle calmly: it means there is another failing layer, not that your first fix was wrong.

A cause also has its own cause. The disk is full *because* a temporary export file was never deleted, *because* the export job has no clean-up step. How far back you go depends on what you want to prevent; the incident note (section 4.8) records it.

### 4.2 The system as layers

A **layer** is a part of the system that depends on the parts below it and provides something to the parts above it. For a request to the brewbase-mini menu page, the layers are:

| # | Layer | What it provides to the layer above | Where you met it |
|---|---|---|---|
| 1 | **Virtual hardware and network** | A running VM with CPU, memory, a disk and a connected network card with an address | C01-L04 to L06, L10 |
| 2 | **Operating system** | Files and disk space, memory, CPU time; mounted filesystems | C01-L03, L07 |
| 3 | **Process** | A running program, started and watched by systemd | C01-L08, L09 |
| 4 | **Port** | A listening socket at the expected address and port | C01-L09, L12 |
| 5 | **Application** | Correct HTTP answers: status codes, JSON, the HTML page, health | C01-L11, L12 |
| 6 | **Data** | A database the application can read and write | C01-L13 to L15 |

Every layer can only work if the layers below it work. A service cannot listen on a port (4) if its process is not running (3); the process cannot start if the operating system cannot give it the files it needs (2); none of it matters to a user outside the VM if the VM has no network address (1). That dependency is what makes the checklist powerful: **the lowest failing layer explains everything above it.**

These six layers are this course's working model, chosen to match the tools you have learned. Networking engineers use a different, more detailed layer model for network protocols (the OSI and TCP/IP models in C04); the idea of checking one layer at a time is the same.

### 4.3 The layered checklist

For each layer, the checklist asks one question, names the evidence that answers it, and says what "healthy" looks like. All commands are for **Ubuntu 24.04**, run inside the VM unless stated.

| Layer | Question | Evidence (commands) | Healthy looks like |
|---|---|---|---|
| 1 Virtual hardware and network | Is the VM running with its network adapter connected, and does the guest have an address? | Hypervisor window (VM state, adapter "cable connected"); in the guest `hostname -I`, `ip -brief address`, `nmcli networking` | An address such as `10.0.2.15`; `nmcli networking` says `enabled` |
| 2 Operating system | Does the OS have the resources the service needs: disk space, memory, CPU, the right filesystems mounted? | `df -h` (and `df -h /var/lib/brewbase-mini`), `du -ah DIR \| sort -h \| tail`, `free -h`, `top`, `findmnt DIR` | Disks below about 90% used; free memory; no process hogging the CPU |
| 3 Process | Is the service running now, and will it start after a reboot? | `systemctl status NAME`, `systemctl is-active NAME`, `systemctl is-enabled NAME` | `active (running)`, `enabled` |
| 4 Port | Is it listening on the expected address and port? | `ss -ltnp`, the service's settings file | `0.0.0.0:8080` (or the documented address and port) |
| 5 Application | Does it answer correctly, and what does it say about itself? | `curl -i http://127.0.0.1:8080/healthz`, `curl` the real page, `journalctl -u NAME -n 30` | `200` with `{"status": "ok"}`; no errors in the log |
| 6 Data | Is the database file present, readable and writable by the service's user? | `ls -l DBFILE`, the service's `User=` in its unit file, a test write (`POST /orders`) | File owned by the service account, writable; a test order returns `201` |

You will not always run every command. If layer 3 says the service is `failed`, its status and log usually tell you *why* it failed, which often points straight to layer 2 or 6. But you **always look at every layer before you declare the incident over**, because a second fault can hide behind the first.

### 4.4 Why the order matters

The checklist goes from the bottom (virtual hardware) to the top (data). Three reasons:

1. **Dependencies.** Lower layers explain upper ones. If the VM has no network address, every check above it will fail from the outside, and you would waste time on the application. Fix the lowest broken layer first; many "upper" failures disappear with it.
2. **Cost.** The low layers are the cheapest to check: `hostname -I`, `df -h` and `systemctl status` take seconds and change nothing. Reading application code or database contents takes longer.
3. **Red herrings.** A **red herring** is evidence that looks like the cause but is not. A service that cannot start because its disk is full logs a write error that can look like an application bug. Starting low means you see the full disk before you start reading code.

One exception: **start by reproducing the symptom from the user's side.** Before the checklist, try what the user tried (load the page from the host browser, or `curl` the same URL), and write down exactly what you see. It confirms the problem still exists, gives you the precise error, and is the test you will repeat at the end to prove the fix.

Some engineers walk the layers top-down instead (start from the application and work down). That also works if you are disciplined. What does not work is jumping around. In this course, use bottom-up: it matches how the system is built.

### 4.5 Evidence first

**Evidence** is anything you can observe without changing the system: a status line, an error message, a log line, a graph, a list of listening ports, a file's owner. Collecting it first matters because:

- **Fixes destroy evidence.** Restarting a service resets its status and starts a new log section; rebooting a VM clears memory, temporary files and running processes. If you reboot first, you may never learn why it broke.
- **Evidence goes in the incident note.** "I ran `df -h` and the data disk showed 100% used" convinces a colleague. "I think it was the disk" does not.
- **Evidence prevents wrong fixes.** If `ss -ltnp` shows the service listening on 8081, you know not to reinstall it.

Where to look, from this course:

| Kind of evidence | Tools |
|---|---|
| Status | `systemctl status`, `systemctl is-active`, `is-enabled`; hypervisor VM state |
| Error messages | The exact text the user, curl or the client prints; `journalctl -u NAME` (the service's own output) |
| Resource graphs and numbers | `df -h`, `du`, `free -h`, `top`, System Monitor (C01-L08) |
| Listening ports | `ss -ltnp` |
| Configuration | The service's settings file (`/etc/brewbase-mini/brewbase.env`), its unit file |
| Data files | `ls -l`, `stat`, the database's own error messages |

**Keep a timeline as you go.** Write the time and what you saw at each step in your notebook, for example `07:52 df -h: /var/lib/brewbase-mini 100%`. You will copy it into the incident note.

**Read-only first.** All the commands above only *look*. Commands that change things (`systemctl restart`, `rm`, `chown`, editing a file) come after the evidence.

### 4.6 Change one thing, then verify as the user

When the evidence points at a cause, make **one** change that addresses it, then re-test. If you change three things at once and the system works, you do not know which change fixed it (so your incident note will be wrong), and one of the other changes may have caused a new problem you will meet next week.

**Verify from the user's point of view.** The user did not complain that a service was inactive; they complained that the menu page did not load. So the final test is loading the menu page the way the user does: from the host browser (through port forwarding or the VM's address), not just `curl 127.0.0.1` inside the VM. In C01-L12 you saw a server that answered on loopback and was unreachable from outside: a check inside the VM would have said "fixed" when it was not.

Also check that you did not break anything else: in brewbase-mini's case, that a new order can be saved, not only that the menu displays.

### 4.7 brewbase-mini v2: the system you will diagnose

brewbase-mini v2 is the C01-L12 server grown into something closer to a real deployment. Same HTTP contract (`/healthz`, `/menu`, `/orders`), plus a small HTML **menu page** at `/`. The differences that matter for troubleshooting:

| Aspect | v1 (C01-L12) | v2 (this lesson) |
|---|---|---|
| How it runs | You start it in a terminal | A **systemd service**, `brewbase-mini.service`, started at boot and restarted if it fails |
| Runs as | Your user | A dedicated **service account** `brewbase` that cannot log in |
| Settings | Environment variables you type | `/etc/brewbase-mini/brewbase.env`, read by systemd (`EnvironmentFile=`) |
| Menu and orders | A Python list in memory | A SQLite database, `/var/lib/brewbase-mini/brewbase.db`, with the `menu_items` and `orders` tables from C01-L14 |
| Data disk | (none) | The data folder is its own small 16 MB disk, mounted on `/var/lib/brewbase-mini` |
| Logs | The terminal | The systemd **journal**: `journalctl -u brewbase-mini` |
| Health | `/healthz` always says ok | `/healthz` checks it can read the database and write to the data disk, and answers `503` with a list of problems if not |

Two design choices make v2 easier to diagnose, and you will see both in real services:

- **Fail fast.** At start-up, v2 checks that it can read its database and write to its data folder. If not, it prints a line starting `brewbase-mini: FATAL` with the reason and exits with status 1, instead of starting and then serving errors. systemd notices the exit and tries again every 3 seconds (`Restart=on-failure`, `RestartSec=3` in the unit file), so the journal shows the reason over and over until the cause is fixed. When the cause is gone, the next attempt succeeds by itself.
- **A separate data disk.** Giving the data its own small filesystem means a runaway file can fill *that* disk without filling the operating system's main disk. Real servers often put application data and logs on separate volumes for the same reason (C02-L14, C24). In the course VM the "disk" is a 16 MB disk-image file, `/var/lib/brewbase-mini.img`, mounted like a real disk; you can see it with `findmnt /var/lib/brewbase-mini`.

The installer, `labs/_shared/brewbase-mini/v2/install.sh`, creates all of this; its header lists every file it creates, and running it again gives a fresh, healthy installation.

### 4.8 Writing a blameless incident note

You met the incident-note template in C01-L06: summary, impact, timeline, evidence, cause, fix, verification, prevention. For a service incident, three parts deserve extra care:

- **Timeline.** Times and facts, in order: when it started (if known), when it was noticed, each important observation, each change, when service was restored. Use the times from your notebook. The timeline lets others see how long each phase took and where time was lost.
- **Cause, per fault.** One line each, with the layer: "Layer 2: the data disk `/var/lib/brewbase-mini` was 100% full because of a 13 MB file `export-tmp/orders-export.tmp`; the service could not write and exited at start-up." Say what you *know* from evidence; mark anything you could not confirm as "probably".
- **Prevention.** At least one idea per cause that would stop it happening again *or catch it sooner*: a disk-usage alert at 80%, a clean-up step in the export job, a check that settings files match the documented port, a monitoring probe that loads the menu page every minute (C22, C25).

**Blameless** means the note describes what happened and why the system allowed it, not who to blame. Compare:

| Blaming | Blameless |
|---|---|
| "Sam restored the database wrongly." | "The database was restored from a backup while working as root, which left the file owned by root. The restore procedure does not include a step to reset ownership." |
| "Someone forgot to delete the export." | "The nightly export writes a temporary file to the data disk and has no clean-up step; when it failed halfway, the file stayed." |

People make mistakes; systems that make mistakes easy, or invisible, are what you can fix. Teams that blame stop hearing about problems, because people hide them. C22 practises blameless incident reviews in depth.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Symptom | What a user or monitor experiences ("page does not load") | The cause |
| Cause | The condition in the system that produces the symptom | The first error message you see (which may itself be a symptom) |
| Layer | A part of the system that depends on those below and serves those above | The OSI network layers (C04), a different, network-only model |
| Layered checklist | One question per layer, asked in a fixed order, with evidence for each | A random list of things to try |
| Evidence | An observation made without changing the system | An assumption or a guess |
| Red herring | Evidence that looks like the cause but is not | A second real fault |
| Fail fast | A program refusing to start, with a clear reason, when a dependency is missing | A crash with no explanation |
| Service account | A user that exists only to run a service, with no login | Your own user account |
| Data disk / volume | A separate filesystem holding an application's data | The OS's main disk |
| Blameless incident note | A record of what happened and why the system allowed it, not who erred | A report that hides mistakes |

## 5. Architecture and working principles

### 5.1 The checklist as a flow

```mermaid
%% C01-D15 Layered troubleshooting checklist
flowchart TD
    S["Symptom, reproduced from the user's side<br/>'the menu page does not load'"] --> L1
    L1{"1 Virtual hardware and network<br/>VM running? adapter connected?<br/>guest has an address?"}
    L1 -->|yes| L2
    L2{"2 Operating system<br/>disk space? memory? CPU?<br/>data disk mounted?"}
    L2 -->|yes| L3
    L3{"3 Process<br/>service active?<br/>enabled at boot?"}
    L3 -->|yes| L4
    L4{"4 Port<br/>listening on the expected<br/>address and port?"}
    L4 -->|yes| L5
    L5{"5 Application<br/>health endpoint 200?<br/>errors in its log?"}
    L5 -->|yes| L6
    L6{"6 Data<br/>database file present,<br/>readable and writable?"}
    L6 -->|yes| V
    L1 -->|no| F
    L2 -->|no| F
    L3 -->|no| F
    L4 -->|no| F
    L5 -->|no| F
    L6 -->|no| F
    F["Collect evidence, then change ONE thing<br/>at the failing layer"] --> R["Re-test from the user's side"]
    R -->|still failing| L1
    V["Verify as the user: the menu loads<br/>from the host browser"] --> N["Write the incident note:<br/>symptom, timeline, cause, fix, prevention"]
    R -->|works| V
```

*Figure C01-D15: the layered troubleshooting checklist used in this lesson and its lab.*

1. Reproduce the symptom exactly as the user experiences it, and write it down with the time.
2. Ask the layer-1 question (virtual hardware and network). If the answer is yes, move up to layer 2, and so on.
3. At the first "no", collect the evidence for that layer, then change one thing that addresses it.
4. Re-test from the user's side. If it still fails, go back through the checklist: either your fix was incomplete or another layer is also broken.
5. When every layer says yes, verify as the user would (host browser, and a test order), then write the incident note.

*Alt text: A top-to-bottom flow. Start by reproducing the symptom from the user's side, then ask one question per layer in order: virtual hardware and network, operating system, process, port, application, data. A "no" at any layer leads to collecting evidence, changing one thing at that layer and re-testing from the user's side; when every layer answers "yes" and the user's request works, write the incident note.*

### 5.2 Where each layer lives in brewbase-mini v2

```text
Host browser ── http://127.0.0.1:8080/ (VirtualBox forwarding) or http://<VM IP>:8080/ (Hyper-V, UTM)
   │
1  VM c01-ubuntu: running? network adapter connected? guest address (hostname -I)?
2  Ubuntu 24.04: data disk /var/lib/brewbase-mini (16 MB image) mounted, not full (df -h)
3  systemd unit brewbase-mini.service: active and enabled; runs python3 as user 'brewbase'
4  socket 0.0.0.0:8080, address and port from /etc/brewbase-mini/brewbase.env (ss -ltnp)
5  brewbase_mini_v2.py: GET / and /healthz answer 200; messages in journalctl -u brewbase-mini
6  /var/lib/brewbase-mini/brewbase.db: owned by brewbase, readable and writable; POST /orders gives 201
```

### 5.3 Working principles

- **One request crosses every layer.** The menu page loading proves all six layers work at that moment; it failing proves at least one does not.
- **The lowest failing layer explains the most.** Fix it first, then re-test before touching anything above.
- **Errors carry location.** "Connection refused" says the machine answered but nothing listens on that port (layers 3-4). A timeout says packets got no answer (layer 1). A `503` from `/healthz` says the application runs but a dependency is unhealthy (layers 2 or 6). A `FATAL` line in the journal says why a process would not start.
- **Services restart themselves; causes do not go away by themselves.** A service in a restart loop is telling you the cause on every attempt; read it rather than restarting it again.

## 6. Real-world engineering examples

**The log file that took down checkout.** An online shop's payment service writes detailed debug logs after a developer turns on extra logging to chase a bug. Over a weekend the logs fill the server's disk. The service cannot write its temporary files, and checkout fails with a generic "500 Internal Server Error". The on-call engineer's first instinct is to roll back the latest release; instead, a 30-second `df -h` shows the disk at 100%. Deleting old logs restores service; the incident note's prevention items are a disk-usage alert at 80%, log rotation (C02-L12), and a reminder in the debugging guide to switch extra logging off again.

**The port that changed in the night.** A team moves a configuration value from a code file to an environment file during a tidy-up and mistypes the port. Nothing breaks until the nightly restart, when the service comes up healthy on the wrong port; the load balancer's health checks fail and the site goes down. `ss -ltnp` on the server shows the service listening, just not where the load balancer expects. The fix is one line; the prevention is a deploy check that compares the listening port with the documented one, and a code review for configuration changes.

**The restore that locked the application out.** After a disk problem, an administrator restores a database file from backup using an administrator account. The file comes back owned by the administrator, not the service account, and the application cannot open it. The application's message is "unable to open database file", which sounds like the file is missing; `ls -l` shows it is there but owned by the wrong user. Ownership is corrected, and the restore procedure gains a final step: "set the owner back to the service account and test the application". This is exactly the data-layer fault in this lesson's lab.

## 7. Technical demonstration

Everything below runs **inside the Ubuntu 24.04 VM** (`c01-ubuntu`). The demonstration installs brewbase-mini v2, looks at it healthy, then breaks it with **one** chosen fault and walks the checklist. The lab will give you two random faults instead. PIDs, times, loop-device numbers and exact sizes on your VM will differ.

> **About the outputs:** brewbase-mini's own messages (its `FATAL` lines, JSON replies and HTML) were produced by running the course code with Python 3. The systemd, journal, `df` and `ls` outputs follow the formats of Ubuntu 24.04's systemd 255 and coreutils, but this lesson's commands have not yet been run on a Linux VM by the authors; treat the exact spacing and numbers as examples.

### 7.1 Install brewbase-mini v2 and look at it healthy

```bash
# Ubuntu 24.04
cd ~/c01-labs/_shared/brewbase-mini/v2
sudo bash install.sh
```

```text
== 1/6 stop any earlier installation (and undo a network fault left by break.sh)
== 2/6 service account 'brewbase'
== 3/6 program files in /opt/brewbase-mini
== 4/6 data disk: /var/lib/brewbase-mini.img mounted on /var/lib/brewbase-mini
== 5/6 settings and database
database ready: /var/lib/brewbase-mini/brewbase.db
== 6/6 systemd service
Created symlink /etc/systemd/system/multi-user.target.wants/brewbase-mini.service → /etc/systemd/system/brewbase-mini.service.
HTTP 200  {"status": "ok", "version": 2}
brewbase-mini v2 is installed and healthy: open http://127.0.0.1:8080/ in the VM's browser
```

`sudo` asks for your password: the installer creates a user, a mounted disk and a systemd unit, which only an administrator may do. "Created symlink" is systemd's way of recording that the service is **enabled**: a link in the list of units started at boot.

Look at each layer once while it is healthy, so you know what "good" looks like:

```bash
# Ubuntu 24.04
systemctl status brewbase-mini --no-pager
```

```text
● brewbase-mini.service - brewbase-mini v2 coffee-shop menu and orders service (C01 course lab)
     Loaded: loaded (/etc/systemd/system/brewbase-mini.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 10:05:12 UTC; 40s ago
   Main PID: 3311 (python3)
      Tasks: 1 (limit: 4553)
     Memory: 9.8M (peak: 10.1M)
        CPU: 98ms
     CGroup: /system.slice/brewbase-mini.service
             └─3311 /usr/bin/python3 -u /opt/brewbase-mini/brewbase_mini_v2.py

Nov 12 10:05:12 c01-ubuntu systemd[1]: Started brewbase-mini.service - brewbase-mini v2 coffee-shop menu and orders service (C01 course lab).
Nov 12 10:05:12 c01-ubuntu python3[3311]: brewbase-mini v2 listening on http://0.0.0.0:8080 (database /var/lib/brewbase-mini/brewbase.db)
```

```bash
# Ubuntu 24.04
df -h /var/lib/brewbase-mini
ss -ltn | grep 8080
ls -l /var/lib/brewbase-mini/brewbase.db
python3 /opt/brewbase-mini/brewbase_client.py menu
```

```text
Filesystem      Size  Used Avail Use% Mounted on
/dev/loop12      14M   30K   13M   1% /var/lib/brewbase-mini
LISTEN 0      5            0.0.0.0:8080       0.0.0.0:*
-rw-r----- 1 brewbase brewbase 16384 Nov 12 10:05 /var/lib/brewbase-mini/brewbase.db
HTTP 200
  1  Espresso            2.40
  2  Double espresso     3.00
  3  Americano           2.80
  4  Flat white          3.40
  5  Cappuccino          3.30
  6  Café au lait        3.20
 11  Masala chai         3.10
```

- The data disk is a **loop device** (`/dev/loop12` here; your number differs): Linux's way of using a file as if it were a disk. Its size is a little under 16 MB because the filesystem needs some space for itself.
- The database belongs to `brewbase`, the account the service runs as, and only that account may write it (`rw-` for the owner, `r--` for the group, nothing for others).
- The menu comes from the database: 7 items are available. The almond croissant in the table is marked `available = 'no'`, so `/menu` leaves it out. The ids are the `item_id` values from C01-L14.

Load `http://127.0.0.1:8080/` in the VM's Firefox: a page titled "Brewbase menu" with the same seven items. From the host, use the forwarding rule or the VM's address from C01-L12.

### 7.2 Break it with one fault

`break.sh` can apply named faults. For the demonstration we choose the data-layer fault:

```bash
# Ubuntu 24.04
sudo bash break.sh --faults db
```

```text
brewbase-mini has been broken with 1 fault(s). Start from the symptom; 'sudo bash break.sh --reveal' shows them afterwards.
```

Now pretend you do not know what it did, and follow the checklist.

### 7.3 Reproduce the symptom

```bash
# Ubuntu 24.04
curl -i http://127.0.0.1:8080/
```

```text
curl: (7) Failed to connect to 127.0.0.1 port 8080 after 0 ms: Couldn't connect to server
```

Notebook: `10:12 curl / -> connection refused (7)`. Refused means the VM answered and nothing listens on 8080. Layers 3 and 4 become strong suspects, but follow the order: the lower layers are quick.

### 7.4 Walk the layers

**Layer 1, virtual hardware and network:**

```bash
# Ubuntu 24.04
hostname -I
```

```text
10.0.2.15
```

The guest has an address. (The curl above went to loopback, which works even without a network; this is why layer 1 needs its own check.) Healthy.

**Layer 2, operating system:**

```bash
# Ubuntu 24.04
df -h / /var/lib/brewbase-mini
free -h | head -n 2
```

```text
Filesystem      Size  Used Avail Use% Mounted on
/dev/sda2        30G   11G   18G  38% /
/dev/loop12      14M   30K   13M   1% /var/lib/brewbase-mini
               total        used        free      shared  buff/cache   available
Mem:           3.8Gi       1.4Gi       1.1Gi        41Mi       1.5Gi       2.4Gi
```

Disks have space, memory is available. Healthy.

**Layer 3, process:**

```bash
# Ubuntu 24.04
systemctl status brewbase-mini --no-pager
```

```text
● brewbase-mini.service - brewbase-mini v2 coffee-shop menu and orders service (C01 course lab)
     Loaded: loaded (/etc/systemd/system/brewbase-mini.service; enabled; preset: enabled)
     Active: activating (auto-restart) (Result: exit-code) since Thu 2026-11-12 10:12:41 UTC; 1s ago
    Process: 3420 ExecStart=/usr/bin/python3 -u /opt/brewbase-mini/brewbase_mini_v2.py (code=exited, status=1/FAILURE)
   Main PID: 3420 (code=exited, status=1/FAILURE)
        CPU: 64ms
```

Here is the first "no". The service is enabled but not running: **activating (auto-restart)** means it exited with an error (`status=1/FAILURE`) and systemd is waiting 3 seconds to try again. Run the command a few times and you will see it alternate between `activating (auto-restart)` and a very short `active (running)`. The status tells you *that* it fails; the journal tells you *why*:

```bash
# Ubuntu 24.04
journalctl -u brewbase-mini -n 6 --no-pager
```

```text
Nov 12 10:12:38 c01-ubuntu systemd[1]: Started brewbase-mini.service - brewbase-mini v2 coffee-shop menu and orders service (C01 course lab).
Nov 12 10:12:38 c01-ubuntu python3[3412]: brewbase-mini: FATAL cannot read database /var/lib/brewbase-mini/brewbase.db: unable to open database file
Nov 12 10:12:38 c01-ubuntu systemd[1]: brewbase-mini.service: Main process exited, code=exited, status=1/FAILURE
Nov 12 10:12:38 c01-ubuntu systemd[1]: brewbase-mini.service: Failed with result 'exit-code'.
Nov 12 10:12:41 c01-ubuntu systemd[1]: brewbase-mini.service: Scheduled restart job, restart counter is at 12.
Nov 12 10:12:41 c01-ubuntu systemd[1]: Started brewbase-mini.service - brewbase-mini v2 coffee-shop menu and orders service (C01 course lab).
```

`-n 6` shows the last six lines; `--no-pager` prints them instead of opening a scrollable viewer. The application's own line (from `python3[3412]`) names the problem: it cannot read its database. The cause is on a **higher** layer (data) than the symptom (process), which is common: a process layer failure is often a messenger. Notebook: `10:13 service restart loop; journal: FATAL cannot read database ... unable to open database file`.

Before jumping to layer 6, finish the quick checks in between, so you do not miss a second fault.

**Layer 4, port:**

```bash
# Ubuntu 24.04
cat /etc/brewbase-mini/brewbase.env
```

```text
# brewbase-mini v2 settings. install.sh copies this file to /etc/brewbase-mini/brewbase.env;
# systemd passes each line to the service as an environment variable. Restart the service after a change.
BREWBASE_HOST=0.0.0.0
BREWBASE_PORT=8080
BREWBASE_DB=/var/lib/brewbase-mini/brewbase.db
```

The settings are as documented. Nothing listens (`ss -ltn | grep 8080` prints nothing), which is explained by layer 3.

**Layer 5, application:** it cannot answer while the process keeps exiting; its log line is the evidence we already have.

**Layer 6, data:**

```bash
# Ubuntu 24.04
ls -l /var/lib/brewbase-mini/
grep '^User=' /etc/systemd/system/brewbase-mini.service
```

```text
total 28
-rw------- 1 root root 16384 Nov 12 10:05 brewbase.db
drwx------ 2 root root 12288 Nov 12 10:05 lost+found
User=brewbase
```

The file exists (so "unable to open" does not mean "missing"), but it is owned by `root` and only root may read or write it (`rw-------`). The service runs as `brewbase`. That is the cause. (`lost+found` is a folder every ext4 filesystem has for its repair tool; ignore it.)

### 7.5 Fix one thing, verify as the user

```bash
# Ubuntu 24.04
sudo chown brewbase:brewbase /var/lib/brewbase-mini/brewbase.db
sudo chmod 640 /var/lib/brewbase-mini/brewbase.db
```

`chown USER:GROUP FILE` changes the owner and group; `chmod 640` sets "owner reads and writes, group reads, others nothing", exactly as the installer left it (C02-L07 explains the numbers). Both are one fix: put the file back as it should be.

You do not need to restart the service: systemd retries every 3 seconds, and the next attempt succeeds now that the cause is gone. Wait a few seconds, then verify from the outside in, ending as the user:

```bash
# Ubuntu 24.04
systemctl is-active brewbase-mini
curl -s http://127.0.0.1:8080/healthz; echo
curl -s -o /dev/null -w '%{http_code}\n' -H 'Content-Type: application/json' -d '{"item_id": 4}' http://127.0.0.1:8080/orders
```

```text
active
{"status": "ok", "version": 2}
201
```

Then reload the menu page in the **host** browser. Notebook: `10:16 chown/chmod db; 10:16 service active, healthz 200, test order 201; 10:17 host browser shows menu`.

Only now look at the answer:

```bash
# Ubuntu 24.04
sudo bash break.sh --reveal
```

```text
faults applied 2026-11-12 10:12: db
```

### 7.6 The five faults and their fingerprints

The lab's `break.sh` chooses two of these five. Learn their **fingerprints**: the evidence each leaves at each layer.

| Fault (layer) | What the user sees | Fingerprint in the evidence | Fix |
|---|---|---|---|
| `network` (1) | Host browser cannot connect or times out; inside the VM, `127.0.0.1` still works | `hostname -I` prints nothing; `nmcli networking` says `disabled` | `nmcli networking on` (it may ask for your password) |
| `disk` (2) | Page does not load | `df -h /var/lib/brewbase-mini` at 100%; journal: `FATAL cannot write to /var/lib/brewbase-mini: No space left on device` | Find the big file with `sudo du -ah /var/lib/brewbase-mini \| sort -h \| tail`, delete it (never the database) |
| `stopped` (3) | Connection refused | `systemctl status`: `inactive (dead)` and `disabled`; no `FATAL` lines after the stop | `sudo systemctl enable --now brewbase-mini` |
| `port` (4) | Connection refused on 8080 | Service `active (running)`; `ss -ltn` shows `0.0.0.0:8081`; settings file says 8081 | Set `BREWBASE_PORT=8080` in `/etc/brewbase-mini/brewbase.env`, then `sudo systemctl restart brewbase-mini` |
| `db` (6) | Connection refused | Restart loop; journal: `FATAL cannot read database ...: unable to open database file`; `ls -l` shows owner `root` | `chown brewbase:brewbase` and `chmod 640` the database file |

`enable --now` combines "enable at boot" and "start now". Settings files are read only when a service starts, so a settings change needs a restart; the other fixes do not, as long as the restart loop is still trying. When two faults combine, the fingerprints combine too: for example `stopped` plus `disk` shows `inactive (dead)` at first, and the `No space left` message only appears after you start the service. That is why you always re-test and walk the checklist again after each fix.

### 7.7 Common errors in the demonstration

- `sudo: install.sh: command not found`: you typed `sudo install.sh`; use `sudo bash install.sh`.
- `ERROR: run me with sudo`: the installer and break script need administrator rights.
- `journalctl` prints `No journal files were opened due to insufficient permissions` or shows nothing: your user is not in the `adm` group (the first user created at install time normally is). Use `sudo journalctl -u brewbase-mini`.
- `Job for brewbase-mini.service failed`, after a restart: the cause is still present; read the journal again.
- The status shows `start request repeated too quickly`: systemd stopped retrying after too many quick failures. Fix the cause, then `sudo systemctl reset-failed brewbase-mini` and `sudo systemctl start brewbase-mini`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB18_Brewbase_Mini_Is_Down/README.md`](../labs/LAB18_Brewbase_Mini_Is_Down/README.md). Summary:

- **Objective:** restore a broken brewbase-mini v2 service using the layer checklist, and write an incident note naming both causes.
- **Environment and cost:** your Ubuntu 24.04 VM `c01-ubuntu` and its hypervisor (tier `local-vm`); free; about 60 minutes per round.
- **You will:** run `setup.sh`, which installs a fresh brewbase-mini v2, shows it working, and applies **two random faults** of the five. You start only from a ticket ("the menu page does not load"), walk the layers, collect evidence with timestamps, fix one thing at a time, verify from the host browser, and write the note. Run `setup.sh` again for a new combination.
- **Validation:** `check.sh` tests every layer from the client's side (network address, data disk, service state, port, health, menu page, a test order); you confirm the host browser and compare your note with `sudo bash break.sh --reveal`.

**Browser practice:** the SIM-NET scenario on this lesson's page lets you diagnose a failing request layer by layer in a guided simulation, with no VM needed. It practises the order of the checklist and reading evidence; the lab practises the real commands.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it hurts | Better |
|---|---|---|
| Restarting or rebooting first | Destroys evidence (status, logs, memory, temporary files); the fault returns | Collect evidence, note it with the time, then change one thing |
| Stopping after the first fix | A second fault stays hidden behind the first | Re-test from the user's side and walk the whole checklist again |
| Testing only with `curl 127.0.0.1` inside the VM | Misses layer-1 and address problems the user still has | Test through the VM's own address and from the host browser |
| Deleting the database to "free space" | Turns an outage into data loss | Look at `du` output carefully; delete only files you can explain |
| `chmod 777` on the database to make the error go away | Lets every user on the machine change the data; hides the real cause | Restore the correct owner (`chown`) and the original permissions (`640`) |
| Editing the settings file and expecting an instant change | Services read settings at start-up | `sudo systemctl restart NAME` after the edit, then check `ss -ltn` |
| Reading only `systemctl status` | It shows the last few log lines at most | `journalctl -u NAME -n 30 --no-pager` for the application's own words |
| `systemctl start` works, but after reboot it is down again | The service is not enabled | `systemctl is-enabled NAME`; `sudo systemctl enable NAME` |
| Fix applied, still "connection refused" | Another layer is still broken, or the service is on another port | `ss -ltn`, then the settings file |
| Host browser fails though `check.sh` passes | The path between host and VM: forwarding rule, the VM's new address (Hyper-V), or browser cache | Re-check the forwarding rule or `hostname -I`; reload without cache (Ctrl+F5) |
| An incident note that says "fixed the server" | Teaches nobody anything; the fault returns | Name each cause, its layer and evidence, the exact fix and a prevention idea |

**Security mistakes.** Never "fix" access problems by widening permissions (`chmod 777`), turning off a firewall, or running the service as root: each one trades a visible outage for an invisible risk. Restore the intended state instead. Do not paste secrets (passwords, tokens) from settings files into incident notes or chat.

**When you are stuck:** say what you know so far out loud or in writing ("layers 1 and 2 are healthy; the process restarts every 3 seconds; the journal says ..."). Very often the next step becomes obvious. In a real team, that summary is also exactly what you would post when asking a colleague for help.

## 10. Best practices

- **Reproduce first, verify last, both as the user.** The same test at both ends of the incident proves the fix.
- **Walk the layers in a fixed order every time**, even when you "already know" the cause. Habits are what keep you calm when you do not know.
- **Write while you work.** Times, commands and what they showed. The incident note then takes five minutes instead of an hour of remembering.
- **Prefer read-only commands until you have evidence.** `status`, `journalctl`, `ss`, `df`, `ls -l` change nothing.
- **One change, one re-test.** Keep a list of every change you made so you can undo it if it was wrong.
- **Restore the intended state, not "something that works".** The installer's settings (owner `brewbase`, mode `640`, port 8080) are the known-good state; return to them.
- **Design for diagnosis.** Services that fail fast with clear messages, expose a health endpoint, log to the journal and keep data on their own volume save hours in every incident. Ask for these properties in the software you run (C22, C25).
- **Turn every incident into prevention.** An alert, a clean-up step, a check in a deploy script. The second occurrence of a known fault should be caught by a machine, not a customer.

## 11. Knowledge check

1. **(Multiple choice)** Which of these is a *cause*, not a symptom?
   a) Customers see an error instead of the menu b) `curl` prints "Couldn't connect to server" c) The settings file sets `BREWBASE_PORT=8081` d) The page takes 30 seconds to load
2. **(Multiple choice)** `systemctl status brewbase-mini` shows `Active: activating (auto-restart) (Result: exit-code)`. What is the most useful next command?
   a) `sudo reboot` b) `journalctl -u brewbase-mini -n 20 --no-pager` c) `sudo bash install.sh` d) `ss -ltn`
3. **(Conceptual)** Explain, with an example from brewbase-mini v2, why the checklist starts at the lowest layer rather than at the application.
4. **(Conceptual)** Why should you collect evidence before restarting a failing service? Give two kinds of evidence a restart or reboot can destroy.
5. **(Practical)** `curl http://127.0.0.1:8080/menu` is refused. `systemctl is-active brewbase-mini` prints `active`. Which command shows where the service is really listening, and what output would point to the `port` fault?
6. **(Scenario)** You fix the full data disk and the service starts. `curl http://127.0.0.1:8080/` now shows the menu inside the VM, but the host browser (VirtualBox forwarding 127.0.0.1:8080 → 8080) still cannot connect, and `hostname -I` prints an empty line. Which layer is still broken, and what is your next step?
7. **(Scenario)** The journal shows `brewbase-mini: FATAL cannot write to /var/lib/brewbase-mini: No space left on device`. `du` shows `brewbase.db` at 16K and `export-tmp/orders-export.tmp` at 13M. A colleague suggests deleting `brewbase.db` "because the app will recreate it". What do you do, and why?
8. **(Practical)** Rewrite this incident-note line so it is blameless and useful: "Priya broke the database by restoring it as root."

Answers with explanations: [`../exercises/L18_answers.md`](../exercises/L18_answers.md)

## 12. Practical assignment

**Write the incident note for a real round of the lab, and a one-page runbook.**

Complete one round of C01-LAB18 (two random faults) without looking at `break.sh --reveal` until you have finished your note. Then produce two documents in your lab notebook.

**Part 1: incident note.** Using the C01-L06 template, write a note for ticket BB-2071 with:

1. A one-sentence summary of what users experienced.
2. A timeline with at least six timestamped entries: symptom reproduced, at least one entry per layer you checked, each change you made, and service restored (verified from the host).
3. For **each** of the two causes: the layer, the evidence that showed it (the command and the key line of output), and the exact fix.
4. Verification: what you tested, from where.
5. At least one prevention idea per cause, phrased blamelessly.

**Part 2: runbook.** A **runbook** is a short, step-by-step guide that on-call engineers follow for a known service. Write a one-page runbook titled "brewbase-mini: menu page does not load" with one numbered step per layer, each giving the exact command to run, what healthy output looks like, and where to go next if it is unhealthy.

**Acceptance criteria:**

- `bash check.sh` printed `All checks passed.` at the end of your round, and the host browser shows the menu (screenshot).
- The note names both causes that `sudo bash break.sh --reveal` lists, each with its correct layer.
- Every cause has evidence from a command output, not an assumption.
- The timeline shows evidence collected *before* each change.
- Prevention ideas are blameless and specific (who or what would do what).
- The runbook covers all six layers in checklist order, with commands that work as written on Ubuntu 24.04.

Hints (open only after a real attempt): [`../exercises/L18_hints.md`](../exercises/L18_hints.md) · Reference solution (open last): [`../exercises/L18_solution.md`](../exercises/L18_solution.md)

## 13. Lesson summary

- A **symptom** is what the user sees; a **cause** is the condition that produces it. One symptom can have causes on any layer, and an incident can have more than one cause.
- The course's six layers are **virtual hardware and network, operating system, process, port, application, data**; each depends on those below, so the **lowest failing layer** explains the most.
- **Reproduce the symptom as the user, walk the layers bottom-up, collect evidence before changing anything, change one thing at a time, and verify as the user.**
- Key evidence: `hostname -I`, `df -h`, `systemctl status`, `journalctl -u`, `ss -ltn`, the settings file, `curl /healthz`, `ls -l` on the data file.
- brewbase-mini v2 runs as a **systemd service** under its own account, reads settings from `/etc/brewbase-mini/brewbase.env`, keeps data in SQLite on its own **data disk**, and **fails fast** with `FATAL` lines in the journal; systemd retries every 3 seconds.
- A **blameless incident note** records symptom, timeline, cause per fault with evidence, fix, verification and prevention, and describes what the system allowed rather than who erred.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) (Professor Messer): the troubleshooting-methodology videos present a widely used step-by-step troubleshooting process that complements this lesson's layer checklist.
- [The Twelve-Factor App](https://12factor.net/) (Adam Wiggins and community): the "Config", "Logs" and "Disposability" factors explain why settings files, logging to a stream the platform collects, and fast, clean start-up and shutdown make services easier to operate and diagnose.
- [Operating Systems: Three Easy Pieces](https://pages.cs.wisc.edu/~remzi/OSTEP/) (Remzi and Andrea Arpaci-Dusseau): the persistence chapters explain what filesystems do underneath when a disk fills or a file cannot be opened.
