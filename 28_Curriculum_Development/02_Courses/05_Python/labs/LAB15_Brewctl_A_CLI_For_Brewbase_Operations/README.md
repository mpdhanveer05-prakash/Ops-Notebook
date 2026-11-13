# C05-LAB15 brewctl, a CLI for Brewbase operations

> Lesson: [C05-L15 Command-line tools with argparse and Typer](../../lessons/L15_Command_Line_Tools_With_Argparse_And_Typer.md) · Tier: `local` · Cost: free · About 150 minutes · Status: draft

## Objective

Build `brewctl` with the subcommands `orders list`, `orders cancel`, `health` and `logs report`, reusing the earlier client, log parser and threshold modules. Success: `brewctl --help` documents every command, `--output json` is valid JSON that `jq` accepts, and the provided contract script (38 checks) verifies exit codes 0, 1, 2 and 3, stdout versus stderr, `--dry-run`, `--quiet`, IDs from stdin and configuration precedence.

## Environment and cost

Any machine with Python 3.12 or newer, Bash and `curl`: Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. Free. No account, no secrets: a small mock of the Brewbase orders-api (standard library only, listens on 127.0.0.1) replaces the real service. Internet access is needed once, for `pip install` in `setup.sh`.

## Prerequisites

C05-L15 read; C05-L12 and C05-L13 (the HTTP client); `python3 -m venv` available (`sudo apt install python3-venv` on Ubuntu if `ensurepip` is missing).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| requests | 2.34.2 | the client; installed as a dependency of the project |
| Typer | 0.29.1 | stretch goal (installed by `setup.sh` through the `typer` extra) |
| hatchling | 1.33.0 | build backend used by `pip install -e .` |

## What you will build (sketch)

```text
~/c05-lab15/
  mock_orders_api.py      mock orders-api on 127.0.0.1:3100 (five orders, two per page)
  contract.sh             the contract test: runs brewctl and checks exit codes and streams
  brewctl/
    pyproject.toml   data/access.log
    src/brewctl/
      client.py logparse.py thresholds.py     given (earlier lessons; client gains probe())
      core.py                                 YOU: Config, resolve(), emit(), cmd_* functions
      cli.py                                  YOU: argparse parser and main(argv) -> int
      cli_typer.py                            STRETCH: the same interface with Typer
```

## Steps

### Step 1: set up and look around

```bash
cd ~/c05-labs/LAB15_Brewctl_A_CLI_For_Brewbase_Operations    # wherever you keep the lab folder
bash setup.sh
cd ~/c05-lab15/brewctl
source .venv/bin/activate                                    # Git Bash on Windows: source .venv/Scripts/activate
python -m brewctl.cli --help; echo "exit $?"
```

```text
brewctl: not implemented yet
exit 2
```

Read `client.py` (`OrdersClient.list_orders`, `cancel`, `probe`, `ApiError`), `logparse.summarise` and `thresholds.classify`. The contract script is your specification: open `~/c05-lab15/contract.sh` and read the list of `expect` lines. Each one names a behaviour and an exit code.

### Step 2: start the mock API

In a second terminal (or in the background):

```bash
python ~/c05-lab15/mock_orders_api.py 3100 &
echo $! > ~/c05-lab15/mock.pid
export BREWCTL_API=http://127.0.0.1:3100 BREWCTL_TOKEN=lab-token
curl -s "$BREWCTL_API/orders?page=1" -H "Authorization: Bearer x"
```

```text
{"items": [{"id": 101, "status": "PENDING", "item": "flat white"}, {"id": 102, "status": "PENDING", "item": "espresso"}], "next_page": 2}
```

The contract script starts its own copies of the mock on other ports, so this one is only for your manual experiments.

### Step 3: write `core.py`

Create `src/brewctl/core.py` with, in this order (the lesson sections 4.5 to 4.7 describe each piece):

1. Exit-code constants `EXIT_OK, EXIT_FAIL, EXIT_USAGE, EXIT_API = 0, 1, 2, 3`, a `UsageError` exception and a frozen `Config` dataclass (`api`, `output`, `timeout`, `quiet`, `token`).
2. `resolve(flags, env=None) -> Config`: flags (when not `None`), then `BREWCTL_API`, `BREWCTL_OUTPUT`, `BREWCTL_TIMEOUT`, then the TOML file (`flags["config"]`, `BREWCTL_CONFIG` or `~/.config/brewctl/config.toml`, read with `tomllib`), then defaults. The token comes from `BREWCTL_TOKEN` only. Reject an output other than `table` or `json` with `UsageError`.
3. `emit(data, cfg)`: nothing if `cfg.quiet`; `json.dumps(data, indent=2)` for JSON; an aligned table for a list of dicts; `key: value` lines for a dict.
4. `cmd_list`, `cmd_cancel`, `cmd_health`, `cmd_report`, each taking the `Config` and returning an exit code. Rules: errors to stderr with a `brewctl: ` prefix; `cmd_cancel` supports `--dry-run`, refuses without `--yes` when stdin is not a terminal, accepts `-` to read IDs from stdin, and returns 0 / 1 / 3 for all / some / none succeeded; `cmd_health` probes `/healthz` and `/readyz` and returns 1 if either is not 200, 3 if the API is unreachable.

Stuck? The finished file is in `files/solution/src/brewctl/core.py`. Try to write each function yourself first and compare afterwards.

### Step 4: write `cli.py`

Replace the stub with a `build_parser()` and `main(argv=None) -> int`:

```python
p = argparse.ArgumentParser(prog="brewctl", description="Brewbase operations tool.")
p.add_argument("--version", action="version", version=f"brewctl {__version__}")
p.add_argument("--api"); p.add_argument("--output", choices=["table", "json"])
p.add_argument("--timeout", type=float); p.add_argument("--config", type=Path)
p.add_argument("--quiet", "-q", action="store_true")
sub = p.add_subparsers(dest="command", required=True, metavar="COMMAND")
# orders -> list [--status], cancel ID... [--dry-run] [--yes]; health; logs -> report FILE [--warn] [--crit]
```

Note that none of the global options has a default: `resolve()` applies them. `main` builds the flag dictionary, calls `resolve`, dispatches, and turns `UsageError` into exit code 2.

### Step 5: try it by hand

```bash
python -m brewctl.cli orders list
python -m brewctl.cli --output json orders list --status PENDING | python -m json.tool | head -5
python -m brewctl.cli orders cancel 101 102 --dry-run; echo "exit $?"
python -m brewctl.cli orders cancel 103 105 --yes; echo "exit $?"
python -m brewctl.cli logs report data/access.log; echo "exit $?"
```

Expected after the last two (the mock keeps state until restarted):

```text
ID   RESULT
103  failed: order 103 can no longer be cancelled
105  cancelled
exit 1
requests: 200
errors_5xx: 2
error_rate_pct: 1.0
malformed: 1
top_paths: [('/healthz', 44), ('/orders', 43), ('/readyz', 41)]
status: WARN
exit 0
```

If `jq` is installed, `python -m brewctl.cli --output json orders list | jq '.[].id'` should print five numbers.

### Step 6: run the contract

```bash
bash ~/c05-labs/LAB15_Brewctl_A_CLI_For_Brewbase_Operations/check.sh   # or run contract.sh directly, see below
BREWCTL_CMD="python -m brewctl.cli" bash ~/c05-lab15/contract.sh data/access.log
```

Each line starts with `PASS` or `FAIL` and names the behaviour. Fix the failures one at a time; a `FAIL ... exit 0, wanted 2` means you accepted input you should have rejected.

### Step 7 (stretch): the same CLI with Typer

Create `src/brewctl/cli_typer.py` that calls the same `core` functions (the lesson shows the structure: `Typer` objects for `orders` and `logs`, an `@app.callback()` for the global options that stores the `Config` in `ctx.obj`, and a helper that turns `UsageError` into `typer.Exit(2)`). Run the contract against it:

```bash
BREWCTL_CMD="python -m brewctl.cli_typer" bash ~/c05-lab15/contract.sh data/access.log
```

`check.sh` runs both front ends when `cli_typer.py` exists. Compare the number of lines in the two files and the `--help` output.

## Validation

```bash
bash check.sh
```

`check.sh` verifies that `brewctl --help` mentions `orders`, `health` and `logs`, runs the 38 contract checks against `brewctl.cli`, and, if `cli_typer.py` exists, runs the contract against it too. It prints one `PASS` or `FAIL` line per area and the failing contract lines, and exits non-zero on any failure. Start the mock yourself only for manual experiments; the contract script manages its own.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ModuleNotFoundError: No module named 'brewctl'` | venv not activated or package not installed | `source .venv/bin/activate`; `pip install -e .` in `~/c05-lab15/brewctl` |
| `FAIL ... exit 0, wanted 2` for a missing token | You used `os.environ.get("BREWCTL_TOKEN", "")` and sent an empty token | Treat a missing or empty token as `UsageError` before creating the client |
| Config file or environment ignored | Options have argparse defaults | Use `default=None` and apply defaults in `resolve()` |
| Contract hangs or says `Address already in use` | An old mock server is still running on 3110 to 3112 | `pkill -f mock_orders_api` (Git Bash: close the old terminal), or set `CONTRACT_PORT=3200` |
| JSON checks fail although output looks right | A message is printed to stdout in JSON mode | Send messages to stderr |
| `cancel` waits for input in the contract | The prompt runs when stdin is not a terminal | Check `stdin.isatty()` first and refuse with exit 2 |
| Typer: `No such option: --yes` | Option declared on the callback instead of the command | Put `--yes` and `--dry-run` on `orders cancel` itself |

## Cleanup

```bash
bash cleanup.sh        # stops the mock started in step 2 (via mock.pid) and removes ~/c05-lab15
bash check.sh --cleaned
```

## Stretch goals

- Add `--output csv` and decide how the contract should test it.
- Add shell completion for the Typer version (`brewctl --install-completion`) and note what `argparse` would need (the third-party `argcomplete`).
- Make `orders list` accept `--limit` and show how pagination should stop early.
