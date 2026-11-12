---
id: C06-L17
course: C06
module: C06-M6
title: Scheduling with cron
level: beginner
type: hands-on
estimated_minutes: 90
prerequisites: [C06-L08]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with cron 3.0pl1 (Debian/Vixie cron, service cron)", "rocky1: Rocky Linux 9 with cronie 1.5 and cronie-anacron (service crond)", "logger (util-linux) and journalctl (systemd 255 / 252)", "run-parts (debianutils on Ubuntu, crontabs on Rocky)", "check-orders and bb-logs from C06-LAB03 and C06-LAB05 (reference copies ship with the lab)"]
diagrams: []
labs: [C06-LAB17]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Scheduling with cron

## 1. Lesson introduction

You wrote `check-orders` in C06-LAB03: it tells you in one line whether the Brewbase orders API is healthy, degraded or down. You wrote `bb-logs` in C06-LAB05. Both are useful only when somebody remembers to run them. Nobody runs a health check at 03:00, and nobody remembers to summarise yesterday's errors before the morning stand-up. The scripts need to run **by themselves, on a schedule, and leave evidence that they ran**.

The oldest and still the most common way to do that on Linux is **cron**: a daemon that wakes up every minute, reads a set of tables, and starts every command whose schedule matches the current minute. It is on every Ubuntu and Rocky server, it is the first thing many teams reach for, and it is responsible for a surprising share of "the job worked when I ran it by hand" incidents, because cron runs commands in a very different environment from your login shell.

This lesson teaches cron properly: the five schedule fields and their traps, the three places cron tables live and when to use each, the bare environment cron gives a job, the `%` character that silently cuts your command in half, and how to send job output to the journal instead of local mail that nobody reads. C06-L18 then moves the same jobs to systemd timers, and C06-L19 troubleshoots jobs that did not run.

**The problem this lesson solves:** you need repeatable automation that runs without you, and you need to be able to prove afterwards that it ran and what it said.

## 2. Prerequisites

- You can write a script with strict mode, traps and a lock, and you know why a script should fail loudly ([C06-L08](L08_Here_Docs_Traps_Locks_And_Safe_Automation_Patterns.md)).
- You have `check-orders` (C06-LAB03) and `bb-logs` (C06-LAB05); the lab ships reference copies if yours are not to hand.
- You can read the journal with `journalctl -u`, `-t` and `--since` ([C02-L12](../../02_Linux_Administration/lessons/L12_Logs_With_Journald_Rsyslog_And_Logrotate.md)).
- You know the difference between a login shell and a non-interactive shell, and what `PATH` does ([C06-L06](L06_Debugging_Scripts_That_Break_Somewhere_Else.md)).

**Self-check:**
1. What does `env -i bash -c 'echo $PATH'` print, and why is that interesting?
2. Which command writes a line with the tag `demo` to the journal?
3. Where does a command's standard output go if nothing is connected to it?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** crontab entries for common schedules and **verify** them before relying on them.
2. **Explain** how the cron environment differs from an interactive shell and **write** jobs that do not depend on it.
3. **Capture** job output and errors to a log or the journal instead of local mail.
4. **Choose** between user crontabs, `/etc/cron.d` and the periodic `run-parts` directories.

## 4. Conceptual explanation

### 4.1 What cron is

**cron** is a daemon (a background service) that keeps time for scheduled commands. Once a minute it checks every **crontab** ("cron table": a text file of schedules and commands) it knows about. For every line whose schedule matches the current minute, it starts the command through a shell, collects anything the command prints, and moves on. It does not wait for jobs to finish, it does not retry them, and it does not remember whether they succeeded.

Two implementations matter for this course:

| | Ubuntu 24.04 (ubu1) | Rocky Linux 9 (rocky1) |
|---|---|---|
| Package | `cron` (Debian's long-patched Vixie cron, version 3.0pl1) | `cronie` (a Vixie cron fork maintained by Red Hat and Fedora) plus `cronie-anacron` |
| Service | `cron.service` | `crond.service` |
| User crontabs stored in | `/var/spool/cron/crontabs/USER` | `/var/spool/cron/USER` |
| Daily/weekly/monthly jobs started by | `/etc/crontab` lines (or anacron if installed) | anacron, started hourly from `/etc/cron.hourly/0anacron` |

The schedule syntax is the same in both. The differences that bite (file naming in `/etc/cron.d`, time zone support, the anacron arrangement) are covered below as they come up.

Check that the daemon is running before anything else:

```bash
# Ubuntu 24.04 (on Rocky 9 the unit is crond)
systemctl is-active cron
```

```text
active
```

### 4.2 The five schedule fields

A crontab line has five time fields, then the command:

```text
┌──────── minute        0-59
│ ┌────── hour          0-23
│ │ ┌──── day of month  1-31
│ │ │ ┌── month         1-12 (or jan-dec)
│ │ │ │ ┌ day of week   0-7  (0 and 7 are Sunday, or sun-sat)
│ │ │ │ │
30 2 * * *  /opt/brewbase-ops/bin/bb-nightly-summary
```

Each field accepts:

| Form | Meaning | Example | Matches |
|---|---|---|---|
| `*` | every value | `*` in hour | every hour |
| number | exactly that value | `30` in minute | minute 30 |
| range `a-b` | a to b inclusive | `1-5` in day of week | Monday to Friday |
| list `a,b,c` | any of them | `0,30` in minute | minutes 0 and 30 |
| step `*/n` or `a-b/n` | every n-th value of the range | `*/5` in minute | 0, 5, 10, ... 55 |
| name | months and days only | `mon-fri` | Monday to Friday |

Cron runs a job when **all** the fields match, with one exception that surprises everybody. If both day of month and day of week are restricted (neither is `*`), the job runs when **either** matches. `0 9 1 * mon` does not mean "9:00 on the first of the month if it is a Monday"; it means "9:00 on the first of every month, and also 9:00 every Monday".

Steps count from the start of the range, not from when you saved the file. `*/5` in the minute field is `0-59/5`: minutes 0, 5, 10 and so on. `*/7` gives 0, 7, 14, ... 56 and then 0 again, so the gap across the hour is 4 minutes, not 7. `*/25` gives 0, 25 and 50. Use step values that divide the range evenly (for minutes: 1, 2, 3, 4, 5, 6, 10, 12, 15, 20, 30).

Common schedules, worked out:

| Entry | Runs |
|---|---|
| `*/5 * * * *` | every 5 minutes, at :00, :05 ... :55 (288 times a day) |
| `30 2 * * *` | 02:30 every day |
| `0 */6 * * *` | 00:00, 06:00, 12:00, 18:00 |
| `15 8 * * 1-5` | 08:15 Monday to Friday |
| `0 0 1 * *` | midnight on the first of each month |
| `0 3 * * 0` | 03:00 on Sundays (`7` also means Sunday) |
| `7 1 1 1,4,7,10 *` | 01:07 on the first day of each quarter |

Several **shortcuts** replace all five fields:

| Shortcut | Same as | Note |
|---|---|---|
| `@reboot` | once, when the cron daemon starts | at boot, and also if the daemon is restarted on some versions; not a substitute for a service |
| `@hourly` | `0 * * * *` | |
| `@daily` / `@midnight` | `0 0 * * *` | |
| `@weekly` | `0 0 * * 0` | |
| `@monthly` | `0 0 1 * *` | |
| `@yearly` / `@annually` | `0 0 1 1 *` | |

Avoid the exact top of the hour for heavy jobs. Everybody schedules at `0 * * * *` and `0 0 * * *`, so the shared database, backup server or API sees every job at once. Pick an odd minute like `17` or `43`.

### 4.3 Verifying a schedule before you rely on it

Cron has no "show me the next runs" command. Three habits make up for that:

1. **Read the line aloud field by field**, using the table above. Say "minute thirty, hour two, any day of month, any month, any day of week".
2. **Translate it into a systemd calendar expression and let `systemd-analyze` list the next runs.** `30 2 * * *` is `*-*-* 02:30:00`; `*/5 * * * *` is `*:0/5`; `15 8 * * 1-5` is `Mon..Fri 08:15`. C06-L18 teaches this syntax in full; it is the most reliable checker on the machine.
3. **Test the job with a schedule that fires soon** (`* * * * *` or the next minute), watch it run in the journal, then put the real schedule back.

```bash
# Ubuntu 24.04 or Rocky 9: the next three times "15 8 * * 1-5" would fire
systemd-analyze calendar --iterations=3 'Mon..Fri 08:15'
```

```text
  Original form: Mon..Fri 08:15
Normalized form: Mon..Fri *-*-* 08:15:00
    Next elapse: Fri 2026-11-13 08:15:00 UTC
       From now: 18h left
       Iter. #2: Mon 2026-11-16 08:15:00 UTC
       From now: 3 days left
       Iter. #3: Tue 2026-11-17 08:15:00 UTC
       From now: 4 days left
```

Your dates and "From now" values will differ, and when the machine is not set to UTC each run also gets an "(in UTC)" line. The point is the pattern: Friday, then Monday, skipping the weekend.

### 4.4 Where crontabs live

There are three kinds of cron table, and they differ in one important way: whether the line contains a **user field**.

**1. User crontabs.** Every account can have one. You never edit the file directly; you use the `crontab` command, which checks the syntax and tells the daemon:

```bash
crontab -e            # edit your crontab in $EDITOR (installs it when you save)
crontab -l            # list it
sudo crontab -u brewbase -l   # root can list (or -e) another user's crontab
crontab -r            # REMOVE your crontab entirely, without asking
```

`-r` sits next to `-e` on the keyboard and deletes everything with no confirmation. Keep a copy: `crontab -l > ~/crontab.backup`, or better, keep the source in Git and install it with `crontab FILE`. User crontab lines have **no user field**: the job runs as the crontab's owner.

```text
# m  h  dom mon dow  command
*/5  *  *   *   *    /opt/brewbase-ops/bin/check-orders
```

Access is controlled by `/etc/cron.allow` and `/etc/cron.deny`. If `cron.allow` exists, only users listed in it may have a crontab; otherwise anyone not in `cron.deny` may.

**2. System crontabs: `/etc/crontab` and `/etc/cron.d/*`.** These are plain files you edit with an editor (as root) or install from a package or configuration management. Their lines have a **sixth field, the user** to run as:

```text
# m  h  dom mon dow  user      command
*/5  *  *   *   *    brewbase  /opt/brewbase-ops/bin/check-orders
```

Put your own jobs in a file in `/etc/cron.d/` named after the application (`/etc/cron.d/brewbase-ops`), not in `/etc/crontab`, which belongs to the distribution. One file per application is easy to deploy, review and remove. Rules for `/etc/cron.d` files:

- owned by root, mode `0644` (not group- or world-writable; cron ignores unsafe files);
- on **Ubuntu/Debian**, the **file name must contain only letters, digits, underscores and hyphens**. `brewbase-ops` works; `brewbase-ops.cron` or `brewbase.conf` is **silently ignored**. cronie on Rocky is more relaxed, but use the strict form everywhere;
- the last line must end with a newline. Most editors add one; scripts that write the file with `printf` sometimes do not, and cron then ignores the final line.

You do not need to restart cron after changing these files; both implementations notice modified crontabs on their next minute check.

**3. The periodic directories: `/etc/cron.hourly`, `cron.daily`, `cron.weekly`, `cron.monthly`.** Here you drop an executable **script**, with no schedule at all. A helper called **`run-parts`** runs every executable in the directory, in name order, at a time chosen by the distribution. On Ubuntu 24.04 `/etc/crontab` starts them like this:

```text
17 *	* * *	root	cd / && run-parts --report /etc/cron.hourly
25 6	* * *	root	test -x /usr/sbin/anacron || { cd / && run-parts --report /etc/cron.daily; }
47 6	* * 7	root	test -x /usr/sbin/anacron || { cd / && run-parts --report /etc/cron.weekly; }
52 6	1 * *	root	test -x /usr/sbin/anacron || { cd / && run-parts --report /etc/cron.monthly; }
```

So daily scripts run at 06:25 (unless anacron is installed, section 4.8). Debian's `run-parts` has the same **naming rule** as `/etc/cron.d`: a script called `bb-cleanup` runs, `bb-cleanup.sh` is skipped without any message. Always test the directory with:

```bash
# Ubuntu 24.04: list what would run, without running it
run-parts --test /etc/cron.daily
```

```text
/etc/cron.daily/apport
/etc/cron.daily/apt-compat
/etc/cron.daily/dpkg
/etc/cron.daily/logrotate
/etc/cron.daily/man-db
```

The exact list depends on installed packages. If your script is missing from this list, cron will never run it. (Rocky's `run-parts` is a shell script that skips backup-style names such as `*~`, `*.rpmnew` and `*.swp` but runs names with dots.)

**Which to choose:**

| Situation | Use |
|---|---|
| A personal job, runs as you, nobody else maintains it | user crontab (`crontab -e`) |
| An application job on a server, deployed with the application, needs a specific service account | a file in `/etc/cron.d/` |
| "Once a day, I do not care exactly when", root, part of a package | a script in `/etc/cron.daily/` |
| Anything new and important on a systemd machine | consider a systemd timer (C06-L18) |

### 4.5 The cron environment

When you run `check-orders` in your terminal it inherits everything your login shell set up: a long `PATH`, your aliases, your locale, your current directory, variables exported in `~/.bashrc`. Cron gives a job almost none of that. On both Ubuntu and Rocky a job starts with:

| Variable | Value under cron | In your terminal, typically |
|---|---|---|
| `SHELL` | `/bin/sh` (dash on Ubuntu, bash in POSIX mode on Rocky) | `/bin/bash` |
| `PATH` | `/usr/bin:/bin` | `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:...` plus your additions |
| `HOME` | the user's home directory from `/etc/passwd` | the same |
| `LOGNAME` / `USER` | the user | the same |
| current directory | the user's home directory | wherever you were |
| terminal | none: no TTY, no colours, no prompts | your terminal |
| `~/.bashrc`, `~/.profile` | **not read** | read |

Four consequences explain most broken cron jobs:

1. **Commands outside `/usr/bin` and `/bin` are "not found".** `/usr/local/bin/bb-logs`, `/usr/sbin/ss`, `/opt/brewbase-ops/bin/check-orders` all fail when called by name. Use absolute paths, or set `PATH=` at the top of the crontab or of the script.
2. **The command line is run by `/bin/sh`, not bash.** Bash syntax typed directly into the crontab line (`[[ ]]`, `{1..5}`, `&>`) breaks under dash. Keep the crontab line simple and put the logic in a script with a `#!/usr/bin/env bash` shebang, or set `SHELL=/bin/bash`.
3. **Relative paths resolve against the home directory.** `./config/orders.conf` means `/home/USER/config/orders.conf` under cron. Scripts should locate their own files (C06-L05's `here=` pattern) or use absolute paths.
4. **Nothing interactive works.** A `sudo` that asks for a password, an `ssh` that asks to confirm a host key, a `read` from the keyboard: each hangs or fails.

You can set variables at the top of any crontab; they apply to the lines below them:

```text
SHELL=/bin/bash
PATH=/opt/brewbase-ops/bin:/usr/local/bin:/usr/bin:/bin
MAILTO=""
```

These are plain assignments: cron does not expand `$HOME` or `$PATH` inside them, so `PATH=$PATH:/opt/x` produces a literal `$PATH`. Write the whole value.

The fastest way to see the cron environment on your own machine is to ask cron:

```bash
# Ubuntu 24.04: install a temporary job, wait a minute, read the result, remove the job
( crontab -l 2>/dev/null; echo '* * * * * env > /tmp/cron-env.txt' ) | crontab -
sleep 65; cat /tmp/cron-env.txt
crontab -l | grep -v 'cron-env' | crontab -; rm /tmp/cron-env.txt
```

```text
HOME=/home/admin
LOGNAME=admin
PATH=/usr/bin:/bin
LANG=C.UTF-8
SHELL=/bin/sh
PWD=/home/admin
```

The exact list varies a little (Ubuntu's cron passes `LANG` from `/etc/default/locale`; cronie adds a few variables). To reproduce the environment while debugging, without waiting for cron:

```bash
# Ubuntu 24.04: run a command the way cron would - empty environment, sh, home directory as cwd
cd ~ && env -i HOME="$HOME" LOGNAME="$USER" PATH=/usr/bin:/bin SHELL=/bin/sh /bin/sh -c 'check-orders'
```

```text
/bin/sh: 1: check-orders: not found
```

If the job works under `env -i`, it will almost always work under cron.

### 4.6 The `%` trap

In a crontab command, an unescaped **`%` is turned into a newline**, and everything after the first `%` is fed to the command on **standard input**. This exists so you could write `mail -s report root%Line one%Line two`, which nobody does any more. It means this innocent line:

```text
30 2 * * * brewbase /opt/brewbase-ops/bin/bb-logs --format csv > /var/tmp/report-$(date +%F).csv
```

is cut at the `%`. The shell receives `... > /var/tmp/report-$(date +` and fails with a syntax error about an unterminated command substitution. Escape each `%` with a backslash in the crontab, or (better) move the logic into a script, where `%` is just a character:

```text
30 2 * * * brewbase /opt/brewbase-ops/bin/bb-logs --format csv > /var/tmp/report-$(date +\%F).csv
```

### 4.7 Where the output goes: mail, logs and the journal

Anything a cron job writes to stdout or stderr is collected by cron and **mailed** to the crontab's owner (or to the address in `MAILTO`). On a modern server there is usually no mail transfer agent installed, so Ubuntu's cron logs `(CRON) info (No MTA installed, discarding output)` and your error message is gone. Even when mail works, local mail to `root` is rarely read.

Decide explicitly where output goes. Three good options:

**Option A: append to a log file.** Redirect both streams, and make sure the file is rotated (C02-L12's logrotate):

```text
*/5 * * * * brewbase /opt/brewbase-ops/bin/check-orders >> /var/log/brewbase/health.log 2>&1
```

Order matters: `>> file 2>&1` sends both streams to the file; `2>&1 >> file` sends only stdout there.

**Option B: send it to the journal with `logger`.** `logger` writes each line it reads to the system log, which on Ubuntu and Rocky is the journal. `-t` sets a **tag** (the `SYSLOG_IDENTIFIER` field), so you can find all the job's lines with `journalctl -t`:

```text
*/5 * * * * brewbase /opt/brewbase-ops/bin/check-orders 2>&1 | logger -t bb-health
```

```bash
# Ubuntu 24.04 or Rocky 9
journalctl -t bb-health --since "1 hour ago" --no-pager
```

```text
Nov 12 10:05:01 ubu1 bb-health[24117]: OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
Nov 12 10:10:01 ubu1 bb-health[24203]: OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
```

Add a priority with `-p`: `logger -t bb-health -p user.err` marks lines as errors, so `journalctl -p err` finds them. One cost: in a pipeline, cron's shell sees the exit status of `logger`, not of `check-orders` (C06-L19 shows how to keep it). An alternative with the same effect is `systemd-cat -t bb-health /opt/brewbase-ops/bin/check-orders`, which connects the command's output to the journal and keeps its exit status.

**Option C: `MAILTO` to a real address** when the host can deliver mail and a human wants it. Set `MAILTO=""` to disable mail entirely once output goes somewhere better.

Cron itself also logs every job it starts. On Ubuntu:

```bash
journalctl -u cron --since today --no-pager | tail -n 3
```

```text
Nov 12 10:10:01 ubu1 CRON[24201]: pam_unix(cron:session): session opened for user brewbase(uid=998) by brewbase(uid=0)
Nov 12 10:10:01 ubu1 CRON[24203]: (brewbase) CMD (/opt/brewbase-ops/bin/check-orders 2>&1 | logger -t bb-health)
Nov 12 10:10:01 ubu1 CRON[24201]: pam_unix(cron:session): session closed for user brewbase
```

On Rocky, use `journalctl -u crond` (the lines are tagged `CROND`). A `CMD` line proves cron **started** the job. It says nothing about whether the job succeeded; that is what your own log lines are for.

### 4.8 Time zones and machines that are not always on

**Time zones.** Cron schedules run in the system time zone (`timedatectl` shows it). Servers are usually set to UTC so that logs from many machines line up; then `30 2 * * *` is 02:30 UTC, which may be the middle of the business day elsewhere. cronie (Rocky) supports a `CRON_TZ=Europe/Berlin` line that makes the following entries use that zone. Debian's cron on Ubuntu does not document `CRON_TZ`; check `man 5 crontab` on your system before relying on it, or convert the time to the system zone, or use a systemd timer, whose `OnCalendar=` accepts a time zone (C06-L18). Around daylight-saving changes, local-time schedules between 01:00 and 03:00 can run twice or not at all: another reason to keep servers on UTC.

**Machines that are switched off.** Cron does not catch up. A laptop or lab VM that is off at 06:25 simply skips that day's `cron.daily`. **anacron** solves this for daily, weekly and monthly jobs: it records in `/var/spool/anacron/` when each job last ran and, when it starts, runs any job whose period has passed. Its table `/etc/anacrontab` has the form `period-in-days  delay-in-minutes  job-id  command`:

```text
# Rocky 9 /etc/anacrontab (excerpt)
RANDOM_DELAY=45
START_HOURS_RANGE=3-22
1	5	cron.daily		nice run-parts /etc/cron.daily
7	25	cron.weekly		nice run-parts /etc/cron.weekly
@monthly 45	cron.monthly		nice run-parts /etc/cron.monthly
```

On **Rocky 9** anacron is the normal arrangement: `/etc/cron.hourly/0anacron` starts it every hour, and it runs the daily jobs once per day between 03:00 and 22:00, after a delay of 5 minutes plus a random 0-45. On **Ubuntu Server 24.04** anacron is usually not installed (it is on Ubuntu Desktop), so the `/etc/crontab` lines in section 4.4 run the directories at fixed times. anacron works for root's periodic jobs with a granularity of a day; for "catch up after downtime" on your own jobs, systemd timers with `Persistent=true` (C06-L18) are the modern answer.

### Key terms

- **cron / crond:** the daemon that runs scheduled commands; `cron.service` on Ubuntu, `crond.service` (cronie) on Rocky.
- **crontab:** a table of schedules and commands; also the command that installs a user's table.
- **user field:** the sixth field in `/etc/crontab` and `/etc/cron.d/*` lines, naming the account to run as.
- **run-parts:** runs every executable in a directory in name order; used for `/etc/cron.daily` and friends.
- **step value:** `*/n` or `a-b/n`, every n-th value of the range, counted from its start.
- **`MAILTO`:** where cron mails job output; `""` disables mail.
- **`logger`:** writes lines to the system log (the journal) with a tag set by `-t`.
- **anacron:** runs daily, weekly and monthly jobs that were missed while the machine was off.

## 5. Architecture and working principles

Every minute, the cron daemon follows the same loop:

1. **Wake** at the start of the minute; jobs start within a second or two of :00.
2. **Reload changed tables.** It checks the modification times of `/etc/crontab`, the `/etc/cron.d` directory and the spool directory, and re-reads any table that changed. A user table with a syntax error is refused by `crontab` at install time; a broken system file is logged and skipped.
3. **Match.** For each entry, it compares the five fields with the current minute in the system time zone (or `CRON_TZ` on cronie).
4. **Fork and run.** For each match, it forks a child, opens a PAM session for the user (the `session opened` line in the journal), sets the minimal environment plus any variables from the table, changes to the user's home directory, splits the command at the first unescaped `%`, and runs `$SHELL -c "command"` with the rest as stdin.
5. **Collect output.** The child's stdout and stderr go back to cron. If anything was written, cron mails it to `MAILTO` or the owner; without a mail transfer agent it logs that it discarded it.
6. **Forget.** When the job ends, cron keeps no record of the exit status by default. There is no retry, no history, no "last run" timestamp, and no protection against the previous run still going.

Step 6 is cron's main weakness and the reason C06-L18 exists. Two consequences to design for now:

- **Overlap.** A job scheduled every 5 minutes that sometimes takes 7 will run twice at once. Protect jobs with the `flock` pattern from C06-L08 (C06-L19 shows it in a crontab line).
- **Evidence.** If you want to know whether a job succeeded, the job must say so: a log line with a tag, an exit-status line, a timestamp file it updates. Cron will not tell you.

## 6. Real-world engineering examples

These are illustrative scenarios, typical of what operations teams meet.

- **The backup that ran for a year without backing anything up.** A nightly `pg_dump` job used `pg_dump` by name. It worked when tested by hand. Under cron, `/usr/lib/postgresql/16/bin` was not in `PATH`, the job failed every night, and the error went to local mail for root, which nobody read. It was discovered during a restore. Fix: absolute paths, output to the journal with a tag, and an alert when the tagged "backup complete" line has not appeared for 26 hours.
- **The Monday job that also ran on the first.** A weekly report was scheduled `0 7 1-7 * mon` to mean "the first Monday of the month". Because day of month and day of week are combined with OR, it ran on every Monday and on days 1 to 7 of every month. Fix: schedule it every Monday and let the script exit early unless `date +%d` is 07 or lower (escaped as `\%d` if written in the crontab line).
- **The package script that never ran.** An engineer copied `cleanup.sh` into `/etc/cron.daily/` on an Ubuntu server and moved on. Debian's `run-parts` skips file names containing a dot, so it never ran; `run-parts --test /etc/cron.daily` would have shown that in one second.
- **The two copies of the same job.** A 5-minute sync job sometimes took 9 minutes when the remote side was slow. Two copies overlapped and corrupted each other's temporary files. Fix: `flock -n` around the job (C06-L08, C06-L19).

## 7. Technical demonstration

All commands are for **ubu1 (Ubuntu Server 24.04)** unless marked; the Rocky differences are noted.

### 7.1 A user crontab that proves it ran

```bash
mkdir -p ~/cron-demo
crontab -l 2>/dev/null > ~/cron-demo/backup.crontab   # keep what was there
cat > ~/cron-demo/demo.crontab <<'TAB'
MAILTO=""
* * * * * date '+tick \%H:\%M:\%S' | logger -t cron-demo
TAB
crontab ~/cron-demo/demo.crontab
crontab -l
```

```text
MAILTO=""
* * * * * date '+tick \%H:\%M:\%S' | logger -t cron-demo
```

Notice the escaped `\%` characters: cron removes the backslashes before running the line. Wait about two minutes, then:

```bash
journalctl -t cron-demo --since "5 min ago" --no-pager
journalctl -u cron --since "5 min ago" --no-pager | grep CMD
```

```text
Nov 12 11:02:01 ubu1 cron-demo[25510]: tick 11:02:01
Nov 12 11:03:01 ubu1 cron-demo[25530]: tick 11:03:01
Nov 12 11:02:01 ubu1 CRON[25508]: (admin) CMD (date '+tick \%H:\%M:\%S' | logger -t cron-demo)
Nov 12 11:03:01 ubu1 CRON[25528]: (admin) CMD (date '+tick \%H:\%M:\%S' | logger -t cron-demo)
```

Now remove the backslashes, install again, and wait a minute: `cron-demo` lines stop appearing, and `journalctl -u cron` shows the command cut at the `%`. Put back your original table when done: `crontab ~/cron-demo/backup.crontab` (or `crontab -r` if it was empty).

### 7.2 A system job in `/etc/cron.d`

```bash
sudo tee /etc/cron.d/demo-env >/dev/null <<'TAB'
# Demo: what PATH does a job in /etc/cron.d get? Remove after the demo.
* * * * * nobody env | grep -E '^(PATH|SHELL|HOME)=' | logger -t cron-env
TAB
sudo chmod 644 /etc/cron.d/demo-env
sleep 70; journalctl -t cron-env --since "2 min ago" --no-pager
sudo rm /etc/cron.d/demo-env
```

```text
Nov 12 11:10:01 ubu1 cron-env[25801]: HOME=/nonexistent
Nov 12 11:10:01 ubu1 cron-env[25801]: PATH=/usr/bin:/bin
Nov 12 11:10:01 ubu1 cron-env[25801]: SHELL=/bin/sh
```

Three lessons in one output: the job ran as `nobody` because of the user field; `PATH` is the short default even though `/etc/crontab` sets a longer one (those variables apply only inside `/etc/crontab`); and `HOME` is whatever `/etc/passwd` says, here a directory that does not exist. Repeat with the file named `demo-env.cron` and nothing appears: the name with a dot is ignored on Ubuntu.

### 7.3 Reproduce a cron failure without waiting

```bash
# Ubuntu 24.04: works in your shell...
check-orders; echo "exit=$?"
# ...but not with cron's environment
cd ~ && env -i HOME="$HOME" LOGNAME="$USER" PATH=/usr/bin:/bin /bin/sh -c 'check-orders; echo "exit=$?"'
```

```text
OK: brewbase-orders active, http://127.0.0.1:3000/healthz healthy
exit=0
/bin/sh: 1: check-orders: not found
exit=127
```

Exit status 127 means "command not found". Fix by calling `/opt/brewbase-ops/bin/check-orders` or setting `PATH=` in the crontab, then run the `env -i` test again until it passes.

### 7.4 Rocky 9 differences

```bash
# Rocky 9
systemctl is-active crond
sudo cat /etc/anacrontab
sudo ls /var/spool/anacron/        # cron.daily cron.weekly cron.monthly timestamps
journalctl -u crond --since today --no-pager | grep CMD | tail -n 2
```

```text
active
...
cron.daily  cron.monthly  cron.weekly
Nov 12 11:01:01 rocky1 CROND[4410]: (root) CMD (run-parts /etc/cron.hourly)
Nov 12 11:01:01 rocky1 anacron[4419]: Anacron started on 2026-11-12
```

The hourly run at minute 01 starts anacron, which decides whether the daily jobs are due.

## 8. Hands-on lab

The full lab is in [`../labs/LAB17_Schedule_The_Health_Check/README.md`](../labs/LAB17_Schedule_The_Health_Check/README.md). Summary:

- **Objective:** schedule `check-orders` every five minutes and a nightly log summary built on `bb-logs`, both through `/etc/cron.d/brewbase-ops`, running as the `brewbase` account, logging to the journal with the tags `bb-health` and `bb-nightly`; prove both ran using `journalctl`.
- **Environment and cost:** ubu1; free; about 45 minutes; needs `sudo`. `setup.sh` installs reference copies of the scripts in `/opt/brewbase-ops` and starts a stand-in orders service if C02-LAB11's is not running.
- **Validation:** `sudo bash check.sh` finds the cron file, checks its name, owner, mode and the two schedules, confirms the cron service is active, and counts at least three tagged journal records.
- **Cleanup:** `sudo bash cleanup.sh`. Keep the result if you continue to C06-L18, which converts these jobs to timers.

**Browser practice:** this lesson's page has a cron daemon running inside the browser VM. Install the 7.1 demo, read its output with `journalctl`, and try the `%` and `env -i` experiments without touching your own servers.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Works by hand, `not found` (exit 127) under cron | `PATH` is `/usr/bin:/bin` | Absolute paths or a `PATH=` line; test with `env -i` |
| No output from the job anywhere | Output mailed and discarded (no MTA) | Redirect to a log file or `logger -t`; `MAILTO=""` |
| Command cut short, `Syntax error: Unterminated quoted string` or `end of file unexpected` | Unescaped `%` | `\%` in the crontab, or move it into a script |
| Job in `/etc/cron.d/` never runs on Ubuntu | File name contains a dot, wrong owner, or group/world-writable | Rename to letters, digits, `-` and `_`; `chown root:root`; `chmod 644` |
| Script in `/etc/cron.daily/` never runs | Name has a dot (Debian `run-parts`) or no execute bit | Rename; `chmod +x`; check with `run-parts --test` |
| Last line of the file ignored | No newline at end of file | Add the newline; `crontab` refuses such a file with a message |
| `/etc/cron.d` line runs as the wrong user, or not at all | User field missing, so the command's first word was taken as the user | System tables need the user field; user crontabs must not have it |
| Bash syntax in the crontab line fails | `SHELL` is `/bin/sh` | Put the logic in a bash script, or `SHELL=/bin/bash` |
| Relative file "not found" | Current directory is `$HOME` | Absolute paths, or `cd` inside the script to its own directory |
| Runs at the "wrong" time | System time zone is UTC | `timedatectl`; convert, or `CRON_TZ` on cronie |
| Weekly job runs on extra days | Day of month and day of week both restricted (OR rule) | Restrict one field, test the other in the script |
| Job ran twice at once | Previous run still going | `flock -n /run/lock/JOB.lock command` |

**Debugging procedure:** is the daemon active (`systemctl is-active cron`)? Did cron start the job (`journalctl -u cron | grep CMD`)? If not, check the file name, mode, owner, user field and schedule. If it started, what did it print (your log or tag)? If nothing was captured, add `>> /tmp/job.log 2>&1`, wait one run, and read it. Then reproduce with `env -i`. C06-L19 turns this into a full routine.

**Security notes:** a script that root runs from cron must not be writable by anyone else, nor sit in a directory others can write to; otherwise any user who can edit it gets root. Do not put secrets in crontab lines (`crontab -l` and process listings show them); read them from a file with mode `600`. Run jobs as a dedicated service account, not root, whenever the job allows it.

## 10. Best practices

- **One file per application in `/etc/cron.d/`**, named with letters, digits and hyphens, owned by root, mode `644`, kept in Git.
- **Keep the crontab line short:** a schedule, a user and one absolute path to a script. Logic, `%` signs and bash syntax belong in the script.
- **Set `PATH`, `SHELL` and `MAILTO=""` explicitly** at the top of the file so nobody depends on defaults.
- **Send output to the journal with a tag** (`logger -t` or `systemd-cat -t`) or to a rotated log file; never leave it to local mail.
- **Test with `env -i` and a one-minute schedule**, read the result, then set the real schedule; check the schedule with `systemd-analyze calendar`.
- **Avoid :00 for heavy jobs**; add `flock` to any job that might outlast its interval.
- **Make the job report success as well as failure**, so "no line today" is itself a signal you can alert on.
- **Back up user crontabs** before editing (`crontab -l > file`), and never type `crontab -r` on a server.

## 11. Knowledge check

1. **(Multiple choice)** Which entry runs at 06:45 every weekday? a) `45 6 * * 1-5` b) `6 45 * * 1-5` c) `45 6 1-5 * *` d) `*/45 6 * * mon-fri`
2. **(Calculation)** List the minutes in an hour at which `*/20 * * * *` runs, and how many times per day `*/5 * * * *` runs.
3. **(Conceptual)** Why does a line copied from your user crontab into `/etc/cron.d/brewbase-ops` fail, and what must you add?
4. **(Output interpretation)** `journalctl -u cron` shows `(brewbase) CMD (/opt/brewbase-ops/bin/bb-logs --since $(date +)` and no report appears. What happened and what is the fix?
5. **(Scenario)** `backup.sh` in `/etc/cron.daily/` on ubu1 is executable, works by hand, yet has never run. Give the cause and the one command that would have revealed it.
6. **(Practical)** Write a `/etc/cron.d` file that runs `/opt/brewbase-ops/bin/check-orders` every 5 minutes as `brewbase`, sends both output streams to the journal with the tag `bb-health`, and sends no mail.
7. **(Conceptual)** Name four differences between cron's environment and your interactive shell, and say how each can break a job.
8. **(Scenario)** A laptop is usually off at 06:25. Which jobs never run, what does Rocky 9 use to fix this for the periodic directories, and what is the modern alternative for your own jobs?
9. **(Multiple choice)** `0 9 1 * mon` runs: a) only when the 1st is a Monday b) on the 1st of every month and every Monday c) on every Monday in January d) never

Answers with explanations: [`../exercises/L17_answers.md`](../exercises/L17_answers.md)

## 12. Practical assignment

**Schedule Brewbase's disk-usage report.** Brewbase wants a short report of the five largest directories under `/var/log/brewbase` every weekday at 07:40 and a cleanup of temporary export files older than 7 days every Sunday at 03:17.

1. Write `/opt/brewbase-ops/bin/bb-disk-report` (bash, strict mode) that prints the five largest entries under `/var/log/brewbase` with `du -s` and `sort`, preceded by a line with the date in `YYYY-MM-DD` form.
2. Write `/opt/brewbase-ops/bin/bb-clean-exports` that deletes `*.csv` files older than 7 days in `/var/tmp/brewbase-exports` and prints how many it deleted.
3. Schedule both in `/etc/cron.d/brewbase-reports` as the `brewbase` account, with explicit `SHELL`, `PATH` and `MAILTO`, sending output to the journal with the tags `bb-disk` and `bb-clean`.
4. Prove each job works under cron's environment **before** the real schedule fires, and verify both schedules with `systemd-analyze calendar`.

**Acceptance criteria:**

- The cron file has a valid name, is owned by root with mode `644`, and has exactly two job lines, with the user field.
- `systemd-analyze calendar` output for your translated schedules shows the next run on a weekday at 07:40 and on a Sunday at 03:17.
- Running each job line's command under `env -i` (as in 7.3) succeeds, and a temporary one-minute schedule produces tagged journal lines for both jobs.
- No `%` problem: the report's date line is present in the journal.

Hints (open only after a real attempt): [`../exercises/L17_hints.md`](../exercises/L17_hints.md) · Reference solution (open last): [`../exercises/L17_solution.md`](../exercises/L17_solution.md)

## 13. Lesson summary

- **cron** wakes every minute and starts commands whose five fields (minute, hour, day of month, month, day of week) match; it does not retry, catch up or record results.
- **Fields** take `*`, numbers, ranges, lists, steps and names; day of month and day of week combine with **OR** when both are set; `@daily` and friends are shortcuts. Verify schedules by translating them for `systemd-analyze calendar` and by a one-minute test.
- **User crontabs** (`crontab -e/-l`) have no user field; **`/etc/cron.d/*`** and `/etc/crontab` have one; **`/etc/cron.daily` and friends** run executables through `run-parts`. On Ubuntu, names with dots are silently skipped in `/etc/cron.d` and the periodic directories.
- **The cron environment** is minimal: `SHELL=/bin/sh`, `PATH=/usr/bin:/bin`, cwd `$HOME`, no profile, no terminal. Use absolute paths and explicit variables; reproduce with `env -i`.
- **`%` becomes a newline**; escape it as `\%` or keep it in a script.
- **Send output to the journal** with `logger -t TAG` (or `systemd-cat`) or to a rotated log; `MAILTO=""` stops mail; `journalctl -u cron` (Ubuntu) or `-u crond` (Rocky) proves a job started.
- **Time zones:** the system zone; `CRON_TZ` on cronie. **anacron** catches up missed daily, weekly and monthly jobs; it is the default on Rocky 9.

## 14. Further learning

Optional. This lesson is complete without these.

- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): the "Bash Startup Files" section explains exactly which files a non-interactive shell such as a cron job reads, and why `~/.bashrc` settings never reach it.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge & the #bash community): the Bash FAQ has a well-known entry on why a script works in a terminal but not from cron.
- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `systemd.time` man page documents the calendar syntax used here to check cron schedules, and is the starting point for C06-L18.
