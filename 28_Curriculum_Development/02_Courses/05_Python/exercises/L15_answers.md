# C05-L15 Command-line tools with argparse and Typer: knowledge check answers

1. **b) 1.** The check ran and found a problem: the process could reach the API (so not 3) and the input was fine (so not 2), but `/readyz` did not answer 200. 0 would tell the cron job that everything is healthy; 2 means the user made a mistake; 3 means the API was unreachable or every call failed. The distinction between 1 and 3 lets monitoring tell "degraded" from "cannot check".

2. **No argparse default, so "not given" can be detected.** With `default=None` the parser reports `None` when the user did not type `--api`. `resolve()` then falls back to the environment variable `BREWCTL_API`, then the config file, then the built-in `DEFAULTS["api"]`. If argparse supplied a default, the value `"http://127.0.0.1:3000"` would always look like something the user typed, and it would beat the environment and the file, so precedence would silently break.

3. **The flag wins: `http://127.0.0.1:3100`.** Rule: flags, then environment, then config file, then defaults. Without the flag, the environment variable wins, so the staging URL from `BREWCTL_API` is used; the production URL in the file is only a fallback when neither flag nor variable is set. (This is also why a stale environment variable in a shell can surprise you: it beats the file you just edited.)

4. **A non-JSON line reached stdout.** `jq` sees text before or inside the JSON, for example a warning printed with `print()`. Column 10 of line 1 is consistent with a line like `Warning: ...`. Fix: send every message that is not the result to `sys.stderr` (`print(..., file=sys.stderr)`), and make JSON mode emit exactly one document. Check with `brewctl ... 2>/dev/null | python -m json.tool`.

5. **argparse for `orders cancel`.**

   ```python
   oc = osub.add_parser("cancel", help="cancel orders by ID")
   oc.add_argument("ids", nargs="+", type=int, metavar="ID")
   oc.add_argument("--dry-run", action="store_true", help="show what would be cancelled")
   oc.add_argument("--yes", "-y", action="store_true", help="do not ask for confirmation")
   ```

   `nargs="+"` requires at least one ID, `type=int` rejects non-numeric text with exit 2, and the argparse attribute for `--dry-run` is `args.dry_run` (dashes become underscores). (The lab keeps IDs as strings so that a lone `-` can mean "read from stdin" and converts them in `parse_ids`; with `type=int` the `-` form is not possible.)

6. **Exit code 1 (partial failure), with per-item output.** One order was cancelled, two failed, so not everything failed (not 3) and not everything succeeded (not 0). Print one result line per ID, for example `7 cancelled`, `8 failed: order 8 can no longer be cancelled`, `9 failed: cancel 9 returned 500`, so the operator knows exactly which orders still need attention. Stopping at the first failure would leave 9 unprocessed; hiding the failures behind exit 0 would mislead the pipeline.

7. **Two reasons (any two of these).** (a) Command-line arguments are visible to other users through the process list and are saved in shell history; (b) CI systems often echo commands into logs, so the token ends up in build output; (c) tokens given as flags tend to be pasted into wiki pages and tickets; (d) the environment variable (or a secret store injected by the CI system) can be supplied without ever appearing in the command line. The convenience can be solved by an `.env` file with restricted permissions, a direnv setup or a secret manager, none of which show up in `ps`.

8. **Typer signature.**

   ```python
   @app.callback()
   def root(
       timeout: Annotated[float, typer.Option(help="per-request timeout in seconds")] = 5.0,
       quiet: Annotated[bool, typer.Option("--quiet", "-q", help="print nothing on success")] = False,
   ) -> None:
       ...
   ```

   The type hint `float` replaces `type=float`; the default `5.0` replaces `default=5.0`; the `bool` with default `False` replaces `action="store_true"`. (In `brewctl` the real default of `--timeout` is applied in `resolve()`, so the lab declares it as `Optional[float] = None`, for the reason in question 2.)

9. **argparse.** It is part of the standard library, so nothing has to be installed or approved, the tool starts faster and its dependency surface is zero. Typer would require installing Typer and its dependencies (pydantic, rich and others) on 300 restricted machines. A tool with a handful of commands does not need Typer's conveniences; the shared `core.py` design keeps a later switch cheap.

10. **It refuses with exit code 2.** `-` means the IDs were read from stdin, so there is no way to ask a question, and without `--yes` the tool must not assume consent. It prints `refusing to cancel without --yes when input is not a terminal (try --dry-run first)` on stderr and cancels nothing. The CI author fixes the job by adding `--yes` deliberately (after a `--dry-run` stage) rather than by the tool guessing.
