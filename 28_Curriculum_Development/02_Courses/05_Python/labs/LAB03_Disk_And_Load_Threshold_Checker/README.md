# C05-LAB03 Disk and load threshold checker

> Lesson: [C05-L03 Decisions and loops for checks and thresholds](../../lessons/L03_Decisions_And_Loops_For_Checks_And_Thresholds.md) · Tier: `local` · Cost: free · About 60 minutes · Status: draft (the six faked cases of the solution were run with CPython 3.13 on Windows; the real-value case needs `os.getloadavg`, which Windows lacks, so the full `check.sh` has not yet run on Linux or in CI)

## Objective

Write a checker that reads disk usage for several mount points and the one-minute load average, compares them with warning and critical thresholds and exits with 0, 1 or 2. Success: a provided test harness that fakes values sees the right exit code and message for each of six cases.

## Environment and cost

ubu1 or WSL2 Ubuntu 24.04, Python 3.12+. Free. Work in `~/c05-lab03`.

## Prerequisites

- C05-L03 sections 4.4, 4.9, 4.10 and 7.6.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| CPython | 3.12.3 / 3.13 | `os.getloadavg()` exists on Linux and macOS only |

## What you will build (sketch)

```text
check_host.py [MOUNT ...]            default mount: /
  thresholds: DISK_WARN=80 DISK_CRIT=90 LOAD_WARN=4 LOAD_CRIT=8   (environment, defaults shown)
  fakes:      FAKE_DISK="/=45,/var=93"  FAKE_LOAD="0.7"             (replace the real measurements)

  measure --> judge each value (most severe first, >=) --> worst state wins --> one line + exit code

  OK - disk / 45%, /var 60%; load 0.70                 exit 0
  WARNING - disk /var 85% >= 80%                        exit 1
  CRITICAL - disk / 82% >= 80%; disk /var 91% >= 90%    exit 2
```

## Steps

1. **Set up:** `bash setup.sh`, then run the starter: `python3 ~/c05-lab03/check_host.py`. It prints the real `/` usage and load.
2. **Thresholds:** read the four thresholds with `float(os.environ.get(NAME, default))`.
3. **Mounts:** `mounts = sys.argv[1:] or ["/"]` (a list of the arguments, or `["/"]` if there are none; `or` returns its second operand when the first is falsy).
4. **Fakes:** if `FAKE_DISK` is set, split it on `,` and each item on `=` (`partition`) to get name and percentage, instead of calling `shutil.disk_usage`. If `FAKE_LOAD` is set, use `float(FAKE_LOAD)` instead of `os.getloadavg()[0]`.
5. **Judge:** for each disk, then for the load, test critical before warning, append a message such as `disk /var 93% >= 90%` to a `problems` list and raise `status` with `max`.
6. **Report:** print `OK - ...` (with the values) when there are no problems, otherwise `<STATE> - ` followed by the problems joined with `; `. Finish with `sys.exit(status)`.
7. **Try the cases yourself:** for example `FAKE_DISK="/=95,/var=60" FAKE_LOAD=0.7 python3 check_host.py; echo $?` should print `CRITICAL - disk / 95% >= 90%` and `2`.
8. **Check:** `bash check.sh`.

## Validation

`check.sh` runs your script with `DISK_WARN=80 DISK_CRIT=90 LOAD_WARN=4 LOAD_CRIT=8` and these fakes:

| Case | FAKE_DISK | FAKE_LOAD | Exit | Output starts with | Must mention |
|---|---|---|---|---|---|
| all ok | `/=45,/var=60` | 0.70 | 0 | `OK` | |
| disk warning | `/=45,/var=85` | 0.70 | 1 | `WARNING` | `/var` |
| disk critical | `/=95,/var=60` | 0.70 | 2 | `CRITICAL` | `disk /` |
| load warning | `/=45,/var=60` | 5.50 | 1 | `WARNING` | `load` |
| load critical | `/=45,/var=60` | 9.00 | 2 | `CRITICAL` | `load` |
| warning and critical | `/=82,/var=91` | 1.00 | 2 | `CRITICAL` | `/var` |

Each case must print exactly one line. A final run without fakes must exit 0, 1 or 2 and print a line starting with a state.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `disk critical` case exits 1 | warning tested before critical | reorder the `if`/`elif` |
| `warning and critical` case exits 1 | a later warning overwrote `status = 2` | `status = max(status, 1)` |
| `ValueError: could not convert string to float: ''` | splitting `FAKE_DISK` produced an empty item (trailing comma) | skip empty items, or do not write trailing commas |
| two output lines | printing inside the loop | collect messages in a list, print once at the end |
| `AttributeError: ... getloadavg` | Windows or browser | run on ubu1/WSL2; the faked cases still work everywhere |

## Cleanup

`bash cleanup.sh` removes `~/c05-lab03`; `bash check.sh --cleaned` confirms. Keep `check_host.py`: C05-LAB05 refactors it.

## Stretch goals

- Compare load per CPU (`load1 / os.cpu_count()`) with per-CPU thresholds.
- Exit 3 (`UNKNOWN - ...`) when a mount point does not exist, instead of crashing.
- Add performance data in the plugin format after a `|`: `OK - ... | /=45%;80;90 load1=0.70;4;8`.
