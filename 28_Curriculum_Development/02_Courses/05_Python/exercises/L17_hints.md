# C05-L17 Environments, dependencies and code quality: assignment hints

<details>
<summary>Hint 1: converting requirements files</summary>

`uv add -r requirements.txt` adds each line to `[project] dependencies`; `uv add --dev pytest==9.2.0 ruff==0.17.4 ...` fills the `dev` group. Then `uv lock`. Move settings from `pytest.ini`, `.flake8` or `setup.cfg` into `[tool.pytest.ini_options]`, `[tool.ruff]` and `[tool.mypy]`.
</details>

<details>
<summary>Hint 2: mypy as a pre-commit hook</summary>

The mirrors-mypy hook runs in its own isolated environment, so it does not see your project's dependencies. Give it the ones it needs for type information: `additional_dependencies: [types-requests]`, and `args: [--ignore-missing-imports]` only if a library has no types at all. Alternatively, run mypy as a `local` hook with `entry: uv run mypy src`, `language: system`, `pass_filenames: false`.
</details>

<details>
<summary>Hint 3: testing the one command honestly</summary>

Clone into a new empty directory (`git clone ~/proj /tmp/fresh`), unset `VIRTUAL_ENV`, and run `./bootstrap.sh` from there. Uncommitted files and your own venv are invisible to that clone, which is the point. A container (`docker run --rm -v "$PWD":/src -w /src python:3.13-slim ...`) is an even cleaner machine if you have Docker.
</details>

<details>
<summary>Hint 4: proving --locked works</summary>

Add `"pyyaml>=6"` to `[project] dependencies` by hand, run `uv sync --locked`, read the error, then `git checkout pyproject.toml`.
</details>

<details>
<summary>Hint 5: DIAGNOSE.md</summary>

Good candidates: `which -a python3`; `python -c "import sys; print(sys.executable, sys.prefix)"`; `python -m pip --version`; `python -c "import brewctl; print(brewctl.__file__)"`; `uv pip list` or `python -m pip freeze`; `uv sync --locked --dry-run`.
</details>
