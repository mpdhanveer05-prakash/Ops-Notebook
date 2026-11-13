# C05-LAB18 Ship brewctl as an installable package

> Lesson: [C05-L18 Packaging and distributing internal tools](../../lessons/L18_Packaging_And_Distributing_Internal_Tools.md) · Tier: `local` · Cost: free · About 120 minutes · Status: draft

## Objective

Turn `brewctl` 0.5.0, a flat directory of modules that cannot be installed, into a proper package: src layout, `pyproject.toml` with a build backend, a `brewctl` console-script entry point, package data (`defaults.toml`), and a version that comes from the installed metadata. Build a wheel and an sdist, install the wheel with `pipx` into a clean environment, and run `brewctl` from a directory that has no source tree. Success: the wheel installs on a "fresh machine" without the source, and `brewctl --version` reports exactly the Git tag.

## Environment and cost

Any machine with Python 3.12 or newer, Git and Bash: Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. Free, no accounts. Internet access is needed for `pip` and for the isolated build (it downloads `hatchling`, `requests` and `build`). The "fresh machine" is simulated: the check installs with `pipx` into an empty temporary `PIPX_HOME`, so your own tools are never touched.

## Prerequisites

C05-L18 read; C05-L17 (virtual environments, `pyproject.toml`); C05-L15 and C05-L16 (the CLI and its tests); `python3 -m venv` available (`sudo apt install python3-venv` on Ubuntu if `ensurepip` is missing); Git configured or willing to use the throwaway identity shown below.

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| build | 1.6.1 | `python -m build`, installed by `setup.sh` into a tools venv |
| hatchling | 1.33.0 | the build backend you pin in `pyproject.toml` |
| pipx | 1.18.16 | installed by `setup.sh` into the same tools venv |
| Git | any recent | for the commit and the annotated tag |

## What you will build (sketch)

```text
~/c05-lab18/
  tools/                   venv with build and pipx
  brewctl/                 the Git repository
    pyproject.toml         [build-system] hatchling, [project], [project.scripts] brewctl = "brewctl.cli:main"
    README.md
    src/brewctl/           __init__.py (version from metadata)  cli.py  client.py  logparse.py  thresholds.py  defaults.toml
    tests/  data/access.log
    dist/                  brewctl-1.0.0-py3-none-any.whl  brewctl-1.0.0.tar.gz   (built, not committed)
```

## Steps

### Step 1: set up and see why it cannot be installed

```bash
cd ~/c05-labs/LAB18_Ship_Brewctl_As_An_Installable_Package     # wherever you keep the lab folder
bash setup.sh
export PATH="$HOME/c05-lab18/tools/bin:$PATH"                  # Git Bash on Windows: tools/Scripts
cd ~/c05-lab18/brewctl
git log --oneline
python -m build --wheel .
```

```text
8c1f2d4 brewctl 0.5.0 (flat layout)
...
error: Multiple top-level packages discovered in a flat-layout: ['data', 'brewctl'].
...
ERROR Backend subprocess exited when trying to invoke get_requires_for_build_wheel
```

(The commit hash will differ.) There is no build system declared and two top-level folders: nothing can be built. Read `brewctl/cli.py` and find `load_defaults()`: it reads `defaults.toml` through `importlib.resources`, so it will keep working once the file is packaged.

### Step 2: move to the src layout

```bash
mkdir src
git mv brewctl src/brewctl
git status --short
```

Now only `src/brewctl` is a package candidate; `data/` and `tests/` are not.

### Step 3: write `pyproject.toml`

Replace the existing file with this (the build backend is pinned; the dependency is a compatible range):

```toml
[build-system]
requires = ["hatchling==1.33.0"]
build-backend = "hatchling.build"

[project]
name = "brewctl"
version = "1.0.0"
description = "Command-line operations tool for Brewbase"
readme = "README.md"
requires-python = ">=3.12"
license = "MIT"
authors = [{ name = "Brewbase operations team" }]
dependencies = ["requests>=2.32,<3"]

[project.scripts]
brewctl = "brewctl.cli:main"

[tool.hatch.build.targets.wheel]
packages = ["src/brewctl"]

[tool.pytest.ini_options]
testpaths = ["tests"]
addopts = "-ra"
```

Replace `README.md` with a short file that explains how to install (`pipx install ./brewctl-1.0.0-py3-none-any.whl`), develop and release; it becomes the package's long description.

### Step 4: read the version from the metadata

Replace the contents of `src/brewctl/__init__.py`:

```python
"""brewctl: command-line operations tool for Brewbase."""

from importlib.metadata import PackageNotFoundError, version

try:
    __version__ = version("brewctl")  # read from the installed package's metadata
except PackageNotFoundError:  # running from a source tree that was never installed
    __version__ = "0.0.0+unknown"
```

The version is now written once, in `pyproject.toml`.

### Step 5: test it the way users will get it, then commit and tag

```bash
python -m venv .venv && source .venv/bin/activate            # Git Bash on Windows: .venv/Scripts/activate
python -m pip install -e . pytest responses pytest-socket
python -m pytest -q
brewctl --version
deactivate
git add -A
git -c user.name=learner -c user.email=learner@example.com commit -m "Package brewctl 1.0.0"
git -c user.name=learner -c user.email=learner@example.com tag -a v1.0.0 -m "brewctl 1.0.0"
```

```text
brewctl 1.0.0
```

(If your tests need `pytest-socket` flags or other options from C05-L16, adjust the `pytest` line; the check does not run the tests.) The `.venv` directory must not be committed: the repository's `.gitignore` already lists `.venv/` and `dist/`.

### Step 6: build and inspect

```bash
python -m build --outdir dist .
ls dist
python -m zipfile -l dist/brewctl-1.0.0-py3-none-any.whl
```

```text
brewctl-1.0.0-py3-none-any.whl
brewctl-1.0.0.tar.gz
```

The wheel listing must show `brewctl/defaults.toml`, the `.dist-info` folder with `entry_points.txt`, and no `tests/`. Answer for yourself: why is the wheel named `py3-none-any`? What does the sdist contain that the wheel does not (`tar tzf dist/*.tar.gz`)?

### Step 7: install on a "fresh machine" and run it elsewhere

```bash
export PIPX_HOME=$(mktemp -d) PIPX_BIN_DIR=$(mktemp -d)
mkdir -p /tmp/elsewhere && cp data/access.log /tmp/elsewhere/ && cd /tmp/elsewhere
python -m pipx install ~/c05-lab18/brewctl/dist/brewctl-1.0.0-py3-none-any.whl
"$PIPX_BIN_DIR"/brewctl --version
"$PIPX_BIN_DIR"/brewctl --output json logs report access.log | head -12
```

```text
brewctl 1.0.0
{
  "requests": 200,
  "errors_5xx": 2,
  "error_rate_pct": 1.0,
  "malformed": 1,
  "top_paths": [
    [
      "/healthz",
      44
    ],
    [
      "/orders",
```

(`brewctl.exe` on Windows.) Nothing here depends on the repository: the code, `defaults.toml` and the dependencies all came from the wheel. The log is read from the current directory because it is a data file the *user* supplies; the thresholds came from package data.

## Validation

```bash
bash check.sh
```

`check.sh` clones the repository at its newest `vX.Y.Z` tag, checks the src layout, builds an sdist and a wheel, verifies the wheel is named `brewctl-<tag version>-py3-none-any.whl`, contains `brewctl/defaults.toml` and the `brewctl = brewctl.cli:main` entry point and does not contain `tests/`, installs the wheel with `pipx` into an empty environment, runs `brewctl --version` from a directory with no source tree and requires it to equal `brewctl <tag>`, and finally runs a log report that depends on the packaged defaults (status `WARN` at exactly 1.0 percent). It prints `PASS` or `FAIL` for each and exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `error: Multiple top-level packages discovered` | Still the flat layout, or no `[build-system]` | Complete steps 2 and 3 |
| `check.sh`: `no vX.Y.Z tag found` | Tag missing or lightweight on another commit | `git tag -a v1.0.0 -m "brewctl 1.0.0"` on the packaged commit |
| `check.sh`: `brewctl --version printed 'brewctl 0.0.0+unknown'` | `__version__` fallback reached: the package was not installed from the wheel, or the distribution name differs | Name must be `brewctl` in `pyproject.toml` and in `version("brewctl")` |
| `check.sh`: version differs from the tag | `pyproject.toml` says 1.0.1 but the tag is v1.0.0 (or the reverse) | Make them equal; commit; re-tag (`git tag -d v1.0.0` then tag again) |
| `FAIL brewctl/defaults.toml missing from the wheel` | File not under `src/brewctl/` after the move | `git mv` it there; list the wheel again |
| `FAIL tests/ was packaged into the wheel` | `packages` setting too broad (for example `["."]`) | `packages = ["src/brewctl"]` |
| `externally-managed-environment` | `pip install` into the system Python | Use the venvs in the steps |
| pipx install fails with network errors | No access to PyPI for `requests` | Check the proxy and connectivity, then rerun |
| `git commit` asks who you are | No Git identity configured | Use the `-c user.name=... -c user.email=...` form shown in step 5 |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

`cleanup.sh` deletes `~/c05-lab18` (repository, builds, tools venv). The pipx environments used in step 7 live in temporary directories that you created with `mktemp -d`; remove them with `rm -rf "$PIPX_HOME" "$PIPX_BIN_DIR"`. If you ever ran `pipx install brewctl` with your normal `PIPX_HOME`, remove it with `pipx uninstall brewctl`.

## Stretch goals

- **A local package index (manual).** Install `pypiserver` and `twine` in a throwaway venv, then serve and upload:

  ```bash
  pip install pypiserver twine
  mkdir pkgs && pypi-server run -p 8081 -a . -P . pkgs &
  twine upload --repository-url http://127.0.0.1:8081 -u u -p p dist/*
  python -m venv /tmp/cv && /tmp/cv/bin/python -m pip install --index-url http://127.0.0.1:8081/simple/ --extra-index-url https://pypi.org/simple brewctl
  ```

  This runs with authentication switched off on localhost only; the same steps work against a container image of an index if you prefer (check that image's documentation, not tested here). Explain in two sentences why a real setup should not use `--extra-index-url`.
- **A zipapp.** `pip install --target za .` then `python -m zipapp za -m "brewctl.cli:main" -o brewctl.pyz`; run it and list the compiled files in `za/` to see why it is platform-specific.
- **Release check.** Write the assignment's `release_check.sh` and run it on tag `v1.0.0`.
