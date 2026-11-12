---
id: C06-L18
course: C06
module: C06-M6
title: systemd timers
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C06-L17, C02-L11]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with systemd 255 (C02-L02)", "rocky1: Rocky Linux 9 with systemd 252 (C02-L02)", "systemctl, systemd-analyze, systemd-run, loginctl, journalctl", "check-orders, bb-logs and bb-nightly-summary from C06-LAB17 (reference copies ship with the lab)"]
diagrams: [C06-D07]
labs: [C06-LAB18]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# systemd timers

## 1. Lesson introduction

At the end of C06-LAB17, Brewbase's health check and nightly summary run from `/etc/cron.d/brewbase-ops`. It works, but think about the questions cron cannot answer. When did the nightly summary last run, and did it succeed? What happens if ubu1 is shut down for maintenance between 02:00 and 03:00: is the summary simply skipped? What stops a summary that suddenly reads a 4 GB log from eating all the memory the orders API needs? What if three servers all start their nightly job at exactly 02:30 against the same database?

**systemd timers** answer all four. A timer is a unit, like the services you wrote in C02-L11, that starts another unit on a schedule. Because the job runs as a normal systemd service, it gets everything services get: its output in the journal under its own name, a recorded exit status, a "last triggered" time, resource limits, sandboxing, and dependencies. Timers can also catch up on a run missed while the machine was off, and spread jobs across a random window.

This lesson teaches you to write timer and service pairs, to read and verify calendar and monotonic schedules with `systemd-analyze`, to configure catch-up, random delay and limits, to run timers for an ordinary user that keep working after logout, and to decide sensibly between cron and timers. C06-L19 then troubleshoots both.

**The problem this lesson solves:** you need scheduled jobs that are observable, limited and robust to downtime, using the service manager you already know.

## 2. Prerequisites

- You can write, enable and debug a service unit with `User=`, `MemoryMax=` and sandboxing options, and you know `daemon-reload` ([C02-L11](../../02_Linux_Administration/lessons/L11_Systemd_Writing_And_Managing_Services.md)).
- You can read the journal by unit and tag ([C02-L12](../../02_Linux_Administration/lessons/L12_Logs_With_Journald_Rsyslog_And_Logrotate.md)).
- You have the cron jobs from C06-LAB17 and know cron's schedule fields and environment ([C06-L17](L17_Scheduling_With_Cron.md)).

**Self-check:**
1. What does `systemctl enable` do to a unit, and what does `--now` add?
2. Which section of a unit holds `WantedBy=`?
3. What is the default `Type=` of a service, and when does systemd consider such a service "started"?

## 3. Learning objectives

After this lesson you will be able to:

1. **Create** a timer and service unit pair and **enable** the timer rather than the service.
2. **Write** `OnCalendar` and monotonic schedules and **verify** them with `systemd-analyze calendar`.
3. **Configure** catch-up after downtime, randomised delay and resource limits for scheduled jobs.
4. **Compare** cron and timers and **justify** which to use for a given job.

## 4. Conceptual explanation

### 4.1 Two units for one job

A scheduled job under systemd is always **two units**:

- a **service** (`bb-nightly.service`) that says **what** to run: the command, the user, limits, sandboxing. It is exactly the kind of unit you wrote in C02-L11, usually with `Type=oneshot`;
- a **timer** (`bb-nightly.timer`) that says **when** to start the service.

By default a timer starts the service with the **same name**: `bb-nightly.timer` starts `bb-nightly.service`. `Unit=` in the `[Timer]` section points it at a different unit, which is rarely worth the confusion.

```ini
# /etc/systemd/system/bb-nightly.service
[Unit]
Description=Brewbase nightly log summary

[Service]
Type=oneshot
User=brewbase
ExecStart=/opt/brewbase-ops/bin/bb-nightly-summary
SyslogIdentifier=bb-nightly
```

```ini
# /etc/systemd/system/bb-nightly.timer
[Unit]
Description=Run the Brewbase nightly log summary at 02:30

[Timer]
OnCalendar=*-*-* 02:30:00

[Install]
WantedBy=timers.target
```

**`Type=oneshot`** tells systemd that the service runs one command to completion and then is finished: the unit is "activating" while the script runs and goes back to "inactive" (or "failed") when it exits. That is the right type for jobs. A plain `Type=simple` service would be reported as "active" the moment it was forked, and a fast failure would look like success to anything waiting on it.

**`SyslogIdentifier=bb-nightly`** makes the job's output appear with the same tag cron and `logger` produced in C06-LAB17, so `journalctl -t bb-nightly` keeps working. Without it the tag is the program name.

Notice what the service does **not** have: an `[Install]` section. **You enable the timer, never the service.** The timer is `WantedBy=timers.target`, a target that systemd reaches during every boot, so `systemctl enable --now bb-nightly.timer` makes the schedule survive reboots and starts it now. If you `enable` the service instead (after adding `WantedBy=multi-user.target` to make the command work), it runs **once at boot** and never on schedule; the timer stays inactive. That mistake is common enough that C06-L19 plants it in its lab.

Starting the service by hand is still useful: `sudo systemctl start bb-nightly.service` runs the job now, exactly as the timer would, and waits for it to finish because it is a oneshot.

### 4.2 Calendar schedules: `OnCalendar=`

`OnCalendar=` takes a **calendar expression** of the form:

```text
DayOfWeek Year-Month-Day Hour:Minute:Second [TimeZone]
```

Any part can be left out (the day of week and time zone are optional; a missing time means 00:00:00; missing seconds mean :00). Each field accepts `*` (any), single values, lists with `,`, ranges with `..`, and repetition with `/` (`start/step`). Examples:

| Expression | Means | cron equivalent |
|---|---|---|
| `*-*-* 02:30:00` | 02:30 every day | `30 2 * * *` |
| `*:0/5` | every 5 minutes, at :00, :05 ... | `*/5 * * * *` |
| `Mon..Fri 08:15` | 08:15 on weekdays | `15 8 * * 1-5` |
| `Sun 03:17` | 03:17 on Sundays | `17 3 * * 0` |
| `*-*-01 00:00:00` | midnight on the 1st of each month | `0 0 1 * *` |
| `*-01,04,07,10-01 01:07` | 01:07 on the first day of each quarter | `7 1 1 1,4,7,10 *` |
| `Mon *-*-01..07 09:00` | 09:00 on the **first Monday** of the month | impossible in one cron line |
| `*-*-* 02:30 Europe/Berlin` | 02:30 Berlin time, whatever the system zone | `CRON_TZ` on cronie only |

Note the last two rows. Unlike cron, the day of week and the date **must both** match (AND, not OR), so "first Monday of the month" is one line. And the time zone can be given per schedule.

Shorthands exist: `minutely`, `hourly` (`*-*-* *:00:00`), `daily` (`*-*-* 00:00:00`), `weekly` (`Mon *-*-* 00:00:00`), `monthly`, `quarterly`, `semiannually`, `yearly`. Note that `weekly` is Monday at midnight, not Sunday as in cron's `@weekly`.

A timer can have several `OnCalendar=` lines; it fires when any of them elapses.

### 4.3 Verify every schedule: `systemd-analyze calendar`

Never trust a calendar expression you have not run through `systemd-analyze`. It normalises the expression (showing how systemd understood it) and lists the next elapses:

```bash
# Ubuntu 24.04 or Rocky 9
systemd-analyze calendar --iterations=3 'Mon *-*-01..07 09:00'
```

```text
  Original form: Mon *-*-01..07 09:00
Normalized form: Mon *-*-01..07 09:00:00
    Next elapse: Mon 2026-12-07 09:00:00 UTC
       From now: 3 weeks 3 days left
       Iter. #2: Mon 2027-01-04 09:00:00 UTC
       From now: 1 month 22 days left
       Iter. #3: Mon 2027-02-01 09:00:00 UTC
       From now: 2 months 19 days left
```

(Dates are relative to Thursday 2026-11-12, and the "From now" values depend on the current time; on a machine not set to UTC an extra "(in UTC)" line follows each time.) Read the **normalized form** first. Many mistakes are visible there before you even look at the dates. For example, `*-*-* 2:30` is accepted and normalised to `*-*-* 02:30:00`, while `*-*-* 02.30` is rejected with an error saying it failed to parse the calendar specification. A typo that still parses, such as `*-*-02 02:30` (02:30 on the second day of each month) when you meant `*-*-* 02:30`, is only caught by reading the next elapses.

Two related checks:

```bash
systemd-analyze verify /etc/systemd/system/bb-nightly.timer   # syntax of the unit files, unknown keys
systemd-analyze timespan 15min                                # how systemd reads a duration
```

### 4.4 Monotonic schedules: relative to events

Sometimes "every five minutes from now" matters more than the wall clock. **Monotonic timers** count from an event rather than a date:

| Setting | Counts from |
|---|---|
| `OnBootSec=` | when the machine booted |
| `OnStartupSec=` | when the service manager started (the same as boot for the system manager; login for a user manager) |
| `OnActiveSec=` | when the timer itself was activated |
| `OnUnitActiveSec=` | when the service it starts was last **activated** |
| `OnUnitInactiveSec=` | when the service it starts last **finished** |

The usual "every N minutes" pattern combines two of them:

```ini
[Timer]
OnBootSec=2min
OnUnitActiveSec=5min
```

The first run happens two minutes after boot; each later run five minutes after the previous one started. If the timer is enabled long after boot, the `OnBootSec=` time is already in the past and the job runs immediately, then every five minutes. `OnUnitInactiveSec=5min` instead leaves five minutes **between** the end of one run and the start of the next, so a slow run pushes the schedule back and runs can never overlap.

Durations use units: `30s`, `5min`, `2h`, `1d`, `1w`, combinable as `1h 30min`. A bare number is seconds.

Monotonic timers do not catch up after downtime (there is nothing to catch up: the clock restarts at boot). Use them for health checks, polling and cleanup that just need to happen regularly; use `OnCalendar=` when the time of day matters.

### 4.5 Catch-up, spreading and accuracy

**`Persistent=true`** (with `OnCalendar=` only) makes systemd store the time of the last run in a stamp file, `/var/lib/systemd/timers/stamp-NAME.timer` (for user timers, under `~/.local/share/systemd/timers/`). When the timer starts, for example at boot, it compares the stamp with the schedule; if at least one elapse was missed while the machine was off or the timer was stopped, it starts the service **once** straight away. Missing three nights gives one catch-up run, not three, so jobs should process "everything since the last run" rather than "yesterday" when that matters.

**`RandomizedDelaySec=15min`** adds a random delay between 0 and 15 minutes to each elapse. Twenty servers with the same nightly timer then do not all hit the backup server or the API at 02:30:00. The delay is chosen again for each elapse (set `FixedRandomDelay=true` to keep a stable per-machine offset). Expect the catch-up run after downtime to be delayed by up to the same amount as well, so do not panic if it has not started in the first minute after boot; `systemctl list-timers` shows when it will.

**`AccuracySec=`** is how late systemd may start the job so it can group wake-ups and save power; it defaults to **1 minute**. A job with `OnCalendar=*:0/5` may start at 10:05:00 or at 10:05:41. For jobs where seconds matter set `AccuracySec=1s`; for most jobs the default is fine.

### 4.6 Limits and isolation for scheduled jobs

Because the job is a service, every resource-control and sandboxing directive from C02-L11 applies. The ones that matter most for batch jobs:

```ini
[Service]
Type=oneshot
User=brewbase
ExecStart=/opt/brewbase-ops/bin/bb-nightly-summary
SyslogIdentifier=bb-nightly
# Limits: a runaway summary cannot starve the orders API
MemoryMax=128M
CPUQuota=50%
Nice=10
IOSchedulingClass=idle
TimeoutStartSec=20min
# Sandboxing: read-only system, no home directories, private /tmp
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
```

- `MemoryMax=` kills the job (and records `oom-kill` as the result) instead of letting it push the server into swap.
- `Nice=10` and `IOSchedulingClass=idle` make the job yield CPU and disk to interactive services.
- **`TimeoutStartSec=`** matters for oneshot services: it is the maximum run time. The default for oneshot is infinity in recent systemd versions, so a hung job can block the next run forever. Set it.
- Sandboxing works as for daemons: `ProtectSystem=strict` makes the whole filesystem read-only except paths you allow with `ReadWritePaths=` or `StateDirectory=`.

A timer also protects you from overlap for free: while `bb-nightly.service` is still running, the timer cannot start a second copy of the same unit. It is simply already active.

### 4.7 Watching timers: `list-timers` and the journal

```bash
# Ubuntu 24.04
systemctl list-timers 'bb-*'
```

```text
NEXT                        LEFT          LAST                        PASSED       UNIT              ACTIVATES
Thu 2026-11-12 15:40:12 UTC 3min 2s       Thu 2026-11-12 15:35:12 UTC 1min 57s ago bb-health.timer   bb-health.service
Fri 2026-11-13 02:41:07 UTC 10h left      Thu 2026-11-12 02:37:55 UTC 13h ago      bb-nightly.timer  bb-nightly.service

2 timers listed.
```

| Column | Meaning |
|---|---|
| NEXT / LEFT | when the timer will next start its service, and how long until then (random delay included) |
| LAST / PASSED | when it last started the service; `n/a` means never (or never since the stamp was lost) |
| UNIT / ACTIVATES | the timer and the service it starts |

Without a pattern, `list-timers` shows every active timer (add `--all` to include inactive ones); on a fresh Ubuntu 24.04 server you will see the distribution's own, such as `apt-daily.timer`, `logrotate.timer`, `fstrim.timer` and `systemd-tmpfiles-clean.timer`. Many jobs that lived in `/etc/cron.daily` have moved here.

`LAST` tells you the timer **fired**; whether the job **succeeded** is the service's business:

```bash
systemctl status bb-nightly.service --no-pager | head -n 6
journalctl -u bb-nightly.service --since today --no-pager
```

```text
○ bb-nightly.service - Brewbase nightly log summary
     Loaded: loaded (/etc/systemd/system/bb-nightly.service; static)
     Active: inactive (dead) since Thu 2026-11-12 02:37:56 UTC; 13h ago
TriggeredBy: ● bb-nightly.timer
    Process: 8811 ExecStart=/opt/brewbase-ops/bin/bb-nightly-summary (code=exited, status=0/SUCCESS)
   Main PID: 8811 (code=exited, status=0/SUCCESS)
Nov 12 02:37:55 ubu1 systemd[1]: Starting bb-nightly.service - Brewbase nightly log summary...
Nov 12 02:37:56 ubu1 bb-nightly[8811]: 2026-11-11 menu-api ERROR=1 WARN=0 INFO=1 DEBUG=0
Nov 12 02:37:56 ubu1 bb-nightly[8811]: 2026-11-11 orders-api ERROR=1 WARN=1 INFO=1 DEBUG=0
Nov 12 02:37:56 ubu1 systemd[1]: bb-nightly.service: Deactivated successfully.
Nov 12 02:37:56 ubu1 systemd[1]: Finished bb-nightly.service - Brewbase nightly log summary.
```

Everything cron could not tell you is here: start and finish times, the job's own output, the exit status (`status=0/SUCCESS`), `TriggeredBy:` naming the timer, and `static` meaning "no `[Install]` section, started by something else". A failed run shows `Active: failed`, `status=1/FAILURE` and appears in `systemctl --failed`, which monitoring can alert on (C06-L19).

### 4.8 User timers and lingering

Every logged-in user also has their own **user service manager** (`systemd --user`, running as `user@UID.service`). Users can run timers without root, with units in `~/.config/systemd/user/` and every command taking `--user`:

```bash
mkdir -p ~/.config/systemd/user
# write bb-weekly.service and bb-weekly.timer there, then:
systemctl --user daemon-reload
systemctl --user enable --now bb-weekly.timer
systemctl --user list-timers
journalctl --user -u bb-weekly.service
```

User units use `WantedBy=timers.target` too (the user manager has its own `timers.target`), and do not take `User=` (they always run as the user). `MemoryMax=` and similar limits work on Ubuntu 24.04 and Rocky 9 because the user manager is allowed to manage its own cgroup subtree.

The catch: by default **the user manager starts at your first login and stops at your last logout**. Your weekly timer runs only while you happen to be logged in. **Lingering** keeps the user manager running from boot, with or without a login:

```bash
sudo loginctl enable-linger brewops      # or, for yourself: loginctl enable-linger
loginctl show-user brewops -p Linger
ls /var/lib/systemd/linger/
```

```text
Linger=yes
brewops
```

The marker is an empty file named after the user in `/var/lib/systemd/linger/`. Forgetting linger is the classic user-timer failure: everything looks right while you test it in your SSH session, and nothing runs at night.

To manage another user's units as root, run `systemctl --user` as that user with their runtime directory set: `sudo -u brewops XDG_RUNTIME_DIR=/run/user/$(id -u brewops) systemctl --user list-timers`. (`systemctl --user -M brewops@` does the same on systems with `systemd-container` installed.)

### 4.9 One-off and ad-hoc timers: `systemd-run`

`systemd-run` creates a **transient** timer and service from the command line, without writing files. They live until they have run (or until the next reboot):

```bash
# Run the summary once at 23:00 today, as brewbase, with a memory limit
sudo systemd-run --on-calendar='*-*-* 23:00' --uid=brewbase -p MemoryMax=128M \
  --unit=bb-adhoc /opt/brewbase-ops/bin/bb-nightly-summary
# Or: once, 30 minutes from now
sudo systemd-run --on-active=30min /usr/bin/touch /tmp/reminder
```

```text
Running timer as unit: bb-adhoc.timer
Will run service as unit: bb-adhoc.service
```

This replaces the old `at` command for most purposes, with the job's output and status in the journal. `systemctl list-timers` shows transient timers too; `systemctl stop bb-adhoc.timer` cancels one.

### 4.10 cron or timers?

| Question | cron | systemd timer |
|---|---|---|
| Files per job | one line | two unit files |
| Learning curve | low; known everywhere | moderate |
| Where it works | any Unix, minimal containers, BSD, macOS | Linux with systemd only |
| Last run, exit status, history | not recorded | `list-timers`, `systemctl status`, journal |
| Output | mail (often lost) unless redirected | journal, automatically, per unit |
| Missed runs while off | lost (anacron for root's daily jobs) | `Persistent=true` catches up once |
| Spread load | by hand | `RandomizedDelaySec=` |
| Overlapping runs | possible; add `flock` | impossible for the same unit |
| Limits and sandboxing | none (wrap with `systemd-run` or `nice`) | every service directive |
| Dependencies | none | `After=`, `Requires=`, conditions such as `ConditionACPower=` |
| Time zones | system zone; `CRON_TZ` on cronie | per expression |
| Second-level precision | no (minute) | yes (`AccuracySec=1s`) |

A sensible team rule: **new jobs on systemd servers use timers**, especially anything important, long-running, resource-hungry or that must not be missed. **Cron stays** for quick personal jobs, jobs that must be portable to non-systemd systems, and existing crontabs that work and are monitored. The conversion is mechanical (section 7.2), so there is no need to migrate everything at once; never leave the same job in both, or it runs twice.

### Key terms

- **timer unit:** a `.timer` file that starts another unit (by default the `.service` of the same name) on a schedule.
- **`Type=oneshot`:** a service that runs to completion; the right type for scheduled jobs.
- **calendar expression:** `DayOfWeek Year-Month-Day Hour:Minute:Second [TimeZone]`, used by `OnCalendar=`.
- **monotonic timer:** a schedule relative to an event (`OnBootSec=`, `OnUnitActiveSec=`...).
- **`Persistent=true`:** run once at start-up if an `OnCalendar=` elapse was missed; uses a stamp file.
- **`RandomizedDelaySec=`:** add a random delay to spread load; **`AccuracySec=`:** how late a start may be (default 1 min).
- **user manager / lingering:** `systemd --user` per user; `loginctl enable-linger` keeps it running without a login.
- **transient unit:** created on the fly by `systemd-run`, not from a file.

## 5. Architecture and working principles

```mermaid
%% C06-D07 Timer, service and journal relationships
%% Used in: C06-L18. Alt text: The timer unit bb-nightly.timer is enabled and pulled in by timers.target at boot. When its OnCalendar schedule elapses (or at start-up if Persistent=true finds a missed run in its stamp file), it starts bb-nightly.service, a oneshot unit with a memory limit that runs the script in its own cgroup. The script's stdout and stderr go to journald, tagged with the unit name; systemctl list-timers reads the timer's next and last trigger times, and journalctl -u reads the service's output.
flowchart LR
    subgraph BOOT["At boot"]
      TT["timers.target"]
    end
    subgraph TIMER["bb-nightly.timer (enabled)"]
      CAL["OnCalendar=*-*-* 02:30<br/>RandomizedDelaySec=15min<br/>Persistent=true"]
      STAMP[("/var/lib/systemd/timers/<br/>stamp-bb-nightly.timer<br/>last trigger time")]
    end
    subgraph SERVICE["bb-nightly.service (not enabled)"]
      ONE["Type=oneshot<br/>User=brewbase<br/>MemoryMax=128M, Nice=10"]
      CG["cgroup: the running script<br/>bb-nightly-summary"]
    end
    J[("systemd-journald<br/>_SYSTEMD_UNIT=bb-nightly.service<br/>SYSLOG_IDENTIFIER=bb-nightly")]
    LT["systemctl list-timers<br/>NEXT / LEFT / LAST / PASSED"]
    JC["journalctl -u bb-nightly<br/>journalctl -t bb-nightly"]
    TT -->|"1 WantedBy= pulls in"| CAL
    CAL -->|"2 elapses, or missed run found in stamp"| ONE
    CAL <-->|"reads at start, writes at trigger"| STAMP
    ONE -->|"3 forks into"| CG
    CG -->|"4 stdout and stderr"| J
    ONE -->|"5 start, finish, exit status, resource use"| J
    CAL -.->|"next and last trigger"| LT
    J -.-> JC
```

*Figure C06-D07: a timer starts its service; the service runs the job in its own cgroup; the journal records both the job's output and systemd's account of the run.*

1. **Activation.** `systemctl enable` links the timer into `timers.target.wants/`. At every boot systemd reaches `timers.target` and starts the timer. Starting a timer only arms it; the service does not run yet (unless a monotonic time is already past or `Persistent=true` finds a missed run).
2. **Elapse.** systemd computes the next elapse from `OnCalendar=` (in the expression's time zone) or from the monotonic event, adds the random delay, and sets a kernel timer. When it fires, systemd starts the service, the same as `systemctl start bb-nightly.service`. For persistent timers it updates the stamp file at that moment.
3. **Run.** The oneshot service forks the script as `User=` in a new cgroup with the configured limits and sandbox. If the service is still running from last time, nothing new starts.
4. **Output.** Stdout and stderr are connected to journald, tagged with `SyslogIdentifier=` (or the program name) and the unit name.
5. **Result.** systemd records the start, the finish, the exit status, and (on systemd 255) a summary of CPU time and memory peak in the journal, and sets the unit to `inactive` or `failed`. The timer computes its next elapse.

**Alt text:** The timer unit bb-nightly.timer is enabled and pulled in by timers.target at boot. When its OnCalendar schedule elapses (or at start-up if Persistent=true finds a missed run in its stamp file), it starts bb-nightly.service, a oneshot unit with a memory limit that runs the script in its own cgroup. The script's stdout and stderr go to journald, tagged with the unit name; systemctl list-timers reads the timer's next and last trigger times, and journalctl -u reads the service's output.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The patch window that ate the reports.** A team rebooted its database servers every second Tuesday between 01:00 and 04:00. Cron jobs at 02:30 never ran on those nights, and the finance export had a gap twice a month that took months to notice. Moving the job to a timer with `Persistent=true` made the missed run happen at boot; changing the job to export "everything since the last successful export" made one catch-up run sufficient.
- **The thundering herd.** Two hundred VMs ran `0 3 * * *` updates against one internal package mirror, which collapsed every night at 03:00. A timer with `RandomizedDelaySec=1h` spread the load across an hour without anyone coordinating schedules.
- **The cleanup that killed production.** A log-compression job on an application server occasionally used several gigabytes of memory on unusually large files, triggering the kernel OOM killer, which chose the application. As a timer service with `MemoryMax=512M` and `Nice=15`, the job was killed instead, logged `oom-kill` in the journal, and the application stayed up.
- **The developer's sync job.** A developer's `systemctl --user` timer synced a documentation mirror "every hour", but only on days when they were logged in. `loginctl enable-linger` fixed it in one command.

## 7. Technical demonstration

All commands on **ubu1 (Ubuntu Server 24.04, systemd 255)**; they work unchanged on rocky1 (systemd 252) except where noted.

### 7.1 A first timer in two minutes

```bash
sudo tee /etc/systemd/system/demo-tick.service >/dev/null <<'UNIT'
[Unit]
Description=Demo: log the time

[Service]
Type=oneshot
ExecStart=/usr/bin/date '+tick %%H:%%M:%%S'
SyslogIdentifier=demo-tick
UNIT
sudo tee /etc/systemd/system/demo-tick.timer >/dev/null <<'UNIT'
[Unit]
Description=Demo: tick every minute

[Timer]
OnCalendar=minutely
AccuracySec=1s

[Install]
WantedBy=timers.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now demo-tick.timer
systemctl list-timers demo-tick.timer
```

```text
NEXT                        LEFT     LAST PASSED UNIT            ACTIVATES
Thu 2026-11-12 15:51:00 UTC 37s      -    -      demo-tick.timer demo-tick.service

1 timers listed.
```

Note the doubled `%%` in `ExecStart=`: systemd expands `%` specifiers in unit files (`%n` is the unit name, `%h` the home directory), so a literal `%` is written `%%`. It is the same class of problem as cron's `%`, with a different fix. After a minute or two:

```bash
journalctl -t demo-tick --since "5 min ago" --no-pager
```

```text
Nov 12 15:51:00 ubu1 demo-tick[40211]: tick 15:51:00
Nov 12 15:52:00 ubu1 demo-tick[40230]: tick 15:52:00
```

Remove it: `sudo systemctl disable --now demo-tick.timer && sudo rm /etc/systemd/system/demo-tick.* && sudo systemctl daemon-reload`.

### 7.2 Converting a cron line

The cron line from C06-LAB17:

```text
30 2 * * * brewbase bb-nightly-summary 2>&1 | logger -t bb-nightly
```

maps field by field:

| cron | systemd |
|---|---|
| `30 2 * * *` | `OnCalendar=*-*-* 02:30:00` in the `.timer` |
| `brewbase` (user field) | `User=brewbase` in the `.service` |
| `bb-nightly-summary` via `PATH=` | `ExecStart=/opt/brewbase-ops/bin/bb-nightly-summary` (absolute path required) |
| `2>&1 \| logger -t bb-nightly` | nothing: output goes to the journal; `SyslogIdentifier=bb-nightly` keeps the tag |
| `MAILTO=""` | nothing: no mail |
| (no equivalent) | `Persistent=true`, `RandomizedDelaySec=15min`, `MemoryMax=128M` |

Then: write the two files, `daemon-reload`, `enable --now` the timer, check `list-timers`, run the service once by hand with `systemctl start`, read `journalctl -u`, and only then **delete the cron line**.

### 7.3 Simulate a missed run and watch the catch-up

You do not have to power off a server at 02:30 to test `Persistent=true`. The stamp file's modification time is the "last trigger"; make it look old and restart the timer:

```bash
sudo systemctl stop bb-nightly.timer
sudo touch -d '2 days ago' /var/lib/systemd/timers/stamp-bb-nightly.timer
sudo systemctl start bb-nightly.timer
systemctl list-timers bb-nightly.timer
```

```text
NEXT                        LEFT       LAST                        PASSED      UNIT             ACTIVATES
Thu 2026-11-12 16:04:39 UTC 9min left  Tue 2026-11-10 16:00:02 UTC 2 days ago  bb-nightly.timer bb-nightly.service
```

`NEXT` is not tomorrow at 02:30 but within the next 15 minutes: systemd noticed that the 02:30 elapse was missed since the stamp time, and scheduled one catch-up run, delayed by the random delay. (If the stamp file does not exist yet, the timer has never fired; start the service once by hand first, or let the timer fire.) Remove `Persistent=true`, repeat, and `NEXT` goes back to tomorrow.

### 7.4 A memory limit doing its job

```bash
sudo systemd-run --wait --unit=demo-hog -p MemoryMax=50M -p Type=oneshot \
  /usr/bin/python3 -c 'b = bytearray(200 * 1024 * 1024)'
journalctl -u demo-hog --no-pager | tail -n 3
```

```text
Running as unit: demo-hog.service; invocation ID: 3c1b...
Finished with result: oom-kill
Main processes terminated with: code=killed/status=KILL
...
Nov 12 16:08:12 ubu1 systemd[1]: demo-hog.service: A process of this unit has been killed by the OOM killer.
Nov 12 16:08:12 ubu1 systemd[1]: demo-hog.service: Main process exited, code=killed, status=9/KILL
Nov 12 16:08:12 ubu1 systemd[1]: demo-hog.service: Failed with result 'oom-kill'.
```

The job asked for 200 MiB, was allowed 50 MiB, and was killed alone; nothing else on the server was touched. (`--wait` makes `systemd-run` wait and print the result; exact lines vary slightly between versions.)

### 7.5 A user timer that survives logout

```bash
sudo useradd -m -s /bin/bash brewops            # an ordinary account for the demo
sudo loginctl enable-linger brewops
uid=$(id -u brewops)
sudo -u brewops mkdir -p /home/brewops/.config/systemd/user
sudo -u brewops tee /home/brewops/.config/systemd/user/hello.service >/dev/null <<'UNIT'
[Service]
Type=oneshot
ExecStart=/usr/bin/echo hello from the user manager
UNIT
sudo -u brewops tee /home/brewops/.config/systemd/user/hello.timer >/dev/null <<'UNIT'
[Timer]
OnCalendar=minutely
[Install]
WantedBy=timers.target
UNIT
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user daemon-reload
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user enable --now hello.timer
sudo -u brewops XDG_RUNTIME_DIR=/run/user/$uid systemctl --user list-timers
```

Nobody is logged in as `brewops`, yet `journalctl _UID=$uid --since "3 min ago"` shows `hello from the user manager` every minute. Now `sudo loginctl disable-linger brewops`: the user manager stops (`systemctl status user@$uid` shows inactive) and so does the timer. Re-enable linger before moving on, or remove the user with `sudo loginctl disable-linger brewops; sudo userdel -r brewops`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB18_Move_The_Jobs_To_Timers/README.md`](../labs/LAB18_Move_The_Jobs_To_Timers/README.md). Summary:

- **Objective:** convert the two C06-LAB17 cron jobs to timers: `bb-health` with a monotonic five-minute schedule, `bb-nightly` at 02:30 with `Persistent=true`, a randomised delay and a memory limit; add a weekly **user** timer for the `brewops` account that runs without a login; remove the old crontab entries.
- **Environment and cost:** ubu1; free; about 60 minutes; needs `sudo`. `setup.sh` recreates the C06-LAB17 end state (toolkit, stand-in orders service, the cron file) if it is not there.
- **Validation:** `sudo bash check.sh` checks `list-timers` for the expected next runs, the units' computed properties (`Persistent`, `RandomizedDelayUSec`, `MemoryMax`), a catch-up run (or a pending one) after the simulated power-off of step 7, linger and the user timer, and that `/etc/cron.d/brewbase-ops` is gone.
- **Cleanup:** `sudo bash cleanup.sh`, then `sudo bash check.sh --cleaned`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Job runs once at boot, never on schedule | Service enabled instead of the timer | `systemctl disable X.service`; remove its `[Install]`; `enable --now X.timer` |
| Timer not in `list-timers` | Not started (only enabled), or not enabled at all | `systemctl enable --now X.timer`; `list-timers --all` |
| `list-timers` shows NEXT `n/a` | No future elapse: schedule in the past, or monotonic timer waiting for an event that will not come | `systemd-analyze calendar`; add `OnBootSec=` with `OnUnitActiveSec=` |
| Changed `OnCalendar=` has no effect | No `daemon-reload` (and timer not restarted) | `daemon-reload`, then `restart X.timer` |
| Service starts "the wrong unit" or "Unit not found" | Timer and service names differ | Same base name, or `Unit=` |
| `bad-setting` / `Failed to parse calendar specification` | Typo in `OnCalendar=` | Test the expression with `systemd-analyze calendar` |
| Job runs at the right minute but seconds late | `AccuracySec=` default 1 min | `AccuracySec=1s` if it matters |
| `%` in `ExecStart=` mangled | Unit-file specifier expansion | Write `%%`, or move the command into a script |
| User timer works while logged in, not at night | No linger | `loginctl enable-linger USER` |
| `Failed to connect to bus` running `systemctl --user` via sudo | No `XDG_RUNTIME_DIR` for the target user | `sudo -u U XDG_RUNTIME_DIR=/run/user/UID systemctl --user ...` |
| Missed run not caught up | `Persistent=` not set, or used with monotonic settings only | `Persistent=true` with `OnCalendar=` |
| Job killed, `Result: oom-kill` | `MemoryMax=` too low for the real data | Raise it deliberately, or make the job stream instead of loading everything |
| Job runs twice | Still also in cron | Remove the cron line |

**Debugging procedure:** `systemctl list-timers --all 'NAME*'` (is it armed? when next and last?) → `systemctl status NAME.timer` (enabled? `Trigger:` line) → `systemctl status NAME.service` (last result, exit status) → `journalctl -u NAME.service` (the job's own words) → `systemctl cat NAME.timer NAME.service` (what systemd really uses) → `systemd-analyze verify` and `systemd-analyze calendar`.

## 10. Best practices

- **One job = one `.service` (oneshot, no `[Install]`) + one `.timer` (enabled, `WantedBy=timers.target`)**, same base name, in `/etc/systemd/system/`, kept in Git.
- **Run as a dedicated user** with `User=`, and add the cheap sandboxing options (`NoNewPrivileges`, `ProtectSystem`, `ProtectHome`, `PrivateTmp`) where the job allows.
- **Set limits** on every batch job: `MemoryMax=`, `Nice=`, `IOSchedulingClass=idle` where it competes with services, and **`TimeoutStartSec=`** so a hung job cannot block the next run.
- **`Persistent=true`** for calendar jobs that must not be skipped, and write jobs to process "since last success" so one catch-up run is enough.
- **`RandomizedDelaySec=`** on jobs that many machines run against shared resources.
- **Verify** each schedule with `systemd-analyze calendar` and the units with `systemd-analyze verify`; check `list-timers` after enabling; run the service once by hand.
- **Linger for user timers** that must run without a login, or make them system timers with `User=`.
- **Never run a job from both cron and a timer**; remove the cron line in the same change that enables the timer.

## 11. Knowledge check

1. **(Multiple choice)** Which command makes a timer-driven job run on schedule after every reboot? a) `systemctl enable bb-nightly.service` b) `systemctl enable --now bb-nightly.timer` c) `systemctl start bb-nightly.timer` d) `systemctl daemon-reload`
2. **(Practical)** Write `OnCalendar=` expressions for: every 15 minutes; 06:45 on weekdays; 23:00 on the 1st and 15th of each month; 09:00 on the first Monday of each month. Give the command that verifies them.
3. **(Conceptual)** Explain the difference between `OnUnitActiveSec=5min` and `OnUnitInactiveSec=5min` for a job that sometimes takes 7 minutes.
4. **(Scenario)** ubu1 was powered off from 01:00 to 04:00. The nightly timer has `OnCalendar=*-*-* 02:30`, `Persistent=true` and `RandomizedDelaySec=15min`. What happens at boot, and how many times does the job run if the server had been off for three nights?
5. **(Output interpretation)** `systemctl list-timers --all bb-*` shows `bb-weekly.timer` with NEXT `-`, LAST `-` and the unit inactive. List two possible causes and the commands that distinguish them.
6. **(Conceptual)** Why does a scheduled job's service use `Type=oneshot`, and why does it have no `[Install]` section?
7. **(Scenario)** A user timer in `~/.config/systemd/user/` runs during the day but never at night. What is missing, how do you fix it, and how do you check the fix?
8. **(Practical)** Which directives stop a nightly job from using more than 256 MB of memory, competing for CPU with the orders API, and running for more than 30 minutes?
9. **(Comparison)** Give two jobs you would keep in cron and two you would move to timers, with one reason each.

Answers with explanations: [`../exercises/L18_answers.md`](../exercises/L18_answers.md)

## 12. Practical assignment

**A backup timer for brewbase-orders' data.** Brewbase wants a nightly archive of `/var/lib/brewbase` (create it with a few files if it does not exist).

1. Write `/opt/brewbase-ops/bin/bb-backup` that writes `/var/backups/brewbase/brewbase-YYYY-MM-DDTHHMM.tar.gz` and deletes archives older than 14 days, logging one line per action.
2. Write `bb-backup.service` and `bb-backup.timer`: daily at 01:15 server time, catch-up after downtime, a random delay of up to 20 minutes, at most 30 minutes run time, `MemoryMax=200M`, `Nice=15`, `IOSchedulingClass=idle`, `ProtectSystem=strict` with only the backup directory writable, and running as root only if you can justify it (otherwise a dedicated account with read access).
3. Enable it and prove: the next run in `list-timers`; a manual run with `systemctl start` creating an archive; a simulated missed night producing a catch-up run; `systemd-analyze verify` printing nothing.
4. Add a second, transient timer with `systemd-run` that runs the backup once at 12:00 today, and show it in `list-timers`.

**Acceptance criteria:**

- `systemctl show bb-backup.timer -p Persistent -p RandomizedDelayUSec` shows `yes` and `20min`; `systemctl show bb-backup.service -p MemoryMax -p Nice -p TimeoutStartUSec` shows `209715200`, `15` and `30min`.
- An archive exists and `tar -tzf` lists the files; archives older than 14 days are removed (test by creating one with `touch -d '20 days ago'`).
- `journalctl -u bb-backup` shows a run started by the timer after the stamp manipulation.
- The service is `static`, the timer `enabled`.

Hints (open only after a real attempt): [`../exercises/L18_hints.md`](../exercises/L18_hints.md) · Reference solution (open last): [`../exercises/L18_solution.md`](../exercises/L18_solution.md)

## 13. Lesson summary

- A scheduled job is a **`.service`** (what: `Type=oneshot`, `User=`, `ExecStart=` with an absolute path, limits) plus a **`.timer`** (when), same base name. **Enable the timer** (`WantedBy=timers.target`), never the service.
- **`OnCalendar=`** uses `DayOfWeek Year-Month-Day Hour:Minute:Second [Zone]` with `*`, `,`, `..` and `/`; day of week and date are ANDed; **verify with `systemd-analyze calendar --iterations=N`**.
- **Monotonic** settings (`OnBootSec=`, `OnUnitActiveSec=`, `OnUnitInactiveSec=`) schedule relative to events.
- **`Persistent=true`** catches up once after downtime via a stamp file; **`RandomizedDelaySec=`** spreads load; **`AccuracySec=`** defaults to one minute.
- Jobs get service powers: **`MemoryMax=`, `Nice=`, `IOSchedulingClass=`, `TimeoutStartSec=`, sandboxing**, no overlap, and full history through `list-timers`, `systemctl status` and `journalctl -u`.
- **User timers** live in `~/.config/systemd/user/` and need **`loginctl enable-linger`** to run without a login. **`systemd-run --on-calendar`/`--on-active`** creates one-off timers.
- Prefer timers for new important jobs on systemd hosts; keep cron for simple, portable or personal jobs; never both for the same job.

## 14. Further learning

Optional. This lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `systemd.timer` and `systemd.time` man pages are the reference for every timer setting and the full calendar syntax.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Command-line Environment" lecture puts job control, daemons and scheduling in context.
- [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) (Arie Bregman & community): the Linux section has systemd and scheduling questions to test yourself; check answers against the man pages.
