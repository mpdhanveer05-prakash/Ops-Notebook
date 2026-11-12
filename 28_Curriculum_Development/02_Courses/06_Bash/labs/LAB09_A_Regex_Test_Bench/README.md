# C06-LAB09 A regex test bench

> Lesson: [C06-L09 Regular expressions from first principles](../../lessons/L09_Regular_Expressions_From_First_Principles.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft (scripts run locally in Bash 5 with a throwaway HOME; not yet run on the course VMs or in CI)

## Objective

Write one extended regular expression (ERE) for each of eight Brewbase log fields and a Bash test bench that proves every pattern accepts its should-match samples and rejects its should-not-match samples.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS) or rocky1 (Rocky Linux 9), or the lesson's in-browser terminal. Free. Everything happens in `~/c06-lab09`.

## Prerequisites

C06-L09 sections 4 and 7 (especially 7.8 and 7.9).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 (Ubuntu 24.04), 5.1 (Rocky 9) | `[[ =~ ]]` uses the system ERE engine |
| ShellCheck | 0.9.0 (Ubuntu archive), EPEL on Rocky | Installed by `setup.sh` if missing |

## What you will build

```text
~/c06-lab09/
├── patterns.conf          NAME=REGEX, one line per field (you write the regexes)
├── bench.sh               your test bench
└── samples/
    ├── timestamp.match    timestamp.nomatch
    ├── ipv4.match         ipv4.nomatch
    ├── request.match      request.nomatch      ("METHOD /path")
    ├── status.match       status.nomatch
    ├── latency.match      latency.nomatch      ("51ms")
    ├── order.match        order.nomatch        ("BB-938274")
    ├── level.match        level.nomatch        (INFO, WARN, ERROR)
    └── email.match        email.nomatch
```

Each sample file holds one complete field value per line, so every pattern must be anchored with `^` and `$`.

## Steps

1. **Prepare.** `bash setup.sh`. Expected: the ShellCheck version and a line count per sample file. *Why:* you get identical samples to everyone else.
2. **Read the samples.** `cd ~/c06-lab09; head samples/*.nomatch`. *Why:* the near misses tell you which rules matter - for example `2026-13-10T08:00:00.121Z` means the month must be 01-12, and `256.1.1.1` means each IPv4 part must be 0-255.
3. **Write the easy patterns first:** `level`, `status`, `order`, `latency`. Test one by hand: `[[ 503 =~ ^[1-5][0-9]{2}$ ]] && echo yes`.
4. **Write `bench.sh`** following lesson section 7.9, extended to read `patterns.conf`:
   - accept an optional argument, the patterns file (default `patterns.conf`); the samples folder is next to that file;
   - skip comment and blank lines; split each entry at the *first* `=` (`${entry%%=*}` and `${entry#*=}`);
   - print `OK name`, `MISSED name: sample` or `WRONGLY name: sample`;
   - exit 0 when everything is right, 1 when anything is wrong, 2 when the file cannot be read.
5. **Iterate** with `bash bench.sh` until every line says OK. Then do `timestamp`, `request`, `ipv4` and `email`.
6. **Check:** `bash check.sh` (from the lab folder).

## Validation

`check.sh` reads your `patterns.conf` with its own code (it does not trust your bench), tests each pattern against the provided samples plus 26 hidden ones of the same kind, checks that patterns are anchored, runs your `bench.sh` (must exit 0), runs it on a copy of your file with a deliberately loose status pattern (must exit 1), and runs ShellCheck on `bench.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Every sample of a field is MISSED | Regex quoted on the right of `=~`, or a PCRE token such as `\d` | Use `[[ $s =~ $re ]]` unquoted; use `[0-9]` |
| `ipv4` accepts `256.1.1.1` | `[0-9]{1,3}` checks shape only | Alternatives per part: `25[0-5]\|2[0-4][0-9]\|1[0-9]{2}\|[1-9]?[0-9]` |
| `request` accepts `GET /api/menu HTTP/1.1` | `.*` after the path | `/[^ ]*$` - no spaces after the path |
| A pattern with `=` in it is cut short | Split on the last `=` | Use `${entry%%=*}` for the name and `${entry#*=}` for the regex |
| Hidden samples fail but provided ones pass | Pattern fitted to the samples, not the rule | Re-read the rule; write your own extra near misses |

## Cleanup

`bash cleanup.sh` removes `~/c06-lab09`; `bash check.sh --cleaned` confirms it.

## Stretch goals

- Add a `--verbose` flag that prints which part of each matched sample the regex covered (`BASH_REMATCH[0]`).
- Run the same patterns through `grep -E -x -f` and confirm both engines agree.
- Add an IPv6 field and discover why a validating regex for it is impractical.
