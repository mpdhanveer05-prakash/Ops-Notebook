---
id: C02-L11
course: C02
module: C02-M4
title: systemd - writing and managing services
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C02-L10, C02-L09]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with systemd 255 (C02-L02)", "rocky1: Rocky Linux 9 with systemd 252 (C02-L02)", "systemctl, systemd-analyze, systemd-cgtop, systemd-run, journalctl", "Python 3.12 (Ubuntu) / 3.9 (Rocky) to run the orders-api stub", "curl"]
diagrams: [C02-D08]
labs: [C02-LAB11]
browser: {runtime: checker, mode: practice, engine: CHK-UNIT}
deprecations: [DEP-06]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# systemd - writing and managing services

## 1. Lesson introduction

Brewbase's orders API runs on ubu1. Today it is started by hand: someone logs in, runs `nohup python3 orders_api.py &`, and logs out. When the server reboots for a kernel update, nobody remembers to start it. When it crashes at 03:00, it stays down until the morning. It runs as whoever started it, sometimes root. Its output goes to a file in someone's home directory. And last month a memory leak in it pushed the whole server into swap.

Every one of those problems is solved by turning the program into a **systemd service**: a small text file that tells systemd, the init system on both Ubuntu and Rocky, to start the program at boot as a dedicated user, with a fixed environment and working directory, restart it when it fails, send its output to the journal, cap its memory and CPU, and keep it away from files it has no business touching.

You read services in C01-L09 and C02-L10 (status, enabled, active). This lesson teaches you to **write** them and **operate** them: the states a unit moves through, where unit files live and which one wins, how to change a packaged service without editing its file, how cgroup v2 resource limits work, and which sandboxing options make a service safer at almost no cost. The lab installs Brewbase's orders-api stub as `brewbase-orders.service`; C02-L12 reads its logs and C02-L13 troubleshoots it when it breaks.

**The problem this lesson solves:** programs started by hand do not survive reboots, crashes or logouts, run with the wrong identity and can take the server down with them. A unit file makes a service's start, identity, environment, restart policy, limits and confinement explicit, repeatable and reviewable.

## 2. Prerequisites

- You can read `systemctl status` and know the difference between enabled and active ([C01-L09](../../01_IT_Fundamentals/lessons/L09_Applications_And_Services_How_Software_Runs.md), section 4.7).
- You can find processes, read their states and send SIGTERM and SIGKILL, and you know what PID 1 does ([C02-L10](L10_Processes_Signals_And_Job_Control.md)).
- You can install packages and know that Ubuntu starts packaged services while Rocky does not ([C02-L09](L09_Package_Management_With_Apt_And_Dnf.md)).
- You can create a service account with `useradd -r -s /usr/sbin/nologin` ([C02-L06](L06_Users_Groups_And_Sudo.md)) and set ownership and modes ([C02-L07](L07_Permissions_Ownership_Special_Bits_And_ACLs.md)).

**Self-check:**
1. A service shows `disabled` and `active (running)`. What happens at the next reboot?
2. Which signal does a service manager send first when stopping a process, and what does it send if the process does not exit?
3. Why should a web API not run as root?

## 3. Learning objectives

After this lesson you will be able to:

1. **Control** services with `systemctl` and **explain** unit states (loaded, active, enabled, failed).
2. **Write** a service unit for an application that runs as a dedicated user, with environment configuration and automatic restart.
3. **Override** a packaged unit with a drop-in instead of editing it in place.
4. **Limit** a service's memory and CPU with systemd resource controls on cgroup v2, and **apply** basic sandboxing options.

## 4. Conceptual explanation

### 4.1 systemd and units

**systemd** is the init system and service manager of Ubuntu, Rocky, Debian, Fedora, SUSE and most other distributions. The kernel starts it as PID 1 (C02-L10); it then starts everything else in the right order, supervises services while they run and stops them at shutdown.

Everything systemd manages is a **unit**, described by a **unit file** whose suffix gives its type:

| Type | Manages | Example |
|---|---|---|
| `.service` | A process or group of processes | `ssh.service`, `nginx.service`, `brewbase-orders.service` |
| `.socket` | A listening socket; starts a service on the first connection | `ssh.socket` on Ubuntu 24.04 |
| `.timer` | A schedule that starts a service | `apt-daily.timer`, `logrotate.timer` (scheduling in C06) |
| `.target` | A named group of units, used as a synchronisation point or boot goal | `multi-user.target`, `network-online.target` |
| `.mount` / `.automount` | A mounted filesystem (generated from `/etc/fstab`) | `boot.mount` (C02-L15) |
| `.path` | Watches a file or directory and starts a service on change | |
| `.slice` / `.scope` | Groups of processes for resource control | `system.slice`, `user-1000.slice` |

Units are related by **dependencies** ("start this too") and **ordering** ("start this after that"), so systemd can start many units in parallel and still respect the necessary order.

### 4.2 Controlling services: systemctl

| Command | Effect |
|---|---|
| `systemctl status UNIT` | State, recent journal lines, main PID, cgroup, memory and CPU used |
| `sudo systemctl start` / `stop` / `restart UNIT` | Now: start, stop (SIGTERM then SIGKILL), stop and start |
| `sudo systemctl reload UNIT` | Ask the service to re-read its configuration without stopping (only if the unit defines `ExecReload=`) |
| `sudo systemctl reload-or-restart UNIT` | Reload if supported, otherwise restart |
| `sudo systemctl enable` / `disable UNIT` | At boot: create or remove the links that make boot start it. `--now` also starts or stops it immediately |
| `sudo systemctl mask` / `unmask UNIT` | Make it impossible to start at all (links the unit to `/dev/null`); stronger than disable |
| `systemctl is-active` / `is-enabled` / `is-failed UNIT` | One-word answers with exit codes, for scripts |
| `systemctl list-units --type=service` | Loaded service units (add `--all` for inactive ones, `--state=running` to filter) |
| `systemctl list-units --failed` (or `systemctl --failed`) | Units in the failed state: the first command after any incident or reboot |
| `systemctl list-unit-files --type=service` | Every installed unit file and its enablement state |
| `systemctl cat UNIT` | The unit file **plus every drop-in**, as systemd sees them |
| `systemctl show UNIT -p PROP` | Any property, as systemd computed it (`MainPID`, `User`, `MemoryMax`, `NRestarts`) |
| `sudo systemctl daemon-reload` | Re-read all unit files after you change them |
| `sudo systemctl reset-failed UNIT` | Clear the failed state and the start-limit counter |

Unit names can omit `.service`: `systemctl status ssh` means `ssh.service`. Read-only commands work without `sudo`; changes need root.

### 4.3 Unit states: four separate questions

`systemctl status` and `list-units` answer four independent questions, which beginners often merge:

| Question | Field | Values you will see |
|---|---|---|
| Could systemd read the unit file? | **LOAD** (`Loaded:`) | `loaded`; `not-found` (no such unit); `bad-setting` (systemd rejected a setting); `masked` |
| Is it running now? | **ACTIVE** (`Active:`) | `active`, `inactive`, `activating`, `deactivating`, `reloading`, `failed` |
| What exactly is it doing? | **SUB** (in brackets) | For services: `running`, `exited` (oneshot that finished), `dead`, `auto-restart` (waiting to restart), `start` |
| Will boot start it? | **Unit file state** (in `Loaded:`, and `is-enabled`) | `enabled`, `disabled`, `static` (no `[Install]` section; started only as a dependency), `masked`, `alias`, `indirect`; `preset:` shows the distribution's default |

So `Loaded: loaded (...; enabled; preset: enabled)` with `Active: failed (Result: exit-code)` means: the file is fine, boot will try to start it, and the last attempt failed with a non-zero exit status. Diagram C02-D08 (section 5) shows how ACTIVE changes.

### 4.4 Where unit files live, and which one wins

| Directory | Who writes it | Precedence |
|---|---|---|
| `/etc/systemd/system/` | **You**, the administrator (also links created by `enable`) | Highest |
| `/run/systemd/system/` | Runtime units (generated, transient) | Middle |
| `/usr/lib/systemd/system/` | **Packages** (on Ubuntu, `/lib/systemd/system` is the same directory through the `/usr` merge) | Lowest |

A file with the same name in a higher directory **replaces** the lower one completely. Package updates overwrite files in `/usr/lib/systemd/system/` but never touch `/etc/systemd/system/`. Hence the rules:

- **Your own services** go in `/etc/systemd/system/NAME.service`.
- **Never edit a packaged unit in `/usr/lib/...`**: the next package update reverts your change silently. Use a drop-in (section 4.7).
- **After any change, run `sudo systemctl daemon-reload`**, or systemd keeps using the old version and `systemctl status` warns `Warning: The unit file, source configuration file or drop-ins of NAME changed on disk. Run 'systemctl daemon-reload' to reload units.`

`systemd-analyze verify /etc/systemd/system/NAME.service` checks a unit file for errors before you use it; `systemd-delta` lists every override and drop-in on the system.

### 4.5 Anatomy of a service unit

Here is the unit you will build in the lab, with each line explained below. Lines starting with `#` are comments.

```ini
[Unit]
Description=Brewbase orders API (C02 course stub)
Documentation=file:/opt/brewbase/orders_api.py
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
Type=simple
User=brewbase
Group=brewbase
WorkingDirectory=/opt/brewbase
EnvironmentFile=/etc/brewbase/orders.env
Environment=ORDERS_PORT=8000
ExecStart=/usr/bin/python3 /opt/brewbase/orders_api.py
Restart=on-failure
RestartSec=2
# resource limits (section 4.8) and sandboxing (section 4.9)
MemoryMax=256M
CPUQuota=50%
TasksMax=64
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=full
ProtectHome=yes

[Install]
WantedBy=multi-user.target
```

**`[Unit]`: what it is and how it relates to others.**

- `Description=` appears in status and logs. `Documentation=` points people to docs (a URL or `man:` page).
- `After=` and `Wants=`: ordering and dependency, explained in section 4.6.
- `StartLimitIntervalSec=` and `StartLimitBurst=`: if the service is started more than *Burst* times within *Interval*, systemd stops trying and marks it `start-limit-hit`. The defaults are 5 starts in 10 seconds. These two belong in `[Unit]`, not `[Service]`.

**`[Service]`: how to run it.**

- `Type=` tells systemd when the service counts as started:

  | Type | Started when | Use for |
  |---|---|---|
  | `simple` (default) | Immediately after the process is forked | Programs that stay in the foreground (most modern services, including the stub) |
  | `exec` | After the program was successfully executed | Like simple, but a missing binary makes `start` fail visibly |
  | `notify` | The program tells systemd "READY" through `sd_notify` | Programs written for systemd (nginx does not; many databases and `sshd` on some distributions do) |
  | `forking` | The started process exits after forking a background child | Old-style daemons; needs `PIDFile=` |
  | `oneshot` | The process has finished | Scripts that do one job (often with `RemainAfterExit=yes`) |

- `ExecStart=` is the command, with an **absolute path**. It is **not** run by a shell: no pipes, redirections, `&&`, globbing or `~`. If you need them, run a script, or `ExecStart=/bin/sh -c '...'`. `ExecStartPre=` runs commands before, `ExecReload=` defines what `reload` does (for example `/bin/kill -HUP $MAINPID`).
- `User=` and `Group=`: the identity. **Without `User=`, the service runs as root.** Supplementary groups come from the user's memberships at start (and `SupplementaryGroups=`).
- `WorkingDirectory=`: the working directory; without it, a system service starts in `/` (the cause of a C01-L09 example).
- `Environment=VAR=value` sets variables in the unit; `EnvironmentFile=PATH` reads `VAR=value` lines from a file (comments with `#` allowed; no `export`, no shell expansion). A `-` before the path (`EnvironmentFile=-/etc/...`) makes the file optional. **Precedence:** a variable set in an `EnvironmentFile=` **overrides** the same variable set with `Environment=`, whatever the order of the lines; among several `Environment=` lines (including those in drop-ins), the last one wins.
- `Restart=`: `no` (default), `on-failure` (restart after a non-zero exit, a crash signal such as SIGKILL or SIGSEGV, or a timeout; **not** after `systemctl stop` or a clean exit), `always` (also after clean exits), `on-abnormal`. `RestartSec=` is the delay (default 100 ms; set something like 2-5 s so a crash loop does not spin).
- `TimeoutStopSec=` (default 90 s) is how long systemd waits after SIGTERM before SIGKILL; `KillSignal=` changes the first signal.

**`[Install]`: what `enable` does.** `WantedBy=multi-user.target` means `systemctl enable` creates the link `/etc/systemd/system/multi-user.target.wants/brewbase-orders.service`, so starting `multi-user.target` at boot pulls this service in. A unit without `[Install]` is `static`: it can only be started by hand or as a dependency.

### 4.6 Ordering versus dependency

Two different questions, answered by different directives:

| Directive | Kind | Meaning |
|---|---|---|
| `Wants=B` | Dependency (weak) | Starting this unit also starts B; if B fails, this one still starts |
| `Requires=B` | Dependency (strong) | Also starts B; if B fails to start, this one fails; if B is stopped, this one is stopped |
| `BindsTo=B` | Dependency (stronger) | Like `Requires=`, and this unit also stops if B stops or disappears unexpectedly |
| `After=B` / `Before=B` | **Ordering only** | If both are being started, start this one after (before) B finishes starting. Pulls nothing in |

Dependencies without ordering start both **in parallel**. So you almost always combine them: `Wants=network-online.target` plus `After=network-online.target` means "make sure the network-online target is reached, and do not start me before it". `After=` alone pulls nothing in: if nothing else starts B, the ordering is simply ignored. Prefer `Wants=` over `Requires=` unless the service really cannot run without the other unit.

For a web service, `network-online.target` (the network is configured) matters only if the program must reach other machines at start-up or bind to a specific non-local address; a service binding `127.0.0.1` or `0.0.0.0` usually needs nothing. For a database dependency on the same host, use `After=postgresql.service` and `Wants=postgresql.service`.

### 4.7 Targets

A **target** groups units into a state the system can be in. At boot systemd starts the **default target** and everything it pulls in:

| Target | Meaning | Old SysV runlevel |
|---|---|---|
| `multi-user.target` | Full multi-user system with networking, no graphical login: the default on servers | 3 |
| `graphical.target` | `multi-user.target` plus a graphical login | 5 |
| `rescue.target` | Single-user rescue shell with local filesystems mounted | 1 |
| `emergency.target` | Minimal shell, root filesystem read-only | (none) |

`systemctl get-default` shows the default (`multi-user.target` on ubu1 and rocky1); `sudo systemctl set-default multi-user.target` changes it; `sudo systemctl isolate rescue.target` switches now (C02-L23 uses these for recovery). `systemctl list-dependencies multi-user.target` shows what a target pulls in.

### 4.8 Changing a unit without editing it: drop-ins

A **drop-in** is a small file in `/etc/systemd/system/UNIT.d/*.conf` containing only the settings you want to add or change. systemd reads the main unit, then the drop-ins in alphabetical order, and later settings win. Drop-ins survive package updates and document exactly what you changed.

```bash
sudo systemctl edit nginx            # opens an editor on /etc/systemd/system/nginx.service.d/override.conf
sudo systemctl edit --full nginx     # copies the whole unit to /etc/systemd/system/ (avoid: you now own all of it)
systemctl cat nginx                  # shows the unit followed by each drop-in, with its path
sudo systemctl revert nginx          # removes your drop-ins and /etc copies, back to the package's unit
```

`systemctl edit` writes the file, then runs `daemon-reload` for you; you still need to restart the service for most changes to take effect. You can also create drop-ins with any editor, using a descriptive name such as `10-port.conf`, followed by `sudo systemctl daemon-reload`.

**Settings that accumulate.** Most settings in a drop-in simply replace earlier values. List-type settings **add** to earlier values instead: `ExecStart=` (for non-oneshot services only one is allowed), `Environment=`, `After=`, `Wants=`. To replace them, first **reset** with an empty assignment:

```ini
[Service]
ExecStart=
ExecStart=/usr/bin/python3 /opt/brewbase/orders_api.py --verbose
```

Forgetting the empty `ExecStart=` line gives `Service has more than one ExecStart= setting, which is only allowed for Type=oneshot services. Refusing.` and the unit becomes `bad-setting`.

**Why not edit in place?** `apt upgrade` or `dnf upgrade` replaces the packaged file and silently removes your change, and nobody can see what was changed. With a drop-in, `systemctl cat` and `systemd-delta` show it immediately.

### 4.9 Resource control on cgroup v2

The kernel's **control groups (cgroups)** put processes into a hierarchy and account for and limit their CPU, memory, I/O and number of tasks. systemd places every service into its own cgroup (`/system.slice/brewbase-orders.service`), which is why `systemctl status` can show memory and CPU **for the whole service**, including its child processes, and why stopping a service reliably kills all its processes.

Ubuntu 24.04 and Rocky 9 both use **cgroup v2** (the "unified hierarchy"); check with `stat -fc %T /sys/fs/cgroup` (prints `cgroup2fs`). cgroup v1 is in maintenance mode and Kubernetes now refuses to run on it by default (DEP-06); if old guides mention `MemoryLimit=` or `CPUShares=`, those are the v1-era names.

| Directive | Effect |
|---|---|
| `MemoryMax=256M` | Hard limit: if the service's processes need more, the kernel reclaims memory from them and, failing that, the OOM killer kills a process in the service (result `oom-kill`) |
| `MemoryHigh=200M` | Soft limit: above it, the service is throttled and its memory reclaimed aggressively, before the hard limit is reached |
| `CPUQuota=50%` | At most half of one CPU's time (200% = two CPUs) |
| `CPUWeight=` | Relative share when CPUs are contended (default 100; range 1-10000), the cgroup equivalent of nice |
| `TasksMax=64` | At most 64 processes and threads: stops fork bombs and thread leaks |
| `IOWeight=` | Relative share of disk I/O (where the I/O scheduler supports it) |

`systemctl show brewbase-orders -p MemoryMax -p MemoryCurrent -p CPUQuotaPerSecUSec -p TasksMax` shows the effective values (memory in bytes: `256M` = 268435456; a 50% quota shows as `500ms` of CPU per second). `systemd-cgtop` is a live `top` per cgroup. `sudo systemctl set-property brewbase-orders MemoryMax=300M` changes a limit on a running service and saves it as a drop-in (under `/etc/systemd/system.control/`); add `--runtime` to make it temporary.

A memory limit protects the rest of the server from one leaking service: the leaking service is killed and restarted (with `Restart=on-failure`) instead of the whole machine running out of memory (C02-L16).

### 4.10 Sandboxing in outline

systemd can confine a service with a few lines, using the same kernel features as containers (namespaces, capabilities, seccomp). Four options cost almost nothing and should be in every new unit:

| Option | Effect |
|---|---|
| `NoNewPrivileges=yes` | The service and its children can never gain privileges (setuid programs and file capabilities are ignored) |
| `PrivateTmp=yes` | The service gets its own empty `/tmp` and `/var/tmp`, invisible to others and removed when it stops |
| `ProtectSystem=full` | `/usr`, `/boot` (and `/efi`) and **`/etc`** are read-only for the service; `=strict` makes the **whole** filesystem read-only except paths you list in `ReadWritePaths=` (and the directories below) |
| `ProtectHome=yes` | `/home`, `/root` and `/run/user` appear empty and inaccessible (`read-only` is a softer variant) |

Related helpers: `StateDirectory=brewbase`, `LogsDirectory=brewbase` and `CacheDirectory=` create `/var/lib/brewbase`, `/var/log/brewbase`, `/var/cache/...` owned by the service user at start and keep them writable under `ProtectSystem=strict`. `AmbientCapabilities=CAP_NET_BIND_SERVICE` lets a non-root service bind port 80 or 443 (C02-L07 section 4.11). `DynamicUser=yes` creates a throw-away user for each run.

`systemd-analyze security brewbase-orders` scores a unit's exposure (from 0 "safe" to 10 "unsafe") and lists every option it could still use. Treat the score as a checklist, not a target: test each option you add, because a too-strict option (for example `ProtectSystem=strict` without `ReadWritePaths=` for a log directory) makes the service fail with `Read-only file system`. C02-L21 returns to hardening.

### 4.11 Socket activation in outline: ssh.socket on Ubuntu 24.04

With **socket activation**, systemd itself listens on a port through a `.socket` unit and starts the matching service only when the first connection arrives, handing over the listening socket. Benefits: faster boot, services that use no memory until needed, and connections that queue instead of failing while a service restarts.

Ubuntu 24.04 uses this for SSH: `ssh.socket` listens on port 22 and starts `ssh.service` on demand. Consequences you will meet:

- Right after boot, before anyone has connected, `systemctl status ssh` shows `inactive` although port 22 is open: the socket holds it. Check `systemctl status ssh.socket`.
- The listening port comes from the socket unit, which Ubuntu generates from `Port` lines in `sshd_config` at boot or on `daemon-reload`. After changing the port: `sudo systemctl daemon-reload && sudo systemctl restart ssh.socket`. C02-L19 covers it in full.

Rocky 9 runs `sshd.service` as a classic always-running service.

### 4.12 Transient units with systemd-run

`systemd-run` starts a command as a temporary unit, with the same supervision, logging and limits as a real one, without writing a file:

```bash
sudo systemd-run --unit=reindex --property=MemoryMax=200M /usr/local/bin/reindex.sh
journalctl -u reindex -f
systemd-run --user --unit=export ~/export.sh     # in your own user manager, no sudo
```

It is the professional answer to "I need this long command to keep running after I log out" (C02-L10): its output goes to the journal, and you can stop it with `systemctl stop reindex`.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Unit / unit file | Anything systemd manages / its configuration file | A process |
| Service, socket, timer, target | Unit types: a process, a listening socket, a schedule, a group of units | Each other |
| Loaded / active / enabled | File parsed / running now / started at boot | Each other |
| `static` | Unit without `[Install]`; started only by other units or by hand | Disabled |
| `masked` | Linked to `/dev/null`; cannot be started | Disabled |
| daemon-reload | Make systemd re-read unit files | Restarting services |
| Drop-in | `UNIT.d/*.conf` file that adds or overrides settings | Editing the unit file |
| `Wants=` / `Requires=` | Dependencies: also start that unit (weak / strong) | `After=` (ordering only) |
| `Restart=on-failure` | Restart after errors and crash signals, not after a stop or clean exit | `Restart=always` |
| Start limit | Maximum starts in an interval; then `start-limit-hit` | A restart delay |
| cgroup v2 | Kernel mechanism grouping processes for accounting and limits | cgroup v1 (legacy) |
| `MemoryMax` / `MemoryHigh` | Hard limit (OOM kill) / soft limit (throttle) | Swap limits |
| Sandboxing | Restricting what a service may see and do | Running it as root "for safety" |
| Socket activation | systemd listens and starts the service on the first connection | A service listening by itself |

## 5. Architecture and working principles

```mermaid
%% C02-D08 systemd unit states and transitions
stateDiagram-v2
    [*] --> inactive: unit file loaded (daemon-reload)
    inactive --> activating: systemctl start, or boot if enabled
    activating --> active: main process running (Type=simple/exec) or READY (Type=notify)
    activating --> failed: ExecStart error, exit != 0, timeout
    active --> reloading: systemctl reload (ExecReload=)
    reloading --> active: reload done
    active --> deactivating: systemctl stop (SIGTERM, then SIGKILL after TimeoutStopSec)
    deactivating --> inactive: all processes gone
    active --> failed: main process crashes, is killed or exits != 0
    failed --> autorestart: Restart=on-failure or always
    autorestart --> activating: after RestartSec
    autorestart --> failed: start-limit-hit (StartLimitBurst in StartLimitIntervalSec)
    failed --> inactive: systemctl reset-failed
    failed --> activating: systemctl start / restart
    note right of inactive
        Enabled or disabled is separate:
        it only decides whether boot
        (WantedBy= target) starts the unit.
    end note
```

*Figure C02-D08: the ACTIVE state of a service unit and what moves it. `autorestart` is shown by systemctl as `activating (auto-restart)`.*

1. **Loaded, inactive.** After `daemon-reload` (or at boot) systemd has parsed the unit; nothing runs yet.
2. **Activating.** `systemctl start`, a dependency, a socket or the boot target starts it. systemd creates a cgroup, switches to `User=`, sets the environment and working directory, applies limits and sandboxing, then executes `ExecStart=`. Errors at this stage produce the special `2xx` statuses (`203/EXEC`, `217/USER`, `200/CHDIR`; C02-L13).
3. **Active.** For `Type=simple`, as soon as the process exists; for `exec`, once it was executed; for `notify`, when the program reports ready. systemd watches the **main PID** and the whole cgroup.
4. **Reloading.** `systemctl reload` runs `ExecReload=` and returns to active.
5. **Deactivating, inactive.** `systemctl stop` sends `KillSignal=` (SIGTERM) to the processes in the cgroup, waits `TimeoutStopSec=`, then SIGKILL. A deliberate stop is never a failure and never triggers `Restart=`.
6. **Failed.** The process exited with a non-zero status, was killed by a signal systemd counts as unclean (SIGKILL, SIGSEGV, SIGABRT...), or timed out. The **Result** records why: `exit-code`, `signal`, `timeout`, `oom-kill`, `core-dump`.
7. **Auto-restart.** With `Restart=on-failure`, systemd waits `RestartSec=` and starts it again. If that happens more than `StartLimitBurst=` times within `StartLimitIntervalSec=`, it gives up: `failed (Result: start-limit-hit)`, until `reset-failed` or the interval passes.

**Enabled is not a state in this diagram.** `enable` only creates the `WantedBy=` link. A unit can be enabled and failed, or disabled and active, as C01-L09 warned.

*Alt text: A state diagram of a systemd service. An inactive unit becomes activating when started, active when its process is running, reloading during a reload, deactivating when stopped and then inactive again; a crash or failed start makes it failed, from which Restart= can bring it back through auto-restart until the start limit is hit. Enabled or disabled is a separate setting that only decides whether boot starts it.*

**What systemd does at boot, in order.** The kernel starts systemd; it reads all unit files, runs **generators** (which turn `/etc/fstab` into mount units and, on Ubuntu, `sshd_config` ports into the `ssh.socket` settings), determines the default target, computes the transaction of every unit that target pulls in through `Wants=`/`Requires=` (including every `.wants/` link created by `enable`), orders it by `After=`/`Before=`, and starts as much as possible in parallel. `systemd-analyze blame` and `systemd-analyze critical-chain` show what took the time.

## 6. Real-world engineering examples

**The unit that worked until the package update.** An administrator raised `LimitNOFILE` for a packaged web server by editing its unit in `/usr/lib/systemd/system/`. Two months later a routine security update replaced the file; the limit silently went back to the default, and the server started refusing connections under the next traffic peak with `Too many open files`. The fix was a drop-in (`systemctl edit`), which survives updates and shows up in `systemctl cat`. The team added `systemd-delta --type=overridden,extended` to their monthly server review.

**A memory leak contained.** A Python worker in another team leaked about 50 MB an hour. Without limits, it eventually pushed its host into swap and every service on the machine slowed down. With `MemoryMax=512M` and `Restart=on-failure`, the kernel killed only the worker when it reached the limit, systemd restarted it in two seconds, and the journal recorded `A process of this unit has been killed by the OOM killer` with a timestamp the developers used to find the leak. The limit was the safety net, not the fix.

**Root by omission.** A security review found a reporting service running as root. Nobody had decided that: its unit simply had no `User=` line. It was moved to a dedicated account with `NoNewPrivileges=yes`, `ProtectSystem=strict`, `ReadWritePaths=` for its output directory and `PrivateTmp=yes`. `systemd-analyze security` went from "UNSAFE" to "MEDIUM", and the review added "every unit has `User=`" to the team's deployment checklist.

## 7. Technical demonstration

Run these on **ubu1** unless the heading says otherwise. Names in square brackets are what Rocky uses (`crond` instead of `cron`, `sshd` instead of `ssh`). PIDs, times and memory figures differ on your machine.

### 7.1 Explore what systemd runs (Ubuntu 24.04)

```bash
systemctl get-default
systemctl --failed --no-pager
systemctl list-unit-files --type=service --state=enabled --no-pager | head -n 5
systemctl status cron --no-pager | head -n 4
systemctl cat cron | head -n 3
stat -fc %T /sys/fs/cgroup
```

```text
multi-user.target
  UNIT LOAD ACTIVE SUB DESCRIPTION
0 loaded units listed.
UNIT FILE                          STATE   PRESET
apparmor.service                   enabled enabled
...
● cron.service - Regular background program processing daemon
     Loaded: loaded (/usr/lib/systemd/system/cron.service; enabled; preset: enabled)
     Active: active (running) since Thu 2026-11-12 08:02:13 UTC; 6h ago
       Docs: man:cron(8)
# /usr/lib/systemd/system/cron.service
[Unit]
Description=Regular background program processing daemon
cgroup2fs
```

- `0 loaded units listed.` under `--failed` is what a healthy server shows.
- `systemctl cat` starts with a comment naming the file it read, which is how you find out where a unit lives.
- `cgroup2fs` confirms cgroup v2.

### 7.2 Override a packaged unit with a drop-in (Ubuntu 24.04 [Rocky: crond])

```bash
sudo mkdir -p /etc/systemd/system/cron.service.d
printf '[Service]\nNice=5\n' | sudo tee /etc/systemd/system/cron.service.d/10-nice.conf
sudo systemctl daemon-reload
sudo systemctl restart cron
systemctl cat cron | tail -n 3
systemctl show cron -p Nice
ps -o ni= -p "$(systemctl show -p MainPID --value cron)"
```

```text
[Service]
Nice=5
# /etc/systemd/system/cron.service.d/10-nice.conf
[Service]
Nice=5
Nice=5
  5
```

The package's file in `/usr/lib/systemd/system/` is untouched; `systemctl status cron` now also shows a `Drop-In:` line. Undo it with `sudo systemctl revert cron` (it removes the drop-in directory and reloads) and restart cron. `sudo systemctl edit cron` does the same through an editor, saving to `override.conf`.

### 7.3 A limit that works: OOM kill in a transient unit (Ubuntu 24.04)

```bash
sudo systemd-run --unit=l11-memtest -p MemoryMax=50M -p MemorySwapMax=0 \
  python3 -c 'import time; b = bytearray()
while True:
    b.extend(bytes(10 * 1024 * 1024)); time.sleep(0.2)'
sleep 5
systemctl status l11-memtest --no-pager | sed -n 3p
journalctl -u l11-memtest --no-pager | tail -n 2
sudo systemctl reset-failed l11-memtest
```

```text
Running as unit: l11-memtest.service; invocation ID: ...
     Active: failed (Result: oom-kill) since Thu 2026-11-12 14:40:21 UTC; 3s ago
... l11-memtest.service: A process of this unit has been killed by the OOM killer.
... l11-memtest.service: Failed with result 'oom-kill'.
```

The program grows by 10 MiB every 0.2 seconds; at 50 MiB the kernel kills it, and only it. `MemorySwapMax=0` stops the cgroup from escaping into swap so the effect is quick. The exact journal wording may vary slightly between systemd versions.

### 7.4 Score a unit's sandboxing (Ubuntu 24.04)

```bash
systemd-analyze security cron --no-pager | tail -n 1
systemd-analyze security --no-pager | head -n 5
```

```text
→ Overall exposure level for cron.service: 9.6 UNSAFE 😨
UNIT                                 EXPOSURE PREDICATE HAPPY
...
```

The figures are examples. Most packaged services score high because they were written before these options existed; that is a reason to add options in drop-ins after testing, not to panic. You will compare `brewbase-orders.service` before and after sandboxing in the lab.

### 7.5 Socket activation (Ubuntu 24.04)

```bash
systemctl list-sockets --no-pager | grep -E 'LISTEN|ssh'
systemctl is-active ssh.socket ssh.service
```

```text
LISTEN                          UNIT                            ACTIVATES
[::]:22                         ssh.socket                      ssh.service
active
active
```

`ssh.service` is active because you are connected through it; on a server nobody has logged into since boot it can be `inactive` while `ssh.socket` holds port 22. On rocky1, `systemctl list-sockets` shows no SSH socket: `sshd.service` listens itself.

## 8. Hands-on lab

The full lab is in [`../labs/LAB11_Run_A_Brewbase_Stub_As_A_Systemd_Service/README.md`](../labs/LAB11_Run_A_Brewbase_Stub_As_A_Systemd_Service/README.md). Summary:

- **Objective:** install the provided orders-api stub (one Python file answering `/healthz`) as `brewbase-orders.service`, running as the `brewbase` account with an `EnvironmentFile`, restart on failure, a 256 MB memory limit and sandboxing options; then add a drop-in that changes the port to 3000.
- **Environment and cost:** ubu1 (the unit also works on rocky1); free; about 50 minutes; needs `sudo`.
- **Build it small first:** you run the stub by hand with `nohup` and see what is missing (it dies with your session's job, writes where it should not, runs as you) before writing the unit.
- **Validation:** `sudo bash check.sh` checks the unit's settings as systemd computed them, kills the main process with SIGKILL and waits for systemd to restart it, and calls `http://127.0.0.1:3000/healthz`. You prove "survives a reboot" yourself with `sudo reboot`.
- **Cleanup:** `sudo bash cleanup.sh`, then `sudo bash check.sh --cleaned`. (Keep the service if you continue with C02-L12 and C02-L13, which use it.)

**Browser practice:** this lesson's page has a unit-file checker: write `brewbase-orders.service` in the browser and get feedback on common mistakes (relative `ExecStart`, missing `User=`, `StartLimit*` in the wrong section, a drop-in without the empty `ExecStart=` reset). Running units needs the VM.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Your change has no effect; status warns that the unit "changed on disk" | No `daemon-reload` | `sudo systemctl daemon-reload`, then restart |
| `status=203/EXEC` | `ExecStart=` path wrong, not executable, or a script with a bad shebang | Use an absolute path; `ls -l`; `head -n1` the script |
| `status=217/USER` | `User=` names a user that does not exist | Create the account or fix the name |
| `status=200/CHDIR` | `WorkingDirectory=` missing | Create it, or fix the path |
| `Failed to load environment files` (Result `resources`) | `EnvironmentFile=` missing | Create it, or `-` prefix if truly optional |
| Variable in a drop-in ignored | Same variable set in the `EnvironmentFile=`, which wins over `Environment=` | Change it in the file, or remove it there |
| `more than one ExecStart= setting` / `bad-setting` | Drop-in added `ExecStart=` without resetting | Add an empty `ExecStart=` line first |
| `Unknown key name 'StartLimitBurst' in section 'Service'` (warning) | `StartLimit*` belongs in `[Unit]` | Move it |
| `start-limit-hit` | Crash loop | Find the first failure in `journalctl -u`; fix; `reset-failed` |
| Service runs after boot only sometimes | Not enabled, or enabled for the wrong target | `systemctl is-enabled`; `WantedBy=multi-user.target` and `enable` |
| `ExecStart=/usr/bin/app > /var/log/app.log` writes no log | Not run by a shell; `>` is passed as an argument | Let it write to stdout (journal), or use a script / `StandardOutput=append:` |
| Service restarts after you `kill` it | That is `Restart=` working | `systemctl stop` |
| `Read-only file system` inside the service only | `ProtectSystem=strict`/`full` | `ReadWritePaths=`, `LogsDirectory=`/`StateDirectory=` |

**Debugging procedure:** `systemctl status UNIT` (Result, status, last lines) → `journalctl -u UNIT -b` (the program's own words) → `systemctl cat UNIT` (what systemd really uses, drop-ins included) → `systemd-analyze verify` → run `ExecStart` by hand **as the service user**, with the same environment (`sudo -u brewbase env $(grep -v '^#' /etc/brewbase/orders.env | xargs) /usr/bin/python3 /opt/brewbase/orders_api.py`). C02-L13 turns this into a full routine.

**Security mistakes to avoid:** no `User=` (runs as root); secrets in `Environment=` lines of world-readable unit files (`systemctl show` prints them to any user; put them in an `EnvironmentFile=` with mode `600`/`640`, or use systemd credentials); `chmod 777` on a data directory instead of giving it to the service user; disabling sandboxing to "fix" an error instead of allowing the one path needed.

## 10. Best practices

- **Every service has its own account**, `User=` and `Group=`, owning only its data, log and state directories.
- **Your units in `/etc/systemd/system/`; changes to packaged units in drop-ins**, never in `/usr/lib/systemd/system/`.
- **Log to stdout/stderr** and let the journal collect it (C02-L12); write files only when required, under `LogsDirectory=`.
- **`Restart=on-failure` with a `RestartSec=` of a few seconds**, and a start limit that stops endless loops.
- **Set limits** on every service that can grow: `MemoryMax=` (with `MemoryHigh=` a little below), `TasksMax=`, and `CPUQuota=` or `CPUWeight=` where it competes.
- **Start with the four cheap sandboxing options** (`NoNewPrivileges`, `PrivateTmp`, `ProtectSystem`, `ProtectHome`) and tighten using `systemd-analyze security`, testing each step.
- **Verify after every change:** `daemon-reload`, `restart`, `is-active`, `is-enabled`, a functional test (`curl /healthz`), and `journalctl -u` for warnings.
- **Treat unit files as code:** keep them in Git and deploy them with configuration management (C14).

## 11. Knowledge check

1. **(Multiple choice)** Which directive makes `systemctl enable` start the service at boot on a server?
   a) `After=multi-user.target` b) `WantedBy=multi-user.target` in `[Install]` c) `Wants=multi-user.target` in `[Unit]` d) `Restart=always`
2. **(Output interpretation)** `systemctl status brewbase-orders` shows `Loaded: loaded (/etc/systemd/system/brewbase-orders.service; disabled; preset: enabled)` and `Active: active (running)`. Explain each part and what happens at reboot.
3. **(Conceptual)** Why should you not edit `/usr/lib/systemd/system/nginx.service`, and what do you do instead? Name the two commands that show your change afterwards.
4. **(Practical)** Write a drop-in that changes the program a packaged service runs to `/usr/local/bin/app --safe-mode`. What happens if you forget one line?
5. **(Conceptual)** Explain the difference between `Wants=`, `Requires=` and `After=`, and why `After=` alone may do nothing.
6. **(Scenario)** The unit has `EnvironmentFile=/etc/brewbase/orders.env` (containing `ORDERS_PORT=8000`) and a drop-in with `Environment=ORDERS_PORT=3000`. Which port does the service use, and why?
7. **(Calculation)** `MemoryMax=256M`. What value does `systemctl show -p MemoryMax` print, and what happens when the service's processes need 300 MB?
8. **(Scenario)** You run `sudo kill -9` on the main PID of a service with `Restart=on-failure`, then `sudo systemctl stop` on the same service. What does systemd do in each case?
9. **(Practical)** Name four sandboxing options suitable for the orders API and what each prevents. Which one would break the service if it wrote logs to `/var/log/brewbase` without further settings?
10. **(Conceptual)** On a freshly booted Ubuntu 24.04 server that nobody has logged into yet, `systemctl status ssh` shows `inactive (dead)`, yet `ss -ltn` shows port 22 listening and your first SSH login works. Explain.

Answers with explanations: [`../exercises/L11_answers.md`](../exercises/L11_answers.md)

## 12. Practical assignment

**Package a second Brewbase helper as a hardened service.** Brewbase needs a "menu-cache warmer": a script that every 30 seconds writes the current time and the result of `curl -s http://127.0.0.1:3000/healthz` to `/var/lib/brewbase-warmer/last.json`, and logs one line per run to stdout.

1. Write the script `/usr/local/bin/brewbase-warmer` (Bash, `set -euo pipefail`, an endless loop with `sleep 30`).
2. Write `/etc/systemd/system/brewbase-warmer.service` that:
   - runs as a new system account `brewwarm` (no login shell, no home);
   - starts after and wants `brewbase-orders.service`;
   - uses `StateDirectory=brewbase-warmer` for its output (no manual `mkdir`);
   - restarts on failure after 5 seconds, at most 3 times in 60 seconds;
   - has `MemoryMax=64M`, `TasksMax=16`, `CPUQuota=10%`;
   - uses `NoNewPrivileges=yes`, `PrivateTmp=yes`, `ProtectSystem=strict`, `ProtectHome=yes`;
   - is enabled for `multi-user.target`.
3. Show that it works, that it survives `kill -9`, and that `systemd-analyze security brewbase-warmer` scores better than a version without the sandboxing lines (record both scores).
4. Write three sentences explaining why `ProtectSystem=strict` did not break the output file.

**Acceptance criteria:**

- `systemctl is-enabled` and `is-active` both succeed; `/var/lib/brewbase-warmer/last.json` is updated every 30 seconds and owned by `brewwarm`.
- `systemctl show brewbase-warmer -p User -p MemoryMax -p TasksMax -p CPUQuotaPerSecUSec -p Restart -p NoNewPrivileges` shows the required values.
- After `sudo kill -9 MAINPID`, a new main PID appears within 10 seconds and `NRestarts` increases.
- No `chmod 777`, no root service, no manual `mkdir` of the state directory.

Hints (open only after a real attempt): [`../exercises/L11_hints.md`](../exercises/L11_hints.md) · Reference solution (open last): [`../exercises/L11_solution.md`](../exercises/L11_solution.md)

## 13. Lesson summary

- systemd (PID 1) manages **units**: services, sockets, timers, targets, mounts. `systemctl` starts, stops, reloads, enables and inspects them.
- Four separate questions: **loaded** (file parsed), **active** (running now), **sub-state**, **enabled** (started at boot). `systemctl --failed` after every incident.
- Your units go in **`/etc/systemd/system/`**, which wins over packages' **`/usr/lib/systemd/system/`**; always **`daemon-reload`** after changes; `systemctl cat` shows what systemd uses.
- A unit has `[Unit]` (description, ordering `After=`, dependencies `Wants=`/`Requires=`, start limits), `[Service]` (`Type=`, absolute `ExecStart=`, `User=`, `WorkingDirectory=`, `Environment`/`EnvironmentFile`, `Restart=`, `RestartSec=`) and `[Install]` (`WantedBy=multi-user.target`).
- **Drop-ins** in `UNIT.d/*.conf` change packaged units safely; reset list settings such as `ExecStart=` with an empty assignment.
- **cgroup v2** limits: `MemoryMax`/`MemoryHigh`, `CPUQuota`/`CPUWeight`, `TasksMax`; watch with `systemd-cgtop`.
- **Sandboxing** with `NoNewPrivileges`, `PrivateTmp`, `ProtectSystem`, `ProtectHome`; score with `systemd-analyze security`. **Socket activation** (Ubuntu's `ssh.socket`) and **`systemd-run`** complete the picture.

## 14. Further learning

Optional. This lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `systemd.service`, `systemd.unit`, `systemd.exec` and `systemd.resource-control` man pages are the authoritative reference for every directive used here.
- [ArchWiki](https://wiki.archlinux.org/) (Arch Linux community): the "systemd" page has concise, distribution-neutral examples of drop-ins, targets and troubleshooting.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Using systemd unit files to customize and optimize your system" for RHEL 9 covers the same on the Rocky side.
