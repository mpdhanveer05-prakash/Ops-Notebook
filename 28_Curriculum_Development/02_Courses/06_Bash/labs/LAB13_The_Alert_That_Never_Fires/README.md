# C06-LAB13 The alert that never fires

> Lesson: [C06-L13 Troubleshooting a log-monitoring pipeline](../../lessons/L13_Troubleshooting_A_Log_Monitoring_Pipeline.md) · Tier: `local-vm` · Cost: free · About 60 minutes · **Broken start** · Status: draft (the full sequence ran locally in Git Bash; there, the tools strip CRs on input, so the CRLF fault could not be reproduced and is verified only by reasoning; not yet run on the course VMs or in CI)

## Objective

`bb-monitor` follows the Brewbase edge log and should log an error (`logger -p user.err -t bb-monitor`) when more than 5% of requests in a minute return 5xx. Error bursts happen; no alert ever fires. Find the five causes, fix them one at a time, and leave a regression sample behind.

## Environment and cost

ubu1 or rocky1 (or the in-browser terminal). Free. Work directory `~/c06-lab13`. `setup.sh` installs `gawk` if it is missing. Use two terminals (or tmux) for the live tests.

## Prerequisites

C06-L13 sections 4 and 7; C06-L07 for strict mode.

## Tools and versions

| Tool | Version written against |
|---|---|
| GNU grep | 3.11 (Ubuntu 24.04), 3.6 (Rocky 9) |
| gawk | 5.2 (Ubuntu 24.04), 5.1 (Rocky 9) |
| coreutils tail, util-linux logger | distribution versions |

## What you start with

```text
~/c06-lab13/
├── monitor.sh                  the broken monitor (read its header comment)
└── samples/edge-sample.log     30 lines for 13:00 (one 503), a stack-trace line,
                                30 CRLF lines from edge-win1 for 13:01 (six 503s), one 13:02 line
```

Log format: TAB-separated `timestamp, host, request, latency_ms, status`. A minute is evaluated when the first line of the next minute arrives. Setting `BB_ALERT_FILE=path` makes the monitor append alerts to that file instead of calling `logger` - the checker uses this.

## Steps

1. `bash setup.sh`, then `bash check.sh` - it must fail. *Why:* you have reproduced the problem.
2. Start it by hand: `cd ~/c06-lab13; : > test.log; BB_ALERT_FILE=alerts.txt bash monitor.sh test.log; echo $?`. Use `bash -x` to see where it stops.
3. Follow the data stage by stage with the sample file (lesson section 7): the grep filter, the awk fields (`NF`), the bytes at the end of the Windows lines (`cat -A`, `od -c`).
4. Test live: monitor in terminal 1, `cat samples/edge-sample.log >> test.log` in terminal 2, then `cat alerts.txt`. Expect `5xx rate 6/30 in minute 2026-11-10T13:01 exceeds 5%`.
5. Do not change the alert function or the log format. Keep `set -euo pipefail`.
6. Create `samples/regression.log`: tab-separated CRLF lines forming one minute with more than 5% errors, followed by one line of the next minute. Your fixed monitor must raise exactly one alert for it.
7. `bash check.sh`.

## Validation

`check.sh` runs your monitor in the background on a fresh log and writes traffic into it in small chunks while it runs: minutes with 2% errors, a 20% burst at 13:01, a 20% burst at 13:03 from the Windows host (CRLF), a minute at exactly 5% (must not alert) and a closing line. It expects exactly two alerts naming 13:01 and 13:03, then zero alerts for a run of normal traffic, then exactly one alert for your regression sample. It also checks that no `\d` remains and that the `logger -p user.err -t bb-monitor` line is still there. It takes about 30 seconds.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Exit status 1 immediately, no output | A command returned 1 under `set -e` | `bash -x`; accept grep's "no match" |
| Nothing passes the grep filter | PCRE syntax in `grep -E` | POSIX classes |
| awk sees lines but counts 0 errors | Wrong column | Count `NF`; set the separator |
| Only the 13:03 burst is missed | CR at the end of Windows lines | Strip `\r` before matching |
| Works with `cat sample \|`, not with `tail -F` | Block buffering between stages | Line-buffer the grep stage |
| A monitor keeps running after a test | Background pipeline | `pkill -f c06-lab13/monitor.sh` (cleanup does this) |

## Cleanup

`bash cleanup.sh` stops any monitor left running and removes `~/c06-lab13`; `bash check.sh --cleaned` confirms.

## Stretch goals

- Run the monitor as a systemd service (C02-L11) with `ExecStart=/usr/local/bin/bb-monitor /var/log/brewbase/edge.log` and find the alerts with `journalctl -t bb-monitor -p err`.
- Make a quiet minute end on time: emit pending results when no line arrived for 70 seconds (hint: `read -t` in Bash, or a second process writing heartbeat lines).
- Turn your regression sample into a bats test (C06-L20).
