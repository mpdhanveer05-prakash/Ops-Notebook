# C05-L17 Environments, dependencies and code quality: reference solution

Verified on 2026-11-12 with CPython 3.13.17, uv 0.13.8, ruff 0.17.4, mypy 2.4.1 on the fixed C05-LAB17 repository (the lab's `solution.sh` produces steps 1-2 and 4; steps 3 and 5 are below).

## 1. `pyproject.toml` (relevant parts)

```toml
[project]
name = "brewctl"
version = "0.5.0"
requires-python = ">=3.12"
dependencies = ["requests>=2.32,<3"]

[dependency-groups]
dev = ["pytest==9.2.0", "pytest-socket==0.8.1", "responses==0.26.3", "ruff==0.17.4", "pre-commit==4.7.0", "mypy==2.4.1", "types-requests"]

[tool.pytest.ini_options]
testpaths = ["tests"]
addopts = "-ra --disable-socket"

[tool.ruff]
line-length = 120
target-version = "py312"

[tool.ruff.lint]
select = ["E", "F", "W", "I", "B", "UP"]

[tool.mypy]
python_version = "3.12"
files = ["src"]
warn_unused_ignores = true
```

`types-requests` is left as a range on purpose here; the lock pins it. Pinning it exactly is equally valid.

## 2. Lock

```bash
uv lock
uv export --format requirements-txt --no-dev > requirements.lock   # only for machines without uv
git add pyproject.toml uv.lock requirements.lock
```

## 3. `.pre-commit-config.yaml`

```yaml
repos:
  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.17.4
    hooks:
      - id: ruff-check
        args: [--fix]
      - id: ruff-format
  - repo: https://github.com/pre-commit/mirrors-mypy
    rev: v2.4.1
    hooks:
      - id: mypy
        additional_dependencies: [types-requests]
        files: ^src/
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v6.0.0
    hooks:
      - id: check-added-large-files
      - id: check-toml
      - id: end-of-file-fixer
```

Fix for the mypy finding in `src/brewctl/client.py`:

```python
params: dict[str, int | str] = {"page": page}
```

## 4. `bootstrap.sh`

```bash
#!/usr/bin/env bash
# One command from a clean clone: install exactly the locked versions, then run lint and tests.
set -euo pipefail
cd "$(dirname "$0")"
if ! command -v uv >/dev/null 2>&1; then
  echo "bootstrap: uv is required (tested with 0.13.8): python3 -m pip install --user uv==0.13.8 or pipx install uv==0.13.8" >&2
  exit 127
fi
uv sync --locked
uv run --locked ruff check .
uv run --locked ruff format --check .
uv run --locked mypy
uv run --locked python -m pytest -q
```

README "Setting up": "Requires Python 3.12 or 3.13 and uv 0.13.8. Run `./bootstrap.sh`. It installs the exact versions in `uv.lock` into `.venv` and runs lint, type checks and tests. Install the Git hooks once with `uv run pre-commit install`."

## 5. `docs/DIAGNOSE.md`

| Command | Look for |
|---|---|
| `which -a python3` | Which interpreters are on `PATH`, and which comes first |
| `python -c "import sys; print(sys.executable, sys.prefix)"` | The interpreter and environment that actually run; `sys.prefix` should be the project's `.venv` |
| `python -m pip --version` | The `site-packages` pip installs into; must match the line above |
| `python -c "import brewctl, requests; print(brewctl.__file__, requests.__file__, requests.__version__)"` | Shadowing (a path in your project instead of `site-packages`) and the version in use |
| `uv sync --locked --dry-run` | "Would make no changes" means the environment matches the lock exactly |

## Verification of the acceptance criteria

```bash
rm -rf /tmp/fresh && git clone -q ~/c05-lab17/brewctl /tmp/fresh && cd /tmp/fresh && env -u VIRTUAL_ENV ./bootstrap.sh; echo "exit $?"
git ls-files | grep -E '^\.venv/|\.pyc$|^(requests|json|yaml|logging)\.py$' || echo "clean"
```

The lab's `check.sh` performs the fresh-clone run; on the reference solution it printed six PASS lines.

## Marking notes

- **Fresh clone passes (40 %)**, tested by cloning, not in the author's working copy.
- **Lock discipline (20 %):** lock committed; `--locked` used in the one command; dev tools pinned; stale-lock failure demonstrated.
- **Quality hooks (20 %):** ruff check, ruff format and mypy configured, versions matching the dev group; all pass.
- **Diagnostics document (20 %):** commands are correct and each says what a good and a bad answer look like.
- Deduct for `--break-system-packages`, a committed `.venv`, or `pip install` without the venv's interpreter in scripts.
