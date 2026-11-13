"""brewctl command line (Typer version): the same commands, options and exit codes as cli.py."""

from enum import Enum
from pathlib import Path
from typing import Annotated, Optional

import typer

from brewctl import __version__
from brewctl.core import EXIT_USAGE, UsageError, cmd_cancel, cmd_health, cmd_list, cmd_report, err, resolve

app = typer.Typer(help="Brewbase operations tool.", no_args_is_help=True)
orders_app = typer.Typer(help="List or cancel orders.", no_args_is_help=True)
logs_app = typer.Typer(help="Log reports.", no_args_is_help=True)
app.add_typer(orders_app, name="orders")
app.add_typer(logs_app, name="logs")


class Output(str, Enum):
    table = "table"
    json = "json"


def _version(value: bool) -> None:
    if value:
        typer.echo(f"brewctl {__version__}")
        raise typer.Exit()


@app.callback()
def root(
    ctx: typer.Context,
    api: Annotated[Optional[str], typer.Option(help="orders-api base URL")] = None,
    output: Annotated[Optional[Output], typer.Option(help="result format")] = None,
    timeout: Annotated[Optional[float], typer.Option(help="per-request timeout in seconds")] = None,
    config: Annotated[Optional[Path], typer.Option(help="TOML config file")] = None,
    quiet: Annotated[bool, typer.Option("--quiet", "-q", help="print nothing on success")] = False,
    version: Annotated[bool, typer.Option("--version", callback=_version, is_eager=True, help="show version")] = False,
) -> None:
    flags = {"api": api, "output": output.value if output else None, "timeout": timeout, "config": config, "quiet": quiet}
    try:
        ctx.obj = resolve(flags)
    except UsageError as exc:
        err(str(exc))
        raise typer.Exit(EXIT_USAGE) from exc


def _run(fn, *args) -> None:
    try:
        code = fn(*args)
    except UsageError as exc:
        err(str(exc))
        code = EXIT_USAGE
    raise typer.Exit(code)


@orders_app.command("list")
def orders_list(ctx: typer.Context, status: Annotated[Optional[str], typer.Option(help="only this status")] = None) -> None:
    """List orders (all pages)."""
    _run(cmd_list, ctx.obj, status)


@orders_app.command("cancel")
def orders_cancel(
    ctx: typer.Context,
    ids: Annotated[list[str], typer.Argument(metavar="ID", help="order IDs, or - to read them from stdin")],
    dry_run: Annotated[bool, typer.Option("--dry-run", help="show what would be cancelled")] = False,
    yes: Annotated[bool, typer.Option("--yes", "-y", help="do not ask for confirmation")] = False,
) -> None:
    """Cancel orders by ID."""
    _run(cmd_cancel, ctx.obj, ids, dry_run, yes)


@app.command()
def health(ctx: typer.Context) -> None:
    """Check /healthz and /readyz of the API."""
    _run(cmd_health, ctx.obj)


@logs_app.command("report")
def logs_report(
    ctx: typer.Context,
    file: Annotated[Path, typer.Argument(help="NGINX access log")],
    warn: Annotated[float, typer.Option(help="WARN at this 5xx rate in percent")] = 1.0,
    crit: Annotated[float, typer.Option(help="CRIT (exit 1) at this 5xx rate in percent")] = 5.0,
) -> None:
    """Summarise an NGINX access log."""
    _run(cmd_report, ctx.obj, file, warn, crit)


def main() -> None:
    app()


if __name__ == "__main__":
    main()
