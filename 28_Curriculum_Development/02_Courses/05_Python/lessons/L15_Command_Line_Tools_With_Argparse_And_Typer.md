---
id: C05-L15
course: C05
module: C05-M5
title: Command-line tools with argparse and Typer
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L13]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "argparse (standard library)", "Typer 0.29.1 (Click-style API)", "requests 2.34.2", "Bash (Git Bash on Windows) and curl for the contract script"]
diagrams: []
labs: [C05-LAB15]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Command-line tools with argparse and Typer

## 1. Lesson introduction

By now you have scripts that read logs, call the Brewbase orders API and check thresholds. They work, for you, on your laptop, because you remember that the second positional argument is the log file and that you must edit the line `API = "http://localhost:3000"` before running against staging. Then a colleague needs the script at 03:00 during an incident. They run it with no arguments, get a traceback and read the source to find out what it wants. Worse, they discover that it cancels orders without asking, prints a friendly sentence that no other program can parse, and exits with code 0 even when the API is down, so the monitoring job that calls it reports green.

A **command-line interface** (CLI) is the contract between your code and everyone who runs it: humans at a terminal, shell scripts, cron jobs, CI pipelines and monitoring agents. Treating the CLI as a designed interface, with documented options, predictable output and meaningful exit codes, turns a script into a tool other people can trust.

In this lesson you build `brewctl`, the Brewbase operations tool that the rest of the course keeps using. It has subcommands (`orders list`, `orders cancel`, `health`, `logs report`), validated options, a human table and a JSON output, safe handling of destructive actions (`--dry-run`, confirmation), one place where configuration is resolved (flags, then environment, then a file, then defaults) and exit codes that CI and monitoring can act on. You write it first with `argparse` from the standard library, then rebuild the same interface with **Typer**, a popular third-party library, and compare the two.

**The problem this lesson solves:** scripts that only their author can run safely, whose output other programs cannot consume and whose failures are invisible to automation.

## 2. Prerequisites

- Functions, modules and exceptions (C05-L05 and C05-L08), `subprocess` (C05-L09), JSON (C05-L10).
- The `requests`-based orders client and pagination (C05-L12, C05-L13). The lab gives you ready `client.py`, `logparse.py` and `thresholds.py`, so you can start even if your own versions differ.
- A terminal, Python 3.12 or newer and a virtual environment (`python3 -m venv .venv`); environments are covered in depth in C05-L17.

**Self-check:**
1. What does `sys.argv` contain when you run `python3 tool.py logs report access.log`?
2. What is the difference between writing to `sys.stdout` and to `sys.stderr`, and what does `command > file` redirect?
3. What does an exit status of 0 mean to the shell, and how do you read it after a command (`$?` in Bash)?

## 3. Learning objectives

After this lesson you will be able to:

1. **Build** a CLI with subcommands, options, help text and validation using `argparse`.
2. **Rebuild** the same CLI with Typer (Click-based) and compare the two approaches.
3. **Apply** configuration precedence (flags over environment over file over defaults) consistently.
4. **Produce** both human-readable and machine-readable (JSON) output and correct exit codes.

## 4. Conceptual explanation

### 4.1 Anatomy of a command line

When you type `brewctl --output json orders cancel 101 102 --dry-run`, the shell splits the line into words and starts the program with that list as its **arguments**. Python exposes them as `sys.argv`; `argv[0]` is the program name. The vocabulary:

- **Positional argument:** identified by its position: `101 102` above.
- **Option (flag):** starts with `-` or `--` and may take a value: `--output json`. An option that takes no value, such as `--dry-run`, is a **switch** (a boolean).
- **Subcommand:** a word that selects a sub-tool, as in `git commit` or `kubectl get`. `brewctl` has two levels: `orders`, then `cancel`.
- **Global option:** an option that goes before the subcommand and applies to all of them (`--output`, `--api`).

Two conventions to follow because every operator already expects them: short options are one dash and one letter (`-q`), long options two dashes and a word (`--quiet`); and `--help` always works while `--version` prints the version and exits.

### 4.2 The three streams and the exit code

A process has three standard streams: **stdin** (input), **stdout** (normal output) and **stderr** (diagnostics). The rule that makes CLIs composable:

> **Results go to stdout. Messages about the run (errors, warnings, progress) go to stderr.**

Why it matters: `brewctl --output json orders list | jq '.[].id'` must receive only JSON. If a warning sentence lands on stdout, `jq` fails. And when stdout is redirected to a file, error messages should still reach the human on the terminal.

When a process ends it returns an integer **exit code** to its parent. `0` means success; anything else means failure. The exact numbers are your contract. `brewctl` documents:

| Code | Meaning | Example |
|---|---|---|
| 0 | Success | `health` with both endpoints healthy |
| 1 | The check ran and found a problem, or partial failure | `logs report` at CRIT; one of two cancels failed |
| 2 | Bad input: the user's mistake | unknown option, missing token, non-numeric ID |
| 3 | The outside world failed | API unreachable, or every API call returned an error |

`2` is also what `argparse` uses for usage errors, so we use it for every kind of bad input. Separating 1 ("the answer is no") from 3 ("we could not get an answer") is the most valuable distinction for monitoring: an alert for "the error rate is critical" and an alert for "the check itself could not run" need different responses. Shells reserve codes above 125 (126 not executable, 127 not found, 128+N killed by signal N), so stay within 0 to 125.

### 4.3 argparse: the standard library parser

`argparse` turns `sys.argv` into an object with attributes, validates it, builds `--help` for you and, on bad input, prints a usage message and exits with code 2. The pieces:

```python
import argparse
from pathlib import Path

p = argparse.ArgumentParser(prog="brewctl", description="Brewbase operations tool.")
p.add_argument("--output", choices=["table", "json"], default="table")   # a closed set of values
p.add_argument("--quiet", "-q", action="store_true")                     # switch: False unless given
sub = p.add_subparsers(dest="command", required=True)                    # subcommands
sub.add_parser("health", help="check the API")
logs = sub.add_parser("logs", help="log reports")
logs.add_argument("file", type=Path)                                     # positional; type= converts
args = p.parse_args(["--output", "json", "logs", "access.log"])
print(args.output, args.command, args.file)
```

```text
json logs access.log
```

Key `add_argument` parameters:

| Parameter | Effect |
|---|---|
| `type=int`, `type=Path` or any callable | Converts the text; a `ValueError` becomes a usage error (exit 2) |
| `choices=[...]` | Rejects anything else and lists the choices in `--help` |
| `default=...` | Value when the option is absent. Use `None` when you must know *whether the user gave it* (section 4.5) |
| `action="store_true"` | A switch that is `True` when present |
| `nargs="+"`, `"*"`, `"?"` | One or more, zero or more, optional |
| `required=True` | For options and for subparsers |
| `help=...` | One line in `--help`; write it for the operator, not for yourself |
| `metavar=...` | The name shown in usage text (`ID` instead of `IDS`) |

Nested subcommands such as `orders cancel` are subparsers inside a subparser; `dest="command"` and `dest="action"` record which was chosen.

A design tip used throughout the lab: keep the parser in a function `build_parser()` and the entry point as `main(argv=None) -> int` that **returns** the exit code. The last lines of the file are `if __name__ == "__main__": sys.exit(main())`. Returning instead of calling `sys.exit` deep inside makes the program testable, as you saw in C05-L16.

### 4.4 Click and Typer: declare the interface with functions and type hints

`argparse` is verbose: you describe each option, then separately read it from `args`. **Click** is a widely used third-party library that attaches options to a function with decorators. **Typer**, written by the author of FastAPI, goes further: it reads the **type hints** of an ordinary function and builds the CLI from them.

```python
import typer
from pathlib import Path
from typing import Annotated

app = typer.Typer(help="Brewbase operations tool.")

@app.command()
def report(
    file: Annotated[Path, typer.Argument(help="NGINX access log")],
    warn: Annotated[float, typer.Option(help="WARN at this 5xx rate in percent")] = 1.0,
    quiet: bool = False,
) -> None:
    """Summarise an NGINX access log."""
    ...

if __name__ == "__main__":
    app()
```

Reading it: a parameter **without a default** is a required positional argument (`file`); a parameter **with a default** becomes an option named after it (`--warn`, `--quiet`); a `bool` becomes a switch; the **type hint** is the validation (`float` rejects `abc`; an `Enum` becomes a list of choices); the function **docstring** becomes the command's help. Subcommand groups are separate `Typer` objects attached with `app.add_typer(orders_app, name="orders")`, and a function marked `@app.callback()` holds the global options.

What you get free: a formatted `--help`, shell completion (`--install-completion`, `--show-completion`), prompts, and `raise typer.Exit(code)` to leave with an exit code.

What it costs: dependencies and some "magic". Recorded on 2026-11-13, Typer 0.29.1 declares `pydantic`, `rich`, `shellingham` and `annotated-doc` as dependencies (plus `colorama` on Windows) and requires Python 3.10 or newer. Typer used to depend on the separate Click package; this release carries its own copy of the Click code and no longer lists `click`. That matters when you distribute a tool to many machines (C05-L18) and when you read older tutorials that say "Typer is a thin layer over Click". Section 5 compares the two approaches.

**What changed:** older tutorials write Typer parameters as `name: str = typer.Option("default", help="...")`. That style still works, but current Typer documentation recommends `Annotated[str, typer.Option(help="...")] = "default"`, which keeps the real default visible in the signature. The lab uses `Annotated`.

### 4.5 One configuration object and precedence

`brewctl` needs a few settings: the API URL, the output format and a timeout. They can come from four places, and when two disagree the rule must be fixed and documented. The convention used by `git`, `kubectl`, `aws` and most tools, from highest priority to lowest:

1. **Command-line flags**, for this one run.
2. **Environment variables** (`BREWCTL_API`), usually set for a shell, a container or a pipeline job.
3. **A config file** (`~/.config/brewctl/config.toml`), personal long-lived settings.
4. **Built-in defaults** in the code.

The order follows *specificity*: the closer a setting is to a single invocation, the more deliberate it is. A pipeline that sets `BREWCTL_API=https://staging.example.test` must still be overridable by `--api` when someone tests by hand.

Two implementation rules avoid the commonest bug, a default that silently beats the file:

- Give options **no argparse default** (`default=None`) and apply the defaults yourself afterwards. If `--api` had `default="http://127.0.0.1:3000"` you could not tell "the user typed the default" from "the user typed nothing", and the environment and the file would never win.
- Resolve once, in **one function that returns one immutable object** (a `@dataclass(frozen=True)`), and pass that object around. If every command calls `os.environ.get` itself, two commands will eventually disagree about precedence.

The **token** is the exception: `BREWCTL_TOKEN` is read from the environment only and deliberately has no flag. Command-line arguments are visible to other users in the process list, in shell history and in CI logs; an environment variable is much harder to leak (still not perfect: proper secret management is covered in the security courses).

### 4.6 Output for people and for programs

The same data serves two audiences. A person wants an aligned table. A program wants a stable, parseable format. `brewctl` offers both through one global option, `--output table|json`, with `table` as the default:

```text
ID   STATUS     ITEM
101  PENDING    flat white
102  PENDING    espresso
```

```json
[
  {"id": 101, "status": "PENDING", "item": "flat white"},
  {"id": 102, "status": "PENDING", "item": "espresso"}
]
```

Rules that keep the JSON useful:

- **Never mix formats.** In JSON mode stdout contains one valid JSON document and nothing else, so `| jq` and `json.load` work.
- **Keys are an API.** Once someone's script reads `error_rate_pct`, renaming it breaks them. Add keys freely; rename or remove them only with a version bump (C05-L18).
- **Human tables can change** freely; tell people not to parse them.

**Quiet mode.** `--quiet` (`-q`) prints nothing on success: the exit code is the answer. This is what a cron job wants: `brewctl -q health || page-someone`. Errors still go to stderr in quiet mode, because failure should never be silent.

**Colour only on a terminal.** Colour helps people and wrecks logs, because the escape sequences (`\033[31m`) end up as garbage in files and in CI output. Colour a message only if `sys.stdout.isatty()` is true and the environment variable `NO_COLOR` is not set (a widespread convention honoured by many tools). `isatty()` is `True` when the stream is a terminal and `False` when it is redirected to a file or a pipe:

```python
def paint(text: str, status: str) -> str:
    if sys.stdout.isatty() and "NO_COLOR" not in os.environ and status in COLOURS:
        return f"\033[{COLOURS[status]}m{text}\033[0m"
    return text
```

### 4.7 Reading stdin, and doing dangerous things safely

Unix tools compose through pipes, so a CLI that takes a list should be able to read it from stdin. By convention a lone `-` as an argument means "read from standard input". That lets an operator write:

```bash
brewctl --output json orders list --status PENDING | jq -r '.[].id' | brewctl orders cancel - --dry-run
```

`brewctl orders cancel` can **destroy** something, so it gets three safeguards. They apply to any CLI that changes state:

1. **`--dry-run`:** show exactly what would happen and change nothing. Operators run it first, and it is what you ask for in a code review of an automation script. It must be a real code path that skips only the final side effect, not a separate branch that can drift from the real one.
2. **Confirmation:** when a human is at a terminal and did not pass `--yes`, ask `[y/N]` (capital N is the default: pressing Enter means no). If stdin is **not** a terminal, you cannot ask, and silently proceeding would be dangerous, so refuse with exit code 2 and tell the user to pass `--yes` or `--dry-run`. This also covers `-` (IDs piped in), where stdin was already consumed.
3. **Per-item results and an honest exit code:** try every ID, report each outcome, and exit 0 if all succeeded, 1 if some failed (partial failure) and 3 if all failed. A tool that stops at the first failure leaves the work half done; one that hides failures behind exit 0 lies to the pipeline.

The mock API in the lab makes this concrete. Order 103 is already `SHIPPED`, so cancelling it returns HTTP 409:

```text
ID   RESULT
103  failed: order 103 can no longer be cancelled
105  cancelled
```

and the exit code is 1.

## 5. Architecture and working principles

The structure of `brewctl` follows one idea: **keep the CLI layer thin**. The code is split into three layers, so the same logic can be driven by `argparse`, by Typer, by tests, or later by a web hook:

| Layer | File | Responsibility | Knows about argparse/Typer? |
|---|---|---|---|
| Parsing | `cli.py` (argparse) or `cli_typer.py` (Typer) | Declare options, validate syntax, call the right function, turn the result into the process exit code | Yes |
| Commands | `core.py` | `cmd_list`, `cmd_cancel`, `cmd_health`, `cmd_report`; configuration resolution; output; return an exit code | No |
| Libraries | `client.py`, `logparse.py`, `thresholds.py` | HTTP client, log parsing, classification (your earlier lessons) | No |

What happens when you run `brewctl --output json orders cancel 101 103 --yes`:

1. **Parse.** `argparse` (or Typer) splits the arguments, converts types and checks choices. Anything invalid stops here with exit 2.
2. **Resolve configuration.** `resolve(flags)` merges flags, environment, file and defaults into one frozen `Config`. Invalid values (`BREWCTL_OUTPUT=xml`) raise `UsageError`.
3. **Run the command.** `cmd_cancel(cfg, ["101", "103"], dry_run=False, yes=True)` builds the client from `cfg`, converts the IDs to integers and calls the API for each one.
4. **Emit.** Results are written with `emit(data, cfg)` as JSON or table; errors go to stderr through `err()`.
5. **Exit.** The command returns 0, 1 or 3; `UsageError` is caught by `main`, printed and mapped to 2; `sys.exit(main())` hands the number to the shell.

The exceptions-to-exit-codes mapping lives in one place. The commands raise `UsageError` for the user's mistakes and return codes for outcomes; they never call `sys.exit` themselves.

**argparse versus Typer.** Both are good tools; the choice depends on what you ship.

| Aspect | argparse | Typer |
|---|---|---|
| Installation | Standard library: nothing to install, nothing to audit | Third-party package with its own dependencies |
| Declaring options | Explicit `add_argument` calls; more lines | Function signature and type hints; fewer lines |
| Validation | `type=` callables and `choices`; error text is plain | Type hints (including `Enum`, `Path`); formatted error panels |
| Help output | Plain text, fully under your control with `epilog` and formatters | Formatted help with panels; very readable, less controllable |
| Shell completion | Not built in (add-on `argcomplete`) | `--install-completion` built in |
| Subcommand trees | `add_subparsers` nested by hand | Several `Typer` objects with `add_typer` |
| Startup time | Imports almost nothing extra | Imports more modules; on the recording machine `python -c "import argparse"` took about 0.40 s and `python -c "import typer"` about 0.63 s (absolute numbers vary, the gap is the point) |
| Best for | Small tools you copy to servers, install on minimal images, or must keep dependency-free | Larger tools with many commands where a nice interface matters and installing dependencies is easy |

A reasonable rule for DevOps tooling: start with `argparse` if the tool must run on bare servers or in tiny container images, and with Typer when you maintain a growing, installed tool with many subcommands. Because `brewctl` keeps the logic in `core.py`, switching later costs an afternoon, not a rewrite. The lab proves this: **one contract script passes against both front ends**.

## 6. Real-world engineering examples

- **The monitoring check that never failed.** A team wrapped a database check in a script that printed `ERROR: connection refused` and then ended normally, so the exit code was 0. The monitoring agent only looks at exit codes, so the dashboard stayed green during a 40-minute outage. After a review the script followed a documented contract (0 healthy, 1 unhealthy, 3 unable to check). This is an illustrative scenario, but a very common failure: output that humans read does not count for machines.
- **The cleanup run with no dry run.** A script deleted snapshots older than 30 days. A change to the date parsing made every snapshot "old". Because the tool had `--dry-run`, the pipeline's first stage printed "would delete 412 of 412 snapshots" and a reviewer stopped the release. Without it the damage would have been done before anyone looked.
- **Piping between tools.** A release engineer composes `brewctl --output json orders list --status PENDING | jq ...` in a pipeline step. The JSON-only stdout and stable keys are why this works for months without maintenance.
- **One config for laptop and CI.** The developer's `~/.config/brewctl/config.toml` holds the staging URL; the CI job sets `BREWCTL_API` for its environment and passes `--output json`. Neither edits code, and the precedence rule tells both exactly what wins.

## 7. Technical demonstration

The commands below were run on Windows 11 with Git Bash and CPython 3.13.17 against the lab's mock API (`python mock_orders_api.py` listening on 127.0.0.1:3100), with the lab's `solution` files in place. On Ubuntu 24.04 the output is the same. Set the environment first (Bash):

```bash
export BREWCTL_TOKEN=lab-token BREWCTL_API=http://127.0.0.1:3100
```

### 7.1 Help is generated from your declarations

```bash
python -m brewctl.cli --help
```

```text
usage: brewctl [-h] [--version] [--api API] [--output {table,json}]
               [--timeout TIMEOUT] [--config CONFIG] [--quiet]
               COMMAND ...

Brewbase operations tool.

positional arguments:
  COMMAND
    orders              list or cancel orders
    health              check /healthz and /readyz of the API
    logs                log reports

options:
  -h, --help            show this help message and exit
  --version             show program's version number and exit
  --api API             orders-api base URL (default http://127.0.0.1:3000)
  --output {table,json}
                        result format (default table)
  --timeout TIMEOUT     per-request timeout in seconds (default 5)
  --config CONFIG       TOML config file (default
                        ~/.config/brewctl/config.toml)
  --quiet, -q           print nothing on success; use the exit code

Settings precedence: flags, then BREWCTL_API/BREWCTL_OUTPUT/BREWCTL_TIMEOUT,
then the config file, then defaults. The API token is read from BREWCTL_TOKEN
only.
```

Each `help=` string you wrote appears here. Documentation that is generated cannot drift from the code, which is the first reason to let the library build `--help`.

### 7.2 Listing, dry run and the real thing

```bash
python -m brewctl.cli orders list
python -m brewctl.cli orders cancel 101 102 --dry-run; echo "exit $?"
python -m brewctl.cli orders cancel 103 105 --yes; echo "exit $?"
```

```text
ID   STATUS     ITEM
101  PENDING    flat white
102  PENDING    espresso
103  SHIPPED    beans 1kg
104  CONFIRMED  latte
105  PENDING    cold brew
ID   RESULT
101  would cancel
102  would cancel
exit 0
ID   RESULT
103  failed: order 103 can no longer be cancelled
105  cancelled
exit 1
```

The list is five orders although the mock serves two per page: `OrdersClient.list_orders` follows `next_page`, the same pagination you wrote in C05-L13.

### 7.3 Three kinds of failure, three exit codes

```bash
python -m brewctl.cli --api http://127.0.0.1:9 --timeout 1 orders list; echo "exit $?"
python -m brewctl.cli orders cancel abc --yes; echo "exit $?"
python -m brewctl.cli frob; echo "exit $?"
```

```text
brewctl: cannot reach http://127.0.0.1:9: ConnectTimeout
exit 3
brewctl: order IDs must be integers, got ['abc']
exit 2
usage: brewctl [-h] [--version] [--api API] [--output {table,json}]
               [--timeout TIMEOUT] [--config CONFIG] [--quiet]
               COMMAND ...
brewctl: error: argument COMMAND: invalid choice: 'frob' (choose from 'orders', 'health', 'logs')
exit 2
```

The first message names the exception class (`ConnectTimeout`) but not the full `requests` text, which contains internals and sometimes URLs with credentials. The exact class depends on the platform: on a machine where nothing listens on a local port the connection is refused at once and you see `ConnectionError` instead.

### 7.4 Health and the log report

```bash
python -m brewctl.cli health; echo "exit $?"
python -m brewctl.cli logs report data/access.log; echo "exit $?"
```

```text
CHECK     HTTP  RESULT
/healthz  200   ok
/readyz   200   ok
exit 0
requests: 200
errors_5xx: 2
error_rate_pct: 1.0
malformed: 1
top_paths: [('/healthz', 44), ('/orders', 43), ('/readyz', 41)]
status: WARN
exit 0
```

The sample log has 200 parsed requests, of which 2 are 5xx: 2/200 = 1.0 percent, exactly the default warn threshold, and `classify` treats the boundary as inclusive, so the status is WARN. WARN exits 0 because the check ran and the system is degraded but not critical; only CRIT exits 1.

### 7.5 The same interface in Typer

```bash
python -m brewctl.cli_typer --version
python -m brewctl.cli_typer orders cancel abc --yes; echo "exit $?"
python -m brewctl.cli_typer --output xml health; echo "exit $?"
```

```text
brewctl 0.4.0
brewctl: order IDs must be integers, got ['abc']
exit 2
Usage: python -m brewctl.cli_typer [OPTIONS] COMMAND [ARGS]...
Try 'python -m brewctl.cli_typer --help' for help.
+- Error ---------------------------------------------------------------------+
| Invalid value for '--output': Value error, 'xml' is not one of 'table',     |
| 'json'.                                                                     |
+-----------------------------------------------------------------------------+
exit 2
```

The second message comes from `core.py`, identical for both front ends; the third is Typer's own validation of the `Output` enum. Both end in exit code 2 (Typer's panel uses box-drawing characters on most Linux terminals).

## 8. Hands-on lab

The full lab is in [`../labs/LAB15_Brewctl_A_CLI_For_Brewbase_Operations/README.md`](../labs/LAB15_Brewctl_A_CLI_For_Brewbase_Operations/README.md). Summary:

- **Starting state:** `setup.sh` creates `~/c05-lab15/brewctl` with the earlier modules (`client.py`, `logparse.py`, `thresholds.py`), an empty `cli.py`, a virtual environment, a standard-library **mock orders-api** (`mock_orders_api.py`, five orders, two per page, order 103 already shipped) and the **contract script** `contract.sh`.
- **Your task:** write `core.py` (configuration, output, the four commands) and `cli.py` (argparse parser and `main(argv)`), so that `brewctl --help` documents every command, `--output json` is valid JSON that `jq` accepts, and the contract script passes. Stretch: rebuild the front end with Typer in `cli_typer.py` and run the same contract against it.
- **Validation:** `bash check.sh` runs the 38 contract checks (exit codes 0, 1, 2 and 3, stdout versus stderr, `--dry-run`, `--quiet`, stdin IDs, precedence of flag over environment over file) against your CLI, and against `cli_typer.py` if it exists.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The config file or environment variable is ignored | The option has an argparse `default=`, so "not given" cannot be detected | `default=None` on the option, apply defaults after merging |
| `| jq` says "parse error" | A message was printed to stdout in JSON mode | Send every non-result message to `sys.stderr` |
| Monitoring never alerts although the tool "fails" | The tool prints an error but returns 0 | `return` a non-zero code (or `sys.exit(code)` at the top level only) |
| Tool exits 0 after a traceback was caught and printed | `except Exception: print(...)` swallowed the failure | Catch specific exceptions and map each to an exit code |
| `error: the following arguments are required: ID` | `nargs="+"` argument missing | Expected: exit 2 is correct; document an example in `--help` |
| `brewctl orders cancel 1 --output json` fails with `unrecognized arguments` | `--output` is a global option; it belongs before the subcommand | `brewctl --output json orders cancel 1` |
| `EOFError` traceback on a prompt | `input()` with stdin closed (cron, CI) | Check `stdin.isatty()` first; catch `EOFError`; offer `--yes` |
| Colour codes (`[31m`) in the log file | Colour not conditioned on a terminal | `sys.stdout.isatty()` and `NO_COLOR` check |
| Typer: `Missing argument` for a param you meant as an option | A parameter without a default is positional | Give it a default (`None`) or use `typer.Option` |
| Typer prints a long boxed traceback instead of a clean error | An exception that is not a usage error escaped the command | Catch it and `raise typer.Exit(code)` (the lab's `_run` does this for `UsageError`) |
| `brewctl: command not found` after `pip install -e .` | The venv is not activated, or the entry point is not declared yet | `source .venv/bin/activate`; `[project.scripts]` is covered in C05-L18; until then use `python -m brewctl.cli` |

**Debugging a CLI:** call `main([...])` from a Python shell with an explicit argument list; print `build_parser().parse_args([...])` to see how arguments were interpreted; run `echo $?` immediately after the command (any other command resets it); compare stdout and stderr by redirecting one: `brewctl ... 2>/dev/null` shows only results, `1>/dev/null` shows only messages.

**Security notes:** never accept the API token as a flag (visible in `ps` and shell history) and never print it in error messages, `--verbose` output or tracebacks. A tool that deletes things must default to the safe behaviour: refuse when it cannot ask, and offer `--dry-run`.

## 10. Best practices

- **Design the contract first:** write down the commands, options, exit codes and JSON keys before the code. Put exit codes in the module docstring and in `--help`.
- **Results on stdout, messages on stderr;** one document per invocation in JSON mode.
- **Exit codes mean something** and distinguish "the check said no" (1) from "bad input" (2) and "could not check" (3).
- **Resolve configuration once** into one immutable object; precedence is flags, environment, file, defaults; secrets only from the environment (or a secret store), never flags.
- **Destructive commands:** `--dry-run`, confirmation on a terminal, refusal without a terminal, per-item results.
- **Keep the CLI layer thin:** parsing in the front end, logic in plain functions that return values and raise exceptions. Then tests (C05-L16), argparse and Typer all share one core.
- **No colour or prompts when not on a terminal;** honour `NO_COLOR`.
- **Test the contract,** not only the functions: a script that runs the real command and checks codes and streams (the lab's `contract.sh`) catches interface regressions.
- **Treat flags and JSON keys as a public API:** add, deprecate, then remove with a version bump.

## 11. Knowledge check

1. **(Multiple choice)** A cron job runs `brewctl -q health`. Which exit code tells the job that the health endpoint answered but the readiness check failed? a) 0 b) 1 c) 2 d) 3
2. **(Conceptual)** Why does `brewctl` give `--api` no argparse `default`, and where does the default come from instead?
3. **(Scenario)** `BREWCTL_API` is set in the shell to the staging URL, the config file points at production, and the operator types `brewctl --api http://127.0.0.1:3100 health`. Which URL is used, and which would be used without the flag? State the rule.
4. **(Output interpretation)** `brewctl --output json orders list | jq '.[0].id'` prints `parse error: Invalid numeric literal at line 1, column 10`. What is the most likely cause and what is the fix?
5. **(Practical)** Write the argparse code for `brewctl orders cancel ID [ID ...] --dry-run --yes`, where the IDs are integers.
6. **(Scenario)** `brewctl orders cancel 7 8 9 --yes` succeeds for 7, gets HTTP 409 for 8 and HTTP 500 for 9. Which exit code should the tool return, and what should it print?
7. **(Conceptual)** A colleague wants to add `--token` because "typing `export` is annoying". Give two concrete reasons to refuse.
8. **(Practical)** Convert this to Typer: an argparse option `--timeout` of type `float` with default `5.0`, and a switch `--quiet`. Show the function signature.
9. **(Decision)** You must ship a monitoring helper to 300 minimal servers where installing packages is policy-restricted. argparse or Typer, and why?
10. **(Scenario)** `brewctl orders cancel - ` is run in a CI job with IDs piped in and no `--yes` or `--dry-run`. What happens, and why?

Answers with explanations: [`../exercises/L15_answers.md`](../exercises/L15_answers.md)

## 12. Practical assignment

**Add a `logs errors` command to brewctl.** Extend your finished `brewctl` with `brewctl logs errors FILE [--limit N]`, which lists the 5xx requests found in an NGINX access log.

**Acceptance criteria:**

- `brewctl --help` and `brewctl logs --help` mention the new command; `brewctl logs errors --help` documents `FILE` and `--limit`.
- `FILE` may be `-` to read the log from stdin.
- Output is a table by default and a JSON list with `--output json` (keys `time`, `status`, `path`); in JSON mode an empty result is `[]` and stdout is nothing but JSON.
- Exit code: 1 if the log contains any 5xx request (even when `--limit` hides some), 0 if none, 2 for a missing file or a `--limit` below 1.
- `--limit` defaults to 20 and shows at most that many rows, oldest first.
- The logic is a function in `core.py` that returns an exit code and does not call `sys.exit`; the parser only calls it.
- Extend `contract.sh` (or write a second script) with checks for at least four of the cases above, and run it for `brewctl.cli`.

Hints (open only after a real attempt): [`../exercises/L15_hints.md`](../exercises/L15_hints.md) · Reference solution (open last): [`../exercises/L15_solution.md`](../exercises/L15_solution.md)

## 13. Lesson summary

- A CLI is a **contract** with humans, scripts and monitoring: options, output and exit codes must be designed and documented.
- **Results to stdout, messages to stderr;** exit 0 success, 1 check failed or partial failure, 2 bad input, 3 the outside world failed.
- **argparse** (standard library) builds parsers from `add_argument`, subparsers and `type=`/`choices`; keep `main(argv)` returning the exit code.
- **Typer** builds the same interface from function signatures and type hints, with generated help and shell completion, at the cost of extra dependencies.
- **Precedence:** flags, then environment, then config file, then defaults, resolved once into one frozen config object; secrets only from the environment.
- **`--output table|json`, `--quiet`,** and colour only on a terminal (`isatty()` and `NO_COLOR`).
- **Destructive actions** get `--dry-run`, a confirmation on a terminal, a refusal when no terminal is present, and honest per-item results.
- A **thin CLI over a plain core** lets the same logic serve argparse, Typer and tests; a **contract script** proves the interface.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 10.3 "Command Line Arguments" introduces `argparse`; the standard library reference documents every parameter.
- [jq Manual](https://jqlang.org/manual/) (jq project): the reference for the JSON slicing used when you pipe `--output json` into other tools.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Command-line Environment" and "Shell Tools" lectures cover streams, pipes, signals and exit codes.
