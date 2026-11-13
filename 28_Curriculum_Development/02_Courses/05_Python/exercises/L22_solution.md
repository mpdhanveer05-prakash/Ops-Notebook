# C05-L22 Putting it together: reference solution

Verified on 2026-11-13 with CPython 3.13.17, requests 2.34.2, pytest 9.2.0, responses 0.26.3, ruff 0.17.4 and mypy 2.4.1: the three new tests, the 13 existing tests, `ruff check` and `mypy --strict` all passed (16 tests in total) on a copy of the LAB22 reference solution with the changes below. `make` was not available on the authoring machine; the three commands in its `check` target were run directly.

## `src/brewops/metrics.py` (new)

```python
"""Prometheus textfile output for brewops results (node_exporter textfile collector format)."""

import os
import tempfile
import time
from pathlib import Path

from brewops.checks import Result


def _label(value: str) -> str:
    return value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\n")


def render(results: list[Result], now: float | None = None) -> str:
    ts = int(time.time() if now is None else now)
    lines = [
        "# HELP brewops_check_ok 1 when the check passed on the last run, 0 when it failed.",
        "# TYPE brewops_check_ok gauge",
    ]
    lines += [f'brewops_check_ok{{check="{_label(r.name)}"}} {1 if r.ok else 0}' for r in results]
    lines += [
        "# HELP brewops_last_run_timestamp_seconds Unix time of the last brewops run.",
        "# TYPE brewops_last_run_timestamp_seconds gauge",
        f"brewops_last_run_timestamp_seconds {ts}",
    ]
    return "\n".join(lines) + "\n"


def write_textfile(path: Path, results: list[Result], now: float | None = None) -> None:
    """Write atomically: the collector must never read a half-written file."""
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(render(results, now))
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise
```

Why: `render` is pure (the clock is a parameter), so the format is tested without files. `write_textfile` creates the temporary file **in the target directory** (so `os.replace` is a same-file-system atomic rename) and removes it if anything fails, so the collector never sees half a file and nothing is left behind. `_label` escapes the three characters the exposition format requires inside label values.

## `src/brewops/cli.py` (changes)

```python
import os                                              # new import
from brewops.metrics import write_textfile             # new import

# in build_parser(), on the "run" sub-parser:
rn.add_argument("--metrics-file", type=Path, default=None, help="write Prometheus textfile metrics here")

# in main(), inside the try block, right after load_config():
metrics_file = getattr(args, "metrics_file", None)
if metrics_file is not None and not os.access(metrics_file.parent, os.W_OK):
    raise ConfigError(f"cannot write metrics file in {metrics_file.parent}")   # exit 2, before any check

# in main(), after emit(results, args.output) and before the alerting step:
if metrics_file is not None:
    write_textfile(metrics_file, results, now.timestamp())
```

Design notes for marking: the writability check happens **before** the checks run, so a typo in the path costs nothing and gives exit 2; the file is written **before** alerting and regardless of failures, because a dashboard needs to see the failing state (`0`) as much as the passing one; the exit code line is untouched. `getattr` is used because only the `run` sub-parser defines the option; an equally good answer adds the option to every sub-parser or only validates inside `args.command == "run"`.

## `tests/test_toolkit.py` (three new tests)

```python
def test_metrics_render_and_atomic_write(tmp_path: Path) -> None:
    from brewops.metrics import render, write_textfile

    results = [Result("orders-api", True, "HTTP 200"), Result('odd"name', False, "x")]
    text = render(results, now=1_700_000_000)
    assert 'brewops_check_ok{check="orders-api"} 1\n' in text
    assert 'brewops_check_ok{check="odd\\"name"} 0\n' in text
    target = tmp_path / "brewops.prom"
    write_textfile(target, results, now=1)
    write_textfile(target, results[:1], now=2)
    assert [p.name for p in tmp_path.iterdir()] == ["brewops.prom"]      # no temp file left
    assert "odd" not in target.read_text(encoding="utf-8")                 # second write replaced the first


@responses.activate
def test_cli_writes_metrics_even_when_a_check_fails(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    cfg = tmp_path / "b.toml"
    cfg.write_text('[[services]]\nname = "orders-api"\nurl = "http://api.test/healthz"\n', encoding="utf-8")
    responses.get("http://api.test/healthz", status=503)
    responses.get("http://api.test/orders", json={"items": [], "next_page": None})
    monkeypatch.setenv("BREWOPS_TOKEN", "t")
    monkeypatch.setenv("BREWOPS_API_URL", "http://api.test")
    out = tmp_path / "brewops.prom"
    assert main(["--config", str(cfg), "run", "--metrics-file", str(out)], now=NOW) == 1
    assert 'brewops_check_ok{check="orders-api"} 0' in out.read_text(encoding="utf-8")


def test_cli_unwritable_metrics_path_is_a_config_error(tmp_path: Path) -> None:
    assert main(["run", "--metrics-file", str(tmp_path / "nodir" / "x.prom")], now=NOW) == 2
```

## Rendered output (verified)

```text
# HELP brewops_check_ok 1 when the check passed on the last run, 0 when it failed.
# TYPE brewops_check_ok gauge
brewops_check_ok{check="orders-api"} 1
brewops_check_ok{check="kitchen-worker"} 0
# HELP brewops_last_run_timestamp_seconds Unix time of the last brewops run.
# TYPE brewops_last_run_timestamp_seconds gauge
brewops_last_run_timestamp_seconds 1763000000
```

## Release files

`pyproject.toml`: `version = "0.2.0"`. `CHANGELOG.md`:

```markdown
# Changelog

## 0.2.0 - 2026-11-13
### Added
- `brewops run --metrics-file PATH` writes Prometheus textfile metrics (`brewops_check_ok`, `brewops_last_run_timestamp_seconds`), atomically, even when checks fail.
### Changed
- An unwritable metrics path is reported as a configuration error (exit 2) before any check runs.

## 0.1.0 - 2026-11-12
- First release: `health`, `logs`, `stuck` and `run` with deduplicated webhook alerts.
```

`README.md` addition under **Configuration** or **Usage**:

```markdown
`brewops run --metrics-file /var/lib/node_exporter/textfile/brewops.prom` writes `brewops_check_ok{check="..."}` (1 passing, 0 failing) and `brewops_last_run_timestamp_seconds`. Alert in Prometheus when the timestamp is older than two run intervals: it means brewops itself stopped running.
```

Then `git tag -a v0.2.0 -m "brewops 0.2.0"` and `python -m pip wheel --no-deps --no-build-isolation -w dist .` produce `dist/brewops-0.2.0-py3-none-any.whl`. The lab's `check.sh` expects `brewops 0.1.0` from the clean install, so after the bump it will report 0.2.0 and that one line of `check.sh` needs editing in your own copy.

## Marking notes

- **Atomicity** (temporary file in the same directory plus `os.replace`) and **no leftover temporary file** are non-negotiable: a half-written `.prom` file breaks the collector.
- **Written even when checks fail:** a solution that only writes on success hides outages from the dashboard; deduct.
- **Label escaping:** accept an escaping helper or a restriction that check names are validated to a safe character set; a bare f-string with no thought for quotes is a partial answer.
- **Exit 2 before any work** for an unwritable path; a traceback is a fail on that criterion.
- Wrong-direction values (`0` for ok) or a changed exit code fail the criterion.
- Extra credit: a `# HELP` line for every metric, a `brewops_check_duration_seconds` gauge, or validating the output with `promtool check metrics` where Prometheus tooling is installed (not run here).
