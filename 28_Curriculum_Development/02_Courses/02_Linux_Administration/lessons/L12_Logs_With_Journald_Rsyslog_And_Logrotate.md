---
id: C02-L12
course: C02
module: C02-M4
title: Logs with journald, rsyslog and logrotate
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C02-L11]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with systemd 255 (C02-L02)", "rocky1: Rocky Linux 9 with systemd 252 (C02-L02)", "journalctl and systemd-journald", "rsyslog 8 (preinstalled on both)", "logrotate 3 (logrotate.timer on both)", "logger (util-linux)", "dmesg", "systemd-journal-remote (installed by the lab to import sample events)"]
diagrams: []
labs: [C02-LAB12]
browser: {runtime: linux, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Logs with journald, rsyslog and logrotate

## 1. Lesson introduction

On Tuesday morning the Brewbase ops lead asks four questions about Monday: why did the orders API go down at 06:15, how many times did it fail before it came back, who was trying to log in over SSH all night, and what killed the monthly sales report in the afternoon? The server was rebooted on Monday night for a kernel update. If its journal was kept only in memory, the answers left with the reboot. If they were kept, they are buried among tens of thousands of lines, and `grep` through a text file will take a while.

Logs are the evidence of everything a server did. Linux keeps them in two complementary systems: the **systemd journal** (journald), a structured, indexed store that every service on Ubuntu and Rocky writes to, and the classic **text files** in `/var/log`, written by **rsyslog** and by applications. A third tool, **logrotate**, stops the text files from filling the disk.

This lesson teaches you to answer questions like the ones above in seconds: filter the journal by unit, boot, priority, time and any field; make the journal survive reboots with a size limit; find the traditional files on both distribution families and understand what rsyslog does; and write and test a rotation policy for an application's own logs. C02-L13 then uses these skills to diagnose failed services.

**The problem this lesson solves:** without log skills, every incident starts with "I don't know what happened"; with them, you can reconstruct a timeline from evidence, prove what failed and why, and keep enough history without running out of disk.

## 2. Prerequisites

- You can manage services with `systemctl`, read `systemctl status`, and you built `brewbase-orders.service` ([C02-L11](L11_Systemd_Writing_And_Managing_Services.md)).
- You know process IDs, signals and that a running process can keep a deleted file open ([C02-L10](L10_Processes_Signals_And_Job_Control.md)).
- You know the filesystem hierarchy, including `/var/log` and `/run` ([C02-L04](L04_The_Filesystem_Hierarchy_And_Navigation.md)), and pipes with `grep`, `sort`, `uniq -c` and `wc -l` ([C02-L05](L05_Working_With_Files_Text_And_Archives.md)).

**Self-check:**
1. Where does the output of a systemd service's `print()` or `echo` go?
2. What is the difference between `/run` and `/var` in terms of surviving a reboot?
3. Which command counts the lines of output of another command?

## 3. Learning objectives

After this lesson you will be able to:

1. **Query** the journal by unit, boot, priority, time range and field, and **follow** it live.
2. **Configure** persistent journal storage and size limits.
3. **Locate** traditional log files on Ubuntu and Rocky and **explain** the role of rsyslog.
4. **Write** a logrotate policy for an application log and **test** it.

## 4. Conceptual explanation

### 4.1 Where log messages come from

A **log message** is a timestamped line of text that a program, the kernel or systemd records about something that happened. On a modern Linux server messages enter the logging system through four doors, and **all four lead to systemd-journald**, the journal daemon:

| Source | How it logs | Example |
|---|---|---|
| A **service's stdout and stderr** | systemd connects them to journald automatically | the orders-api stub's `print()` lines |
| The classic **syslog API** | the program writes to the socket `/dev/log`, which journald owns | `sshd`, `cron`, `sudo`; the `logger` command |
| The **native journal API** | `sd_journal_send()` with extra structured fields | systemd itself, some newer programs |
| The **kernel** | the kernel ring buffer (`/dev/kmsg`), read by journald | driver messages, the OOM killer, filesystem errors |

journald stores everything in the **journal**, then **rsyslog** (installed and running by default on both Ubuntu Server 24.04 and Rocky 9) receives a copy of each message and writes it to classic text files in `/var/log/` according to its rules. On Ubuntu rsyslog receives messages that journald forwards to it over a socket; on Rocky it reads the journal directly (its `imjournal` module). Many applications also write their **own log files** (nginx in `/var/log/nginx/`, the stub in `/var/log/brewbase/`), which bypass both systems and need logrotate.

So the same `sshd` failed-login message is found three ways: `journalctl -u ssh` (Ubuntu) or `-u sshd` (Rocky), `/var/log/auth.log` (Ubuntu) or `/var/log/secure` (Rocky), and, if forwarded, a central log system (section 4.10).

### 4.2 The journal: structured entries

The journal is not a text file. It is a set of **binary, indexed files** in which each entry is a collection of **fields**:

| Field | Meaning | Example |
|---|---|---|
| `MESSAGE` | The text | `Failed password for root from 203.0.113.45 port 50001 ssh2` |
| `PRIORITY` | Severity 0-7 (section 4.4) | `6` |
| `SYSLOG_IDENTIFIER` | The tag the program gave | `sshd` |
| `_PID`, `_UID`, `_GID`, `_COMM`, `_EXE`, `_CMDLINE` | Who sent it (added by journald, cannot be faked by the program) | `_COMM=sshd` |
| `_SYSTEMD_UNIT` | The unit the sender belongs to | `ssh.service` |
| `_BOOT_ID` | Which boot the entry belongs to | 32 hex digits |
| `_TRANSPORT` | Which door it came through | `stdout`, `syslog`, `journal`, `kernel` |
| `_HOSTNAME`, `_MACHINE_ID` | Which machine | `ubu1` |

Fields whose names start with `_` are **trusted**: journald fills them in from the kernel's knowledge of the sending process. That is why `journalctl _UID=998` or `_SYSTEMD_UNIT=brewbase-orders.service` can be relied on, while anyone can write a message that *says* it is from sshd.

Benefits over plain text: fast filtering by any field without `grep`, exact boot boundaries, precise timestamps (microseconds, stored in UTC and shown in your time zone), and output in several formats including JSON for tools. Drawbacks: you need `journalctl` to read it, and other machines' tools may expect text, which is one reason rsyslog is still installed.

### 4.3 Volatile or persistent storage

journald can keep the journal in two places:

| Location | Survives reboot? | Used when |
|---|---|---|
| `/run/log/journal/MACHINE-ID/` | **No** (`/run` is a tmpfs in RAM) | **volatile** storage |
| `/var/log/journal/MACHINE-ID/` | **Yes** | **persistent** storage |

The `Storage=` setting in `/etc/systemd/journald.conf` decides:

| Value | Behaviour |
|---|---|
| `auto` (the default) | Persistent **if `/var/log/journal/` exists**, otherwise volatile |
| `persistent` | Always persistent; creates `/var/log/journal/` if needed |
| `volatile` | Memory only |
| `none` | Keep nothing (messages can still be forwarded to rsyslog) |

On Ubuntu 24.04 the directory `/var/log/journal` normally exists, so the journal is already persistent. On RHEL-family systems it has often been volatile by default, with rsyslog's text files providing the persistent record; check on your rocky1 with `ls -d /var/log/journal` and `journalctl --list-boots`. Do not rely on defaults: state `Storage=persistent` explicitly on every server where you need last week's evidence.

**Size limits.** A persistent journal must not fill `/var`. journald limits itself with:

| Setting | Meaning | Default |
|---|---|---|
| `SystemMaxUse=` | Maximum disk space for the persistent journal | 10% of the filesystem, at most 4 GiB |
| `SystemKeepFree=` | Space journald leaves free for others | 15% of the filesystem, at most 4 GiB |
| `SystemMaxFileSize=` | Size of each journal file before it is rotated | 1/8 of `SystemMaxUse=` |
| `MaxRetentionSec=` | Delete entries older than this | none (size limits only) |
| `RuntimeMaxUse=` etc. | The same for the volatile journal in `/run` | 10% of `/run` |

When a limit is reached, journald deletes the oldest **journal files** (it rotates them itself; logrotate never touches the journal). Change settings with a **drop-in** rather than editing the main file, exactly as with units:

```ini
# /etc/systemd/journald.conf.d/50-persistent.conf
[Journal]
Storage=persistent
SystemMaxUse=500M
```

then `sudo systemctl restart systemd-journald` and `sudo journalctl --flush` (moves anything still in `/run` to `/var`). `journalctl --disk-usage` shows the current size; `sudo journalctl --vacuum-size=200M` or `--vacuum-time=14d` deletes old archived files immediately.

**Who may read it.** Without `sudo`, `journalctl` shows only your own user's messages. Members of the groups `adm` and `systemd-journal` (and `wheel` on the RHEL family) can read the whole system journal, which is safer than giving people `sudo` just to read logs.

### 4.4 Priorities: emerg to debug

Every message has a **priority** (severity) from the syslog standard:

| Number | Name | Keyword | Use |
|---|---|---|---|
| 0 | Emergency | `emerg` | System unusable |
| 1 | Alert | `alert` | Act immediately |
| 2 | Critical | `crit` | Critical conditions (hardware, data loss risk) |
| 3 | Error | `err` | An operation failed |
| 4 | Warning | `warning` | Something unexpected, still working |
| 5 | Notice | `notice` | Normal but significant |
| 6 | Informational | `info` | Normal operation |
| 7 | Debug | `debug` | Detail for developers |

`journalctl -p err` shows priorities 0 to 3 ("err **or worse**"); `-p warning..err` shows a range. `journalctl` colours `err` and worse red and `warning` and `notice` highlighted. A service's plain stdout lines arrive as `info` unless the program says otherwise, which is why an application's own "ERROR" text may still be priority 6: filter on the text with `-g` in that case.

Syslog messages also carry a **facility** that says what kind of program sent them: `kern`, `user`, `mail`, `daemon`, `auth`, `authpriv`, `cron`, `local0` to `local7`. rsyslog uses facility and priority together to decide which file a message goes to (section 4.6).

### 4.5 journalctl: the query toolkit

`journalctl` with no options prints the whole journal, oldest first, in a pager. Real work means filtering:

| Option | Meaning | Example |
|---|---|---|
| `-u UNIT` | One unit (its own messages and systemd's messages about it); repeat for several | `-u brewbase-orders -u nginx` |
| `-b` / `-b -1` / `-b ID` | Current boot / previous boot / a specific boot | `-b -1` after a crash and reboot |
| `--list-boots` | Boots in the journal, with index, ID, first and last entry | |
| `-p PRIO` | Priority or worse; or a range `warning..err` | `-p err` |
| `--since`, `--until` | Time range: `"2026-11-10 02:00"`, `"yesterday"`, `"today"`, `"-1h"`, `"10 min ago"` | `--since "-2h"` |
| `-f` | Follow new entries live (Ctrl+C to stop) | `-fu brewbase-orders` |
| `-n N` / `-r` | Last N entries / newest first | `-n 50` |
| `-k` | Kernel messages only (implies the current boot unless `-b` says otherwise) | `-k -b -1` |
| `-t ID` | By `SYSLOG_IDENTIFIER` | `-t sshd` |
| `-g PATTERN` | Messages matching a regular expression (case-insensitive if all lower case) | `-g 'failed password'` |
| `FIELD=VALUE` | Any field; different fields are ANDed, the same field twice is ORed, `+` between groups means OR | `_PID=2211`, `_UID=998 _COMM=python3` |
| `-F FIELD` | List the distinct values a field has | `-F _SYSTEMD_UNIT` |
| `-o FORMAT` | `short` (default), `short-iso`, `short-precise`, `cat` (message only), `json`, `json-pretty`, `verbose` (all fields) | `-o json-pretty -n 1` |
| `--utc` | Show times in UTC instead of local time | |
| `-x` | Add explanatory catalogue text to some messages | |
| `-q`, `--no-pager` | No informational lines / no pager, for scripts and pipes | |
| `--disk-usage`, `--vacuum-size=`, `--vacuum-time=`, `--verify` | Maintenance | |
| `--file FILE`, `-D DIR` | Read journal files from another place (a copy from another server, an imported file) | used in the lab |

Filters combine with AND, so `journalctl -b -1 -u brewbase-orders -p warning --since "06:00" --until "07:00"` means "previous boot, this unit, warning or worse, between 06:00 and 07:00". Times are local unless you add `--utc` for output; for input, prefix `TZ=UTC` (or append ` UTC` to the time) when your question is in UTC.

**Counting and summarising** is where small pipes help: `-o cat` prints only messages, ready for `sort | uniq -c | sort -rn` or `wc -l`. `-q` stops `journalctl` adding lines such as `-- Boot ... --` or `-- No entries --` that would be counted.

### 4.6 rsyslog and the files in /var/log

rsyslog reads its configuration from `/etc/rsyslog.conf` and `/etc/rsyslog.d/*.conf`. A **rule** is a selector (`facility.priority`) and an action (usually a file):

```text
auth,authpriv.*                 /var/log/auth.log
*.*;auth,authpriv.none          -/var/log/syslog
kern.*                          -/var/log/kern.log
```

(Ubuntu's `/etc/rsyslog.d/50-default.conf`, in outline: `*` is any, `.none` excludes a facility, a leading `-` means "do not sync after every write".)

The files you will use, by family:

| Content | Ubuntu 24.04 | Rocky 9 |
|---|---|---|
| General system messages | `/var/log/syslog` | `/var/log/messages` |
| Logins, sudo, SSH (authentication) | `/var/log/auth.log` | `/var/log/secure` |
| Kernel | `/var/log/kern.log` | in `/var/log/messages` |
| cron | in `syslog` | `/var/log/cron` |
| Package manager history | `/var/log/apt/history.log`, `/var/log/dpkg.log` | `/var/log/dnf.log` (and `dnf history`) |
| Automatic updates | `/var/log/unattended-upgrades/` | journal of `dnf-automatic` |
| Logins (binary, read with `last`, `lastb`) | `/var/log/wtmp`, `/var/log/btmp` | same |
| Audit (SELinux AVCs etc.) | `/var/log/audit/audit.log` if `auditd` is installed | `/var/log/audit/audit.log` |
| Applications | `/var/log/nginx/`, `/var/log/brewbase/` ... | same |

Most of these files are readable only by root and the `adm` group (Ubuntu) or root (Rocky). Text files are what `grep`, `tail -f`, log shippers and many security tools expect, and rsyslog can also **forward** messages to a central server (`*.* @@logs.example.internal:514`, TCP), which is one way of collecting logs centrally.

### 4.7 The kernel ring buffer: dmesg and journalctl -k

The kernel keeps its messages in a fixed-size in-memory **ring buffer**: when it is full, new messages overwrite the oldest. `dmesg` prints it (`-T` human-readable times, `-l err,warn` by level, `-w` follow). On Ubuntu 24.04 reading it needs `sudo` (`kernel.dmesg_restrict=1`). journald copies every kernel message into the journal, so `journalctl -k` shows the same with proper timestamps, and **`journalctl -k -b -1` shows the previous boot's kernel messages**, which `dmesg` cannot, because the ring buffer starts empty at every boot. Typical findings: disk I/O errors, a filesystem remounted read-only, network link changes and the OOM killer:

```text
Out of memory: Killed process 2211 (python3) total-vm:2389412kB, anon-rss:1702288kB, ...
```

### 4.8 Writing test entries: logger

`logger` sends a message through the syslog door, so it lands in the journal and in rsyslog's files exactly like a real program's message. Use it to test rules, alerts and rotation:

```bash
logger "deploy 1.4.2 started"                       # tag defaults to your user name, priority user.notice
logger -t brewbase-deploy -p user.warning "health check slow: 2.3 s"
journalctl -t brewbase-deploy -n 2
```

`systemd-cat -t TAG COMMAND` does the same for the whole output of a command (`echo hi | systemd-cat -t demo`).

### 4.9 logrotate: keeping text logs under control

Applications that write their own files never shrink them. **logrotate** renames ("rotates") a log file on a schedule or when it is large, starts a new empty one, compresses older copies and deletes the oldest:

```text
orders.log  →  orders.log.1  →  orders.log.2.gz  →  ...  →  orders.log.14.gz (deleted at the next rotation)
```

It runs once a day from **`logrotate.timer`** on both Ubuntu 24.04 and Rocky 9 (older systems used `/etc/cron.daily/logrotate`). Global defaults are in `/etc/logrotate.conf`; each package or application adds a file in **`/etc/logrotate.d/`**. Its memory of when each file was last rotated is the state file `/var/lib/logrotate/status` (Ubuntu) or `/var/lib/logrotate/logrotate.status` (Rocky).

A policy for Brewbase's logs:

```text
/var/log/brewbase/*.log {
    daily
    rotate 14
    compress
    missingok
    notifempty
    copytruncate
    su brewbase brewbase
}
```

| Directive | Meaning |
|---|---|
| `daily` / `weekly` / `monthly` | Schedule (`size 100M` rotates on size instead; `maxsize` rotates early if a file grows past it) |
| `rotate 14` | Keep 14 old files; the 15th is deleted |
| `compress` | gzip old files; `delaycompress` leaves the newest old file (`.1`) uncompressed, for programs still writing to it |
| `missingok`, `notifempty` | No error if the file is missing; skip empty files |
| `create 0640 brewbase brewbase` | After renaming, create a new empty file with this mode and owner |
| `copytruncate` | Instead of renaming, **copy** the file and then **truncate** it to zero in place |
| `postrotate ... endscript` | Commands run after rotation, typically telling the program to reopen its file (`systemctl reload nginx` or `kill -HUP`) |
| `sharedscripts` | Run `postrotate` once for all matching files, not once per file |
| `dateext` | Name old files by date (`orders.log-20261112`) instead of numbers |
| `su USER GROUP` | Rotate as this user, required when the directory is writable by a non-root group or world |

**copytruncate or postrotate reload?** A program that keeps its log file open continues writing to the **renamed** file after a plain rotation (it holds the file, not the name), so the new file stays empty and the old one keeps growing. Two fixes:

- **Rename, then tell the program to reopen** (`create` plus `postrotate` with a reload or SIGHUP). Clean, no lost lines, but the program must support reopening.
- **`copytruncate`**: works with any program, but lines written between the copy and the truncate are lost, and the program must open the file in append mode or it will leave a gap of zero bytes. Fine for the stub, which opens the file for each line.

**Testing a policy:** `sudo logrotate -d /etc/logrotate.d/brewbase` is a dry run that prints what it would do (and syntax errors) without changing anything. `sudo logrotate -f /etc/logrotate.d/brewbase` forces a rotation now, ignoring the schedule; `-v` adds detail. Building it small first helps: rotate once by hand (`mv`, then `gzip`, then reopen) and you will understand every directive.

### 4.10 Centralised logging in outline

One server's logs are useful; a hundred servers' logs on a hundred disks are not. Production systems ship logs to a central store where they can be searched, correlated and kept after a server is destroyed: rsyslog or syslog-ng forwarding, journald's own `systemd-journal-upload`/`systemd-journal-remote` pair, or agents such as Fluent Bit, Vector or Grafana Alloy sending to Loki, Elasticsearch/OpenSearch or a cloud logging service. Structured fields (like the journal's) and consistent formats (JSON lines) make central search far more useful. Course C25 (lesson C25-L09) builds such a pipeline; here, make sure each server keeps its own logs correctly first.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| journald / the journal | systemd's log daemon / its structured binary store | rsyslog / `/var/log/syslog` |
| Volatile / persistent | Journal in `/run` (lost at reboot) / in `/var/log/journal` | Rotated / not rotated |
| Trusted field | `_`-prefixed field filled in by journald (`_PID`, `_SYSTEMD_UNIT`) | Text inside `MESSAGE` |
| Priority | Severity 0 (emerg) to 7 (debug) | Facility |
| Facility | Category of the sender (`auth`, `kern`, `daemon`, `local0`) | Priority |
| rsyslog | Daemon writing classic text files from syslog messages, and forwarding | journald |
| Ring buffer | Kernel's in-memory message buffer, read by `dmesg` | The journal |
| Rotation | Renaming a log and starting a new one, keeping N old copies | Deleting logs |
| `copytruncate` | Copy then empty the file in place | `create` (rename, then new file) |
| Vacuum | Deleting old journal files to a size or age | Log rotation by logrotate |

## 5. Architecture and working principles

The path of one message, end to end. (This lesson has no separate diagram; the table is the picture.)

| Step | Ubuntu 24.04 | Rocky 9 |
|---|---|---|
| 1. A program logs (stdout of a service, `/dev/log`, journal API) or the kernel writes to its ring buffer | same | same |
| 2. journald receives it, adds trusted fields (`_PID`, `_UID`, `_SYSTEMD_UNIT`, `_BOOT_ID`, timestamps) and applies rate limiting (`RateLimitBurst=`) | same | same |
| 3. journald writes it to the journal: `/var/log/journal/` (persistent) or `/run/log/journal/` (volatile) | persistent by default (directory exists) | check: often volatile unless configured |
| 4. rsyslog gets a copy | journald forwards it over a socket; rsyslog's `imuxsock` reads it | rsyslog's `imjournal` reads the journal |
| 5. rsyslog matches `facility.priority` rules and appends to text files | `syslog`, `auth.log`, `kern.log` | `messages`, `secure`, `cron` |
| 6. Housekeeping | journald deletes its oldest files at `SystemMaxUse=`; `logrotate.timer` rotates text files daily | same |
| 7. Optional: forwarding to a central system | rsyslog, journal-upload or an agent (C25) | same |

Applications that write their own files (nginx, the Brewbase stub's `orders.log`) skip steps 2-5 for those lines; only logrotate (step 6) looks after them. That is why a service may have **two** logs: its stdout in the journal and its own file.

**Timestamps and time zones.** journald stores times in UTC with microsecond precision and `journalctl` displays them in the machine's time zone; rsyslog's files use local time in their own format. Both depend on a correct clock: if the server's clock is wrong, every timeline built from its logs is wrong (C02-LAB25 shows the consequences). Comparing logs across servers is much easier when all servers use UTC (`timedatectl set-timezone UTC`).

**Boots.** Each boot has a random 128-bit ID, stored in every entry. `journalctl --list-boots` lists them with an index: `0` the current boot, `-1` the previous one, and so on. After a crash and reboot, `-b -1` is the first place to look; with a volatile journal, it does not exist.

## 6. Real-world engineering examples

**The crash that left no trace.** A RHEL-family database server rebooted unexpectedly overnight. The team found nothing in `journalctl -b -1`: the journal was volatile, and `/var/log/messages` had been filtered to `info` and above by a tuning change, so the kernel's last warnings were missing. They enabled a persistent journal with `SystemMaxUse=1G` on the fleet. When it happened again, `journalctl -k -b -1 -p warning` showed memory errors from the hardware (EDAC messages) minutes before the reboot, and the hardware was replaced.

**Finding the noisy neighbour.** An Ubuntu server's `/var` filled up. `journalctl --disk-usage` reported 4 GB, and `journalctl -F _SYSTEMD_UNIT` plus a count per unit (`journalctl --since today -o json | jq -r ._SYSTEMD_UNIT | sort | uniq -c | sort -rn | head`, using `jq` from C06) showed one service logging the same warning 300 times a second. Fixing the service's configuration stopped the flood; `SystemMaxUse=` was set explicitly so a future flood would rotate away old journal files instead of filling the disk.

**Rotation that did not rotate.** A team added a logrotate policy for an application log. Every morning a new empty file appeared, while yesterday's renamed file kept growing until the disk was full. The application kept its log file open and kept writing to the renamed copy. `lsof +L1` and `ls -l /proc/PID/fd` (C02-L10) showed it. Adding `postrotate` with a `systemctl reload` (the application reopened its log on reload) fixed it; for a second application that could not reopen, they used `copytruncate`.

## 7. Technical demonstration

Run these on **ubu1** unless the heading says otherwise. Your timestamps, PIDs and counts will differ; the structure of the output is what matters.

### 7.1 Journal basics (Ubuntu 24.04)

```bash
journalctl --disk-usage
ls -d /var/log/journal /run/log/journal 2>&1
journalctl --list-boots --no-pager | tail -n 3
sudo journalctl -u ssh -n 3 --no-pager
sudo journalctl -b -p err --no-pager | tail -n 3
```

```text
Archived and active journals take up 48.0M in the file system.
/var/log/journal
ls: cannot access '/run/log/journal': No such file or directory
IDX BOOT ID                          FIRST ENTRY                 LAST ENTRY
 -1 0f3e...                          Wed 2026-11-11 07:58:02 UTC Wed 2026-11-11 22:10:41 UTC
  0 7a9c...                          Thu 2026-11-12 08:01:57 UTC Thu 2026-11-12 15:20:33 UTC
...
```

- The journal is persistent on Ubuntu 24.04: `/var/log/journal` exists and earlier boots are listed. Your number of boots depends on how often you have rebooted ubu1. (Older systemd versions print the boot list without the header line.)
- `-u ssh` shows the SSH daemon's lines, including logins.
- `-b -p err` lists errors of this boot; on a healthy fresh VM there may be a few harmless ones from hardware probing, or none (`-- No entries --`).

### 7.2 Fields, formats and live following (Ubuntu 24.04)

```bash
logger -t l12-demo -p user.warning "brewbase test warning $(date +%s)"
journalctl -t l12-demo -n 1 -o verbose --no-pager | grep -E 'PRIORITY|SYSLOG_IDENTIFIER|_COMM|_UID|_TRANSPORT|MESSAGE'
journalctl -t l12-demo -n 1 -o json-pretty --no-pager | head -n 5
journalctl -F _TRANSPORT
```

```text
    PRIORITY=4
    SYSLOG_IDENTIFIER=l12-demo
    MESSAGE=brewbase test warning 1794496800
    _TRANSPORT=syslog
    _UID=1000
    _COMM=logger
{
        "_TRANSPORT" : "syslog",
        "PRIORITY" : "4",
...
syslog
stdout
journal
kernel
driver
```

`-o verbose` shows every field (one per line; the order of fields on your system may differ from this excerpt); `-o json-pretty` the same as JSON. `-F` lists distinct values of a field (your list and its order may differ). Now follow live: run `journalctl -f -t l12-demo` in one SSH session and `logger -t l12-demo hello` in another; Ctrl+C ends `-f`.

### 7.3 Time ranges, units and the previous boot (Ubuntu 24.04)

```bash
sudo journalctl -u brewbase-orders --since "-1h" --no-pager | tail -n 3
sudo journalctl -u brewbase-orders -b -1 -p warning --no-pager | tail -n 3
sudo journalctl _SYSTEMD_UNIT=brewbase-orders.service _UID=$(id -u brewbase) -o cat -n 2 --no-pager
sudo journalctl -k -b -1 -p warning --no-pager | tail -n 3
```

If you kept `brewbase-orders.service` from C02-LAB11, these show its start-up line, the `kill -9` restart you did there (if it happened in the previous boot, under `-b -1`), and the program's own lines selected by trusted fields. If you have not rebooted since, `-b -1` reports `Specifying boot ID or boot offset has no effect, no persistent journal was found` on a volatile journal, or the entries of your earlier boot on a persistent one.

### 7.4 Making the journal persistent with a limit (Rocky 9, rocky1)

```bash
ls -d /var/log/journal 2>&1; journalctl --list-boots --no-pager | wc -l
sudo mkdir -p /etc/systemd/journald.conf.d
printf '[Journal]\nStorage=persistent\nSystemMaxUse=200M\n' | sudo tee /etc/systemd/journald.conf.d/50-persistent.conf
sudo systemctl restart systemd-journald
sudo journalctl --flush
ls -d /var/log/journal; journalctl --disk-usage
```

After the next reboot, `journalctl --list-boots` shows two boots. On ubu1 the same drop-in mainly adds the explicit limit.

### 7.5 rsyslog's files on both families

```bash
# Ubuntu (ubu1)
logger -p auth.notice -t l12-demo "auth test"
sudo tail -n 1 /var/log/auth.log
# Rocky (rocky1)
logger -p auth.notice -t l12-demo "auth test"
sudo tail -n 1 /var/log/secure
```

```text
2026-11-12T15:31:07.112233+00:00 ubu1 l12-demo: auth test
Nov 12 15:31:09 rocky1 l12-demo[5520]: auth test
```

Ubuntu 24.04's rsyslog writes high-precision ISO timestamps; Rocky's uses the traditional format. Format details depend on each distribution's rsyslog configuration. The same message is also in each journal (`journalctl -t l12-demo`).

### 7.6 Rotate by hand, then with logrotate (Ubuntu 24.04)

```bash
sudo install -d -o root -g root -m 0755 /var/log/l12demo
seq 1 1000 | sudo tee /var/log/l12demo/app.log >/dev/null
# by hand: rename, start a new file, compress the old one
sudo mv /var/log/l12demo/app.log /var/log/l12demo/app.log.1
sudo touch /var/log/l12demo/app.log
sudo gzip /var/log/l12demo/app.log.1
ls /var/log/l12demo
```

```text
app.log  app.log.1.gz
```

Now let logrotate do it:

```bash
seq 1 1000 | sudo tee /var/log/l12demo/app.log >/dev/null
printf '/var/log/l12demo/*.log {\n    weekly\n    rotate 4\n    compress\n    missingok\n    notifempty\n    create 0644 root root\n}\n' \
  | sudo tee /etc/logrotate.d/l12demo >/dev/null
sudo logrotate -d /etc/logrotate.d/l12demo 2>&1 | grep -E 'rotating|renaming|compressing|log does not need'
sudo logrotate -f /etc/logrotate.d/l12demo
ls /var/log/l12demo
```

```text
...
app.log  app.log.1.gz  app.log.2.gz
```

The dry run (`-d`) prints its decisions without touching files; read it before forcing. Exact `-d` wording varies between logrotate versions. The forced run shifted the earlier `app.log.1.gz` to `.2.gz`, rotated the current file to `.1` and compressed it, and created a new empty `app.log`. Clean up: `sudo rm -r /var/log/l12demo /etc/logrotate.d/l12demo`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB12_Answer_Questions_From_The_Logs/README.md`](../labs/LAB12_Answer_Questions_From_The_Logs/README.md). Summary:

- **Objective:** make ubu1's journal persistent with a size limit; import a provided day of synthetic Brewbase events (two boots: failed SSH logins, a crash-looping service, a kernel OOM kill) and answer eight questions using `journalctl` filters only, such as "which unit failed most often in the previous boot?"; then write a logrotate policy for `/var/log/brewbase/*.log` and prove it with a forced rotation.
- **Environment and cost:** ubu1; free; about 45 minutes; needs `sudo`.
- **Validation:** `sudo bash check.sh` checks the journald settings (and that a new entry reaches `/var/log/journal`), compares your eight answers with stored hashes, and checks the policy and the rotated, compressed files.
- **Cleanup:** `sudo bash cleanup.sh`, then `sudo bash check.sh --cleaned`.

**Browser practice:** this lesson's page has an in-browser terminal with sample log files to search, filter and rotate with standard tools (`grep`, `sort`, `uniq`, `logrotate`); `journalctl` itself stays in the local lab.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `journalctl -b -1` says no persistent journal / shows nothing | Volatile journal | `Storage=persistent` drop-in, restart journald, `journalctl --flush` |
| `journalctl` shows only some messages and a hint about groups | Not root and not in `adm`/`systemd-journal` | `sudo`, or add the reader to `systemd-journal` (C02-L06) |
| `--since 02:00` gives unexpected results | Time interpreted in local time zone | `TZ=UTC journalctl ...` or append ` UTC`; check `timedatectl` |
| A count via `wc -l` is off by one or two | Informational lines (`-- Boot ...`, `-- No entries --`) counted | Add `-q` and `-o cat` |
| An application's "ERROR" lines do not appear with `-p err` | They arrived on stdout as `info` | Filter by text (`-g`) or make the app log priorities |
| `/var` full of journal files | No explicit limit, or a log flood | `SystemMaxUse=`, `journalctl --vacuum-size=`; fix the noisy unit |
| `Suppressed N messages from UNIT` | journald rate limiting during a flood | Fix the flood; adjust `RateLimitIntervalSec=`/`RateLimitBurst=` only if justified |
| Logs missing from `/var/log/syslog` but in the journal | rsyslog stopped or rule excludes them | `systemctl status rsyslog`; read `/etc/rsyslog.d/` |
| New log file empty after rotation, old one still growing | Program keeps the old file open | `postrotate` reload/HUP, or `copytruncate` |
| `error: skipping ... because parent directory has insecure permissions` | Log directory writable by a non-root group or others | Fix the directory mode, or add `su USER GROUP` to the policy |
| `logrotate -d` says "log does not need rotating" | Schedule not due yet | That is correct; use `-f` to test |
| `dmesg: read kernel buffer failed: Operation not permitted` | `dmesg_restrict` on Ubuntu | `sudo dmesg`, or `journalctl -k` |

**Security mistakes to avoid:** making log files world-readable (they contain user names, IP addresses, sometimes tokens); giving people `sudo` just to read logs instead of the `systemd-journal` group; logging secrets (passwords, API keys) from applications; deleting logs during an incident ("to free space") before copying the evidence; turning off logging of authentication to reduce noise.

## 10. Best practices

- **Persistent journal with an explicit size limit** on every server, set by a drop-in and managed as code.
- **Log to stdout/stderr in services** and let the journal capture it; give applications a structured format (JSON lines) when you control them.
- **Use the journal's fields** (`-u`, `_PID=`, `-b`, `-p`) before reaching for `grep`; use `-o json` for anything a script will parse.
- **Every application log file has a logrotate policy**, tested with `-d` and once with `-f`, with `rotate`, `compress` and the right reopen strategy.
- **UTC and synchronised clocks** on servers, so timelines across machines line up.
- **Record incident evidence** by exporting the relevant slice: `journalctl -u UNIT --since ... --until ... -o short-iso > incident-BB-2201.log` (or `-o export` for the full journal format).
- **Plan central logging** (C25) before you need it: local logs disappear with the server that crashed or was replaced.

## 11. Knowledge check

1. **(Multiple choice)** With `Storage=auto` in journald.conf, when is the journal persistent?
   a) Always b) Never c) When `/var/log/journal` exists d) When rsyslog is running
2. **(Practical)** Write one command that shows warnings and worse from `brewbase-orders.service` during the previous boot between 06:00 and 07:00, with ISO timestamps.
3. **(Conceptual)** Why can `journalctl _UID=998` be trusted to show messages really sent by UID 998, while a `MESSAGE` that contains "sshd" cannot be trusted to come from sshd?
4. **(Scenario)** After a crash and reboot, `dmesg` shows nothing useful about what happened before. Where do you look, and with which command?
5. **(Practical)** Which files hold authentication messages on Ubuntu and on Rocky, and which journalctl command shows the same SSH messages on each?
6. **(Conceptual)** A colleague edits `/etc/systemd/journald.conf` directly and restarts journald, then complains that an update replaced the file. What should they have done, and which two commands complete the change?
7. **(Scenario)** `journalctl -p err` does not show the stub's line `ERROR order 12 not cached`, although `journalctl -u brewbase-orders` does. Explain and give a command that finds it.
8. **(Conceptual)** Compare `copytruncate` with `create` plus `postrotate` reload. When would you choose each?
9. **(Practical)** You wrote `/etc/logrotate.d/brewbase`. Give the commands to check it without changing anything, then to force a rotation, and say what files you expect afterwards with `rotate 14` and `compress`.
10. **(Calculation)** On a 40 GiB `/var` filesystem with default settings, what is the most disk space the persistent journal will use, and why? (Assume plenty of free space.)

Answers with explanations: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 12. Practical assignment

**Build a "morning report" from the journal.** The ops lead wants one command they can run each morning on ubu1 that prints, for the previous 24 hours:

1. The number of failed SSH password attempts and the top three source IP addresses with counts.
2. Every unit that logged "Failed with result" and how many times.
3. All kernel messages at warning or worse.
4. Whether any OOM kill happened, and which process.
5. The journal's disk usage and the number of boots kept.

Write it as a Bash script `morning-report.sh` that uses `journalctl` filters for selection (fields, `-u`, `-t`, `-p`, `-k`, `--since`) and only `sort`, `uniq`, `wc`, `sed`/`awk` and `head` for counting and formatting. It must accept an optional `--file PATH` argument and pass it to every `journalctl` call, so you can test it against the lab's synthetic journal (with `--since` set to that day). Run it against the lab journal and against ubu1's real journal, and save both outputs.

**Acceptance criteria:**

- Run against `/var/lib/c02-lab12/brewbase-day.journal` with `--since "2026-11-09 00:00" --until "2026-11-11 00:00"` (UTC), the numbers match your lab answers (for example the top IP address and the most-failing unit).
- No `grep` over `/var/log/*` files: selection is done by `journalctl`.
- The script uses `set -euo pipefail`, handles "no entries" without failing, and prints clear section headings.
- `shellcheck morning-report.sh` (install with `sudo apt install shellcheck`) reports no errors.

Hints (open only after a real attempt): [`../exercises/L12_hints.md`](../exercises/L12_hints.md) · Reference solution (open last): [`../exercises/L12_solution.md`](../exercises/L12_solution.md)

## 13. Lesson summary

- Every message ends up in **journald**: services' stdout, syslog (`/dev/log`), the journal API and the kernel. **rsyslog** copies messages to text files; applications may also keep their own files.
- The journal is **structured**: trusted fields such as `_PID`, `_UID`, `_SYSTEMD_UNIT`, `_BOOT_ID` let you filter precisely; `-o json-pretty`/`verbose` show them.
- **Storage**: volatile `/run/log/journal` vs persistent `/var/log/journal`; set `Storage=persistent` and `SystemMaxUse=` in a `journald.conf.d` drop-in, restart journald, `--flush`.
- **journalctl**: `-u`, `-b`/`-b -1`/`--list-boots`, `-p err`, `--since/--until`, `-f`, `-k`, `-t`, `-g`, `FIELD=value`, `-o cat` with `-q` for counting; `--disk-usage`, `--vacuum-*`.
- **Priorities** 0 emerg ... 3 err, 4 warning ... 7 debug; `-p err` means err or worse.
- Text logs: **`syslog`/`auth.log`/`kern.log`** on Ubuntu, **`messages`/`secure`/`cron`** on Rocky; the kernel ring buffer via `dmesg` or `journalctl -k`; test entries with **`logger`**.
- **logrotate** (run daily by `logrotate.timer`): `daily`, `rotate N`, `compress`, `missingok`, `notifempty`, `create` + `postrotate` reload or `copytruncate`, `su`; test with `-d`, prove with `-f`. Centralised logging is C25.

## 14. Further learning

Optional. This lesson is complete without these.

- [systemd documentation (systemd.io and man pages)](https://systemd.io/) (systemd project): the `journalctl`, `journald.conf` and `systemd.journal-fields` man pages list every option and field.
- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the logging pages describe journald and rsyslog on Ubuntu Server.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): "Viewing and managing log files" for RHEL 9 covers rsyslog, journald persistence and logrotate on the Rocky side.
- [Linux Upskill Challenge](https://linuxupskillchallenge.org/) (community): its logging day practises reading `auth.log` on an internet-facing server, where the failed logins are real.
