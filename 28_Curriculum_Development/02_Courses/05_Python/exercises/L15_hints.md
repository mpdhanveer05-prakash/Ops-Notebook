# C05-L15 Command-line tools with argparse and Typer: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where the pieces go</summary>

Three small changes: a `cmd_errors(cfg, file, limit)` function in `core.py` that returns an exit code, a new `errors` subparser under the existing `logs` subparser in `cli.py` (next to `report`), and one more branch in `main` that calls it. Do not touch `client.py`.
</details>

<details>
<summary>Hint 2: finding the 5xx requests</summary>

`logparse.parse_line(line)` returns a dict with an integer `status`, or `None` for malformed lines. Keep the records where `rec is not None and rec["status"] >= 500`. The dict also has `time` and `path`, the keys you need for the output rows.
</details>

<details>
<summary>Hint 3: FILE or stdin</summary>

Declare `FILE` as a plain string (not `type=Path`), because `-` is not a path. If it equals `"-"`, use `sys.stdin.read().splitlines()`; otherwise build a `Path`, raise `UsageError` when it is not a file and read it with `read_text(encoding="utf-8", errors="replace")`.
</details>

<details>
<summary>Hint 4: the exit code and --limit</summary>

Collect all matches first, then slice for display: `found[:limit]`. Return 1 if `found` is non-empty (not `shown`), so a small `--limit` never hides a failure from the exit code. Validate `limit < 1` before reading the file and raise `UsageError("--limit must be at least 1")`.
</details>

<details>
<summary>Hint 5: empty results in JSON mode</summary>

`emit([], cfg)` prints `[]` in JSON mode, but in table mode `render_table([])` prints `(none)`. Decide deliberately: the reference solution prints nothing in table mode when there are no errors, and `[]` in JSON mode, so that stdout is always valid for its mode.
</details>

<details>
<summary>Hint 6: testing it with the contract script</summary>

Add a helper that writes a tiny log to the temporary directory (`$tmp`) with `printf` and call `expect "logs errors finds 5xx" 1 logs errors "$log"`. For the stdin case use a pipe: `printf '...' | $cmd logs errors -` and read `$?` yourself, as the stdin case for `cancel` does in `contract.sh`.
</details>
