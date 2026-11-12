# C02-LAB12 Answer questions from the logs

> Lesson: [C02-L12 Logs with journald, rsyslog and logrotate](../../lessons/L12_Logs_With_Journald_Rsyslog_And_Logrotate.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft

## Objective

1. Make ubu1's journal persistent with an explicit size limit, and prove new entries reach `/var/log/journal`.
2. Using `journalctl` filters only (plus `sort`, `uniq`, `wc` for counting), answer eight questions about a provided day of synthetic Brewbase events: two boots of a server with failed SSH logins, a crash-looping service, a worker that cannot reach its queue and a report killed by the kernel's OOM killer.
3. Write a logrotate policy for `/var/log/brewbase/*.log` and prove it with a forced rotation.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS). Free. Needs `sudo`. About 45 minutes. Setup installs two small packages (`systemd-journal-remote`, used only to import the sample events, and `logrotate` if missing).

## Prerequisites

- C02-L12 read, especially 4.3 (storage), 4.5 (journalctl) and 4.9 (logrotate).
- The course `labs` folder on ubu1 (for example `~/c02-labs`).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | |
| systemd / journalctl | 255 | `-g` needs PCRE2 support, present on Ubuntu 24.04 |
| systemd-journal-remote | from Ubuntu 24.04 | Imports `files/make_events.py` output into a journal file; its network services stay disabled |
| logrotate | 3.21 | Run daily by `logrotate.timer` |
| Python | 3.12 | Generates the sample events |

## What you will work on (sketch)

```text
/etc/systemd/journald.conf.d/50-c02-persistent.conf   Storage=persistent, SystemMaxUse=...
/var/log/journal/                                     ubu1's own persistent journal

/var/lib/c02-lab12/brewbase-day.journal               synthetic server "ubu1-sim", 2 boots:
     boot -1: 2026-11-09   boot 0: 2026-11-10          read it with: sudo journalctl --file <that path> ...

/var/log/brewbase/menu.log, access.log                sample application logs
/etc/logrotate.d/brewbase                             your policy → menu.log.1.gz, access.log.1.gz
```

## Steps

### Step 1: set up

```bash
cd ~/c02-labs/LAB12_Answer_Questions_From_The_Logs
sudo bash setup.sh
```

```text
== tools: systemd-journal-remote (to import the events) and logrotate
...
== the synthetic journal: /var/lib/c02-lab12/brewbase-day.journal
IDX BOOT ID                          FIRST ENTRY                 LAST ENTRY
 -1 a1f3c5e7092b4d6f8a1c3e5f7092b4d6 Mon 2026-11-09 05:58:00 UTC Mon 2026-11-09 22:47:31 UTC
  0 b2e4d6f8103c5e7a9b2d4f6a8103c5e7 Tue 2026-11-10 00:04:00 UTC Tue 2026-11-10 07:55:12 UTC
== sample application logs in /var/log/brewbase
...
setup: ready. Query the journal with: sudo journalctl --file /var/lib/c02-lab12/brewbase-day.journal ...
```

Times appear in your VM's time zone (UTC on a default server install). For convenience:

```bash
J=/var/lib/c02-lab12/brewbase-day.journal
```

### Step 2: make ubu1's own journal persistent with a limit

Create a drop-in in `/etc/systemd/journald.conf.d/` with `Storage=persistent` and a `SystemMaxUse=` you choose (for example `200M`). Restart `systemd-journald`, run `journalctl --flush`, then:

```bash
journalctl --disk-usage
logger -t c02-lab12 "persistence test"
sudo journalctl -D /var/log/journal -t c02-lab12 -n 1 --no-pager
```

**Why:** `-D /var/log/journal` reads only the persistent files, so seeing your entry there proves it will survive a reboot. Reboot later and confirm with `journalctl --list-boots`.

### Step 3: answer the eight questions

Write each answer after the `=` in `answers.txt` (in this lab folder). Use `sudo journalctl --file "$J" ...` with filters; pipe to `sort`, `uniq -c`, `wc -l` only for counting. Remember `-q` and `-o cat` when you count, and that `-b 0` means the newest boot **in the file** and `-b -1` the one before. All times in the questions are UTC (prefix `TZ=UTC` or use `--utc`).

| # | Question | Answer format |
|---|---|---|
| q1 | Which unit failed most often (systemd's "Failed with result" lines) in the **previous** boot? | unit name |
| q2 | How many boots does the file contain? | number |
| q3 | How many failed SSH password attempts were logged between 02:00 and 03:00 UTC on 2026-11-10? | number |
| q4 | Which IP address made the most failed SSH password attempts in the whole file? | IP address |
| q5 | The kernel's OOM killer killed a process in the previous boot. What was its PID? | number |
| q6 | What was that process doing? Find its first message by filtering on its `_PID`, and give the report name it was building. | one word |
| q7 | At what time (UTC) did `brewbase-orders.service` first fail in the previous boot? | HH:MM |
| q8 | How many entries of priority **err or worse** are there in the previous boot? | number |

Useful starting points (not the full answers):

```bash
sudo journalctl --file "$J" --list-boots
sudo journalctl --file "$J" -b -1 -q -o cat -g 'Failed with result'
sudo TZ=UTC journalctl --file "$J" -q -t sshd --since "2026-11-10 02:00" --until "2026-11-10 03:00"
sudo journalctl --file "$J" -b -1 -q _TRANSPORT=kernel -p warning
sudo journalctl --file "$J" -q -o json-pretty -n 1
```

(With `--file`, use the `_TRANSPORT=kernel` field rather than `-k`, because `-k` means "this machine's current boot".)

### Step 4: rotate a log by hand once

```bash
sudo ls -l /var/log/brewbase/
```

Before writing a policy, do one rotation of `menu.log` by hand as in lesson section 7.6 (`mv` to `.1`, new empty file with the right owner and mode, `gzip`), and look at the result. Then undo it: `sudo gunzip /var/log/brewbase/menu.log.1.gz && sudo mv /var/log/brewbase/menu.log.1 /var/log/brewbase/menu.log`.

### Step 5: write and prove the logrotate policy

Write `/etc/logrotate.d/brewbase` for `/var/log/brewbase/*.log`: rotate daily, keep 14, compress, tolerate missing and empty files, and choose how the application's open file is handled (the orders stub opens its file for every line, so `copytruncate` is acceptable; explain your choice in a comment). The directory belongs to `brewbase`, so add `su brewbase brewbase`.

```bash
sudo logrotate -d /etc/logrotate.d/brewbase
sudo logrotate -f /etc/logrotate.d/brewbase
sudo ls -l /var/log/brewbase/
sudo zcat /var/log/brewbase/menu.log.1.gz | head -n 2
```

**Expected:** `menu.log.1.gz` and `access.log.1.gz` (and `orders.log.1.gz` if the C02-LAB11 service is running), new `menu.log` and `access.log`, and the first line of the compressed file is the lab's marker line.

### Step 6: check

```bash
sudo bash check.sh
```

```text
PASS the synthetic journal holds 2 boots
PASS journald Storage=persistent
PASS journald SystemMaxUse=200M
PASS /var/log/journal exists
PASS a new test entry reached the persistent journal in /var/log/journal
PASS q1 is correct
...
PASS q8 is correct
PASS /etc/logrotate.d/brewbase exists
PASS it covers /var/log/brewbase/*.log
PASS it keeps a fixed number of old logs (rotate N)
PASS it compresses old logs
PASS logrotate -d accepts the policy
PASS /var/log/brewbase/menu.log.1.gz is a valid compressed rotation of menu.log
PASS menu.log exists again for new writes
PASS /var/log/brewbase/access.log.1.gz is a valid compressed rotation of access.log
PASS access.log exists again for new writes
All checks passed.
```

## Validation

`check.sh` reads the effective journald settings from `journald.conf` and its drop-ins, writes a test entry with `logger` and looks for it in `/var/log/journal`, compares SHA-256 hashes of your normalised answers with stored hashes (so the check does not give the answers away; unit names may be written with or without `.service`, times as HH:MM or HH:MM:SS), runs `logrotate -d` on your policy and tests the rotated files with `gzip -t`. `solution.sh` finds every answer with `journalctl` commands; read it after you finish.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `setup.sh` fails at the import step | `systemd-journal-remote` not installed or not found | `sudo apt install systemd-journal-remote`; it lives in `/usr/lib/systemd/` |
| `journalctl --file ... -b -1` shows nothing | Typo in the path, or you used `-b` without a number (current boot of ubu1, not in the file) | Use `-b -1` / `-b 0` and check `--list-boots` |
| q3 is off | Local time zone, or boundary times | `TZ=UTC`; the window is 02:00:00 to 03:00:00 |
| A count is one too high | `-- No entries --` or boot separator lines | Add `-q` and `-o cat` |
| `-g` reports `Compiled without pattern matching support` | journalctl without PCRE2 | Pipe to `grep` instead |
| q persistence test fails | journald not restarted, or no flush | `sudo systemctl restart systemd-journald && sudo journalctl --flush` |
| `logrotate -d` warns about insecure permissions | Policy missing `su`, or directory mode changed | `su brewbase brewbase`; directory `750` |
| No `.1.gz` after `-f` | `delaycompress` in the policy (leaves `.1` uncompressed) | Remove `delaycompress` for this lab, or force twice |

## Cleanup

```bash
sudo bash cleanup.sh
sudo bash check.sh --cleaned
```

Cleanup removes the synthetic journal, your logrotate policy, the journald drop-in, the sample logs and the packages it installed. `/var/log/journal` stays if it existed before setup (it does on a default Ubuntu 24.04), so ubu1 keeps its persistent journal.

## Stretch goals

1. Export the previous boot of the synthetic journal to JSON (`-o json`) and count entries per `_SYSTEMD_UNIT` with `jq` (C06).
2. Add `MaxRetentionSec=2week` to your journald drop-in and run `journalctl --vacuum-time=1d --file "$J"`. What happens to a single-file journal?
3. Change your policy to `create 0640 brewbase brewbase` with a `postrotate` that runs `systemctl reload brewbase-orders` (it will fail: the stub has no `ExecReload=`). Read the error from `logrotate -f -v`, then explain why `copytruncate` was the practical choice.
4. On rocky1, find which file holds the SSH failed logins and repeat q4 on rocky1's real journal and on `/var/log/secure`.
