# C06-LAB08 A safe release-switch script

> Lesson: [C06-L08 Here-docs, traps, locks and safe automation patterns](../../lessons/L08_Here_Docs_Traps_Locks_And_Safe_Automation_Patterns.md) · Tier: `local-vm` · Cost: free · About 90 minutes · Status: draft (scripts pass `bash -n` and ShellCheck; the test server and the download-with-retries function were run on the author's Windows workstation, but the full harness needs `flock` and symbolic links and has not yet run on Linux or in CI)

## Objective

Write `switch-release.sh` for the release layout from C02-LAB05 (`releases/VERSION/` plus a `current` symlink): download a release archive from a local test server with retries, unpack it into a temporary directory, generate `config.env` from a here-doc, switch `current` atomically, and clean up on any failure. Success: the harness kills it mid-run, runs two copies at once and makes the download fail twice, and the layout always points at either the old or the new complete release, with no temporary files left.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS). Free. The lab uses `~/c06-lab08/srv/brewbase-web` (set with `BB_WEB_ROOT`) instead of the real `/srv/brewbase-web`, so no `sudo` is needed. The test server listens only on `127.0.0.1` (port 18088 for you, 18089 for the harness).

## Prerequisites

- C06-L08 (all of section 4), C06-L07 (`die`, strict mode), C02-L05 (the layout).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 | |
| util-linux `flock`, `logger` | 2.39 | |
| coreutils `mktemp`, `mv -T`, `timeout` | 9.4 | |
| curl | 8.5 | |
| Python 3 | 3.12 | runs `release_server.py` (standard library only) |
| ShellCheck | 0.9.0 | |

## The specification

`switch-release.sh [--dry-run] [-v|--verbose] VERSION`

| Setting (environment) | Default |
|---|---|
| `BB_WEB_ROOT` | `/srv/brewbase-web` |
| `BB_RELEASE_URL` | `http://127.0.0.1:18088` (archive name `brewbase-web-VERSION.tar.gz`) |
| `BB_RETRIES` / `BB_BACKOFF` / `BB_TIMEOUT` | 4 attempts / 1 s first delay, doubling, plus jitter / 20 s per attempt |

1. `VERSION` must look like `1.4.2`; otherwise exit 2. `BB_WEB_ROOT/releases` must exist.
2. Hold a non-blocking `flock` on `BB_WEB_ROOT/.switch.lock` for the whole run; if another run holds it, exit **3** with a message containing "another".
3. If `current` already points to `releases/VERSION` and that release is complete (`index.html` exists), say so and exit 0 without downloading.
4. `--dry-run`: print what would happen, change nothing, exit 0.
5. Create a temporary directory with `mktemp -d` **inside** `BB_WEB_ROOT` (its name must start with `.`), and remove it on every exit path with a trap (normal end, failure, Ctrl+C, `kill`).
6. Download with `curl --fail`, a per-attempt time limit, retries and exponential backoff with jitter. Unpack, require `index.html`, write `config.env` with a here-doc containing at least the line `BB_VERSION=VERSION`, then `mv` the complete release to `releases/VERSION`.
7. Switch atomically: `ln -s releases/VERSION` under a temporary name, then `mv -T` over `current`.
8. Log the switch with `logger -t switch-release` when `logger` exists. Exit 0 on success, 1 on failure (with `current` unchanged), 130/143 when interrupted.
9. ShellCheck clean.

## What you will build (sketch)

```text
~/c06-lab08/
├── dist/                         brewbase-web-1.0.0/1.1.0/1.2.0.tar.gz (served by release_server.py)
├── release_server.py             python3 release_server.py DIR PORT [--fail-first N] [--delay S] [--log FILE]
├── switch-release.sh             YOUR script
└── srv/brewbase-web/
    ├── .switch.lock              flock target
    ├── .switch-tmp.XXXXXX/       only while a run is active
    ├── releases/1.0.0/           index.html, static/, config.env
    └── current -> releases/1.0.0
```

## Steps

1. **Prepare:** `bash setup.sh`. In a second terminal start the server: `python3 ~/c06-lab08/release_server.py ~/c06-lab08/dist 18088 --log ~/c06-lab08/server.log`. Check: `curl -s http://127.0.0.1:18088/` prints `release server ready`.
2. **Skeleton:** header with the exit-code table, strict mode, constants from the environment, `say`/`die`, argument parsing (`--dry-run`, `-v`, VERSION) and validation.
3. **Lock** (lesson 4.5) and the "already current" check (4.8). Test the lock by running two copies, the first with `BB_RELEASE_URL` pointing at a server started with `--delay 5`.
4. **Temporary directory and traps** (4.3, 4.4). Test: add a temporary `sleep 5`, press Ctrl+C, and check that no `.switch-tmp.*` remains (`ls -A ~/c06-lab08/srv/brewbase-web`).
5. **Download with retries** (4.7). Restart the server with `--fail-first 2` and watch three attempts in `server.log`.
6. **Unpack, check, generate `config.env`** with a here-doc (4.1), move the release into `releases/`.
7. **Atomic switch** (4.6) and `logger` (4.9). Then: `BB_WEB_ROOT=~/c06-lab08/srv/brewbase-web ~/c06-lab08/switch-release.sh -v 1.1.0` and `readlink ~/c06-lab08/srv/brewbase-web/current`.
8. **Check:** stop your server (Ctrl+C) or leave it running (the harness uses port 18089) and run `bash check.sh`.

## Validation

`check.sh` builds a fresh layout per case and starts its own test server:

| Case | What the harness does | Required |
|---|---|---|
| 1 | server answers 503 twice | exit 0, `current -> releases/1.1.0`, exactly 3 downloads, `config.env` has `BB_VERSION=1.1.0` |
| 2 | slow server; a second copy starts 1 s after the first | first exit 0, second exit 3 mentioning "another" |
| 3 | slow server; the script is sent SIGTERM during the download | non-zero exit, `current` still `releases/1.0.0`, no `releases/1.2.0`, next run gets the lock |
| 4 | version 9.9.9 does not exist | non-zero exit, `current` unchanged |
| 5 | same version as `current` | exit 0, no download |
| 6 | `--dry-run 1.2.0` | exit 0, nothing changed |
| 7 | `not-a-version` | exit 2 |

After cases 1-4 it also checks that `current` resolves to a release containing `index.html` and that no dot-files except `.switch.lock` remain. ShellCheck must be clean. Test another script with `LAB08_SCRIPT=/path bash check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Case 1 counts 1 or 2 downloads | No retry, or giving up early | Loop up to `BB_RETRIES`, `curl --fail` |
| Case 2: both exit 0 | No lock, or `flock` without `--nonblock` (second waits) | `flock --nonblock 9 \|\| die 3 ...` |
| Case 3: `.switch-tmp.*` left | Trap not set, or set after `mktemp`... and an early exit | Set traps immediately before `mktemp`; cleanup tolerates empty `tmp` |
| Case 3 takes 4 s | Bash runs the TERM trap after `curl` returns | Expected; `--max-time` keeps it bounded |
| `mv: cannot overwrite directory` at the switch | `mv` without `-T` moved the link *into* `current/` | `mv -T` |
| `current -> /home/.../releases/1.1.0` | Absolute link target | Use the relative `releases/VERSION` so the layout can move |
| `Address already in use` | Port taken by an old server | `pkill -f release_server.py` |

## Cleanup

```bash
bash cleanup.sh          # stops servers started from ~/c06-lab08 and removes the folder
bash check.sh --cleaned
```

## Stretch goals

- Add `--rollback` that switches `current` to the previous release atomically.
- Keep only the newest three releases (reuse C06-L07's `prune-archives.sh` ideas, never deleting the current one).
- Point it at the real `/srv/brewbase-web` on ubu1 and serve it with NGINX (C04-L19 builds that setup); run `ab` or a `curl` loop during a switch and confirm no request fails.
