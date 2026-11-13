# C05-LAB17 Works on my machine

> Lesson: [C05-L17 Environments, dependencies and code quality](../../lessons/L17_Environments_Dependencies_And_Code_Quality.md) · Tier: `local` · Cost: free · About 75 minutes · Status: draft · **Broken start**

## Objective

A colleague hands you `brewctl` 0.5.0 with this message:

> "Priya's nightly report on the jump host fails with `ModuleNotFoundError: No module named 'brewctl'` even though `./bootstrap.sh` ran fine. On Marco's laptop the tests don't even start: `AttributeError: module 'requests' has no attribute 'get'`. And on the build machine ruff suddenly complains about things nobody changed. It all works on my machine!"

Diagnose each cause, fix it **in the repository**, and prove that a fresh clone installs and passes lint and tests with one command.

## Environment and cost

Ubuntu 24.04 (native, VM, WSL2) with Python 3.12+ and Git; macOS or Windows with Git Bash also work. Free. Network access to PyPI is needed for installs. `setup.sh` creates the repository at `~/c05-lab17/brewctl` and a small tools environment at `~/c05-lab17/tools` containing uv 0.13.8.

## Prerequisites

C05-L17 read; C05-LAB16 (the tests are the same suite); Git commit basics.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| uv | 0.13.8 | installed by `setup.sh` into `~/c05-lab17/tools` |
| ruff | 0.17.4 | pinned in the dev group by you |
| pre-commit | 4.7.0 | ruff-pre-commit `v0.17.4`, pre-commit-hooks `v6.0.0` |

## What you will build (sketch)

```text
before                                   after
brewctl/                                 brewctl/
  requests.py        (scratch file)        (gone)
  requirements.txt   (unpinned)            uv.lock               (every package, hashes)
  bootstrap.sh       (pip, unpinned)       bootstrap.sh          uv sync --locked; ruff; pytest
  scripts/nightly-report  python3 -m ...   scripts/nightly-report  .venv's own python
                                           .pre-commit-config.yaml ruff-check, ruff-format
fresh clone in an empty directory -> ./bootstrap.sh -> exit 0
```

## Steps

### Step 1: set up and reproduce

```bash
cd ~/c05-labs/LAB17_Works_On_My_Machine
bash setup.sh
export PATH="$HOME/c05-lab17/tools/bin:$PATH"     # uv for this lab
cd ~/c05-lab17/brewctl
git log --oneline; ls -a; cat bootstrap.sh scripts/nightly-report requirements.txt
./bootstrap.sh
```

The last command creates `.venv`, installs, and runs the tests: they stop at collection with the `AttributeError` from Marco's report. Why: section 4.3, shadowing.

### Step 2: find the shadowing file

```bash
.venv/bin/python -c "import requests; print(requests.__file__)"
```

It prints a path inside the repository, not `site-packages`. Remove the scratch file with `git rm requests.py` and re-run `.venv/bin/python -m pytest -q`: the tests now pass.

### Step 3: the wrong interpreter

```bash
scripts/nightly-report data/access.log; echo "exit $?"
command -v python3; python3 -c "import sys; print(sys.prefix)"
```

Outside the venv, `python3` is the system interpreter, which has never heard of `brewctl` (`ModuleNotFoundError`), exactly as from a scheduler. Change the script so it runs `"$root/.venv/bin/python" -m brewctl.cli ...`, where `root` is computed from the script's own location (C06-L22 shows the `BASH_SOURCE` idiom). Run it again from another directory to prove it.

### Step 4: lock the dependencies

```bash
cat requirements.txt                                  # no versions at all
git rm requirements.txt
# in pyproject.toml, pin the dev group exactly:
#   dev = ["pytest==9.2.0", "pytest-socket==0.8.1", "responses==0.26.3", "ruff==0.17.4", "pre-commit==4.7.0"]
uv lock
grep -c '^name = ' uv.lock                             # how many packages are pinned?
grep -A2 '^name = "urllib3"' uv.lock                   # a transitive dependency, pinned
```

### Step 5: quality checks

```bash
uv sync --locked
uv run ruff check .
uv run ruff format --check .
```

Fix the findings: `uv run ruff check --fix .` handles import order; `B905` needs a decision (use `strict=True`); `uv run ruff format .` reformats. Add `.pre-commit-config.yaml` (lesson section 4.8), then `uv run pre-commit install` and `uv run pre-commit run --all-files`.

### Step 6: one command, then commit

Rewrite `bootstrap.sh`: check that `uv` exists with a helpful message, then `uv sync --locked`, `uv run --locked ruff check .`, `uv run --locked ruff format --check .`, `uv run --locked python -m pytest -q`. Update the README's setup line. Commit everything:

```bash
git add -A && git commit -m "Lock dependencies, fix shadowing and interpreter, add pre-commit"
```

### Step 7: prove it on a "clean machine"

```bash
rm -rf /tmp/fresh && git clone -q ~/c05-lab17/brewctl /tmp/fresh && cd /tmp/fresh && env -u VIRTUAL_ENV ./bootstrap.sh
```

On a fresh VM or container, install uv 0.13.8 first (`python3 -m pip install --user uv==0.13.8` in a venv, or `pipx install uv==0.13.8`), then clone and run `./bootstrap.sh`.

## Validation

```bash
bash ~/c05-labs/LAB17_Works_On_My_Machine/check.sh
```

```text
PASS no top-level file shadows an imported module
PASS scripts/nightly-report does not use a bare python3
PASS uv.lock committed and pins transitive dependencies (urllib3 present)
PASS .pre-commit-config.yaml runs ruff check and ruff format
PASS fresh clone: ./bootstrap.sh installs, lints and passes the tests
PASS fresh clone: scripts/nightly-report runs with the project's environment
```

`check.sh` reads only **committed** files, then clones the repository into an empty temporary directory and runs `./bootstrap.sh` and the nightly script there (log in `~/c05-lab17/clean-clone.log`). After `setup.sh` all six checks fail. A `requirements.lock` compiled with hashes (`uv pip compile --generate-hashes` or `pip-compile --generate-hashes`) is accepted instead of `uv.lock`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `uv: command not found` | tools venv not on `PATH` | `export PATH="$HOME/c05-lab17/tools/bin:$PATH"` |
| `lockfile ... needs to be updated` | `pyproject.toml` edited after `uv lock` | `uv lock`, commit `uv.lock` |
| Fresh clone fails but your copy passes | Change not committed | `git status`; commit |
| `/usr/bin/env: 'bash\r'` | CRLF line endings (Windows) | the repository's `.gitattributes` keeps LF; do not remove it |
| ruff still reports `I001` on `import requests` | `requests.py` still present | `git rm requests.py` |

## Cleanup

```bash
bash ~/c05-labs/LAB17_Works_On_My_Machine/cleanup.sh
bash ~/c05-labs/LAB17_Works_On_My_Machine/check.sh --cleaned
```

## Stretch goals

- Add mypy to the dev group and to `bootstrap.sh`, and fix the finding in `client.py` (lesson section 7.4).
- Run `./bootstrap.sh` in a `python:3.12-slim` container (`pip install uv==0.13.8` first) to test the oldest supported Python.
- Generate `requirements.lock` with `uv export --format requirements-txt --no-dev` and install it with `python -m pip install --require-hashes -r requirements.lock` in a plain venv.
