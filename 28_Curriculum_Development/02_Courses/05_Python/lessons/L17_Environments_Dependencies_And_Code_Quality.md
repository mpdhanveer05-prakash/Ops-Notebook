---
id: C05-L17
course: C05
module: C05-M5
title: Environments, dependencies and code quality
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L16]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "venv and pip (bundled with Python)", "uv 0.13.8", "ruff 0.17.4, mypy 2.4.1, pre-commit 4.7.0", "Git"]
diagrams: [C05-D06]
labs: [C05-LAB17]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Environments, dependencies and code quality

## 1. Lesson introduction

`brewctl` now has a test suite. You push it, and two messages arrive the same morning. Priya, on the ops jump host: "the nightly report says `ModuleNotFoundError: No module named 'brewctl'`, but I installed it". Marco, on his laptop: "tests fail before they even start: `AttributeError: module 'requests' has no attribute 'get'`". On your laptop everything passes. A week later a third person reports that their tests fail with a lint error you have never seen, because their `pip install` picked up a newer version of a tool than yours.

None of these is a bug in your code. They are bugs in **how the code meets a machine**: which Python runs it, where that Python looks for packages, which versions of which packages are installed, and which files sit next to the code. Every Python team meets all of them; the difference between a hobby script and a team tool is whether one command on a clean machine reproduces exactly the environment the tests passed in.

This lesson explains virtual environments from the inside (`sys.prefix`, `site-packages`, why activation is optional), how the interpreter finds a module (`sys.path`, and how a local file can shadow a library), how to pin every dependency with a **lock file** using `pip` with constraints and hashes or `uv`, how to read a dependency conflict, `pyproject.toml` as the one configuration file, and the code-quality tools that catch mistakes before review: **ruff** for linting and formatting, **mypy** for type checking, both run automatically by **pre-commit** and by CI.

**The problem this lesson solves:** "works on my machine" problems come from interpreters, paths and versions you did not control; after this lesson a fresh clone installs exactly the tested versions and runs the same checks with one command.

## 2. Prerequisites

- A pytest suite for a package with a `src/` layout and `pyproject.toml` ([C05-L16](L16_Testing_Automation_With_Pytest.md)).
- `PATH`, environment variables and `which` from C02 (C02-L03); Git basics (clone, commit).
- Modules and imports ([C05-L05](L05_Functions_Modules_And_The_Standard_Library.md)).

**Self-check:**
1. You run `pytest` and get `ModuleNotFoundError` for a package you just installed with `pip install`. Name two possible reasons.
2. What does `which -a python3` print, and why can it print more than one line?
3. In `requests>=2.32,<3`, which versions are allowed?

## 3. Learning objectives

After this lesson you will be able to:

1. **Create and manage** virtual environments and explain how the interpreter finds packages.
2. **Pin** dependencies with a lock file and reproduce an environment exactly on another machine.
3. **Apply** ruff for linting and formatting, and mypy for type checking, through pre-commit hooks.
4. **Diagnose** import errors, wrong-interpreter problems and dependency conflicts.

## 4. Conceptual explanation

### 4.1 Which python? PATH, `python -m pip` and the interpreter you actually ran

When you type `python3`, the **shell** searches the directories in `PATH` from left to right and runs the first `python3` it finds. On one machine there may be several: Ubuntu's `/usr/bin/python3` (3.12 on Ubuntu 24.04), one installed by a version manager in `~/.pyenv/shims`, one in `~/.local/bin`, and the one in each virtual environment. The same applies to `pip`, `pytest` and every other command installed by a Python package: each is a small launcher tied to **one specific interpreter**.

Two habits avoid most confusion:

- **`python -m pip install X`** instead of `pip install X`. `-m pip` runs the pip module of *the interpreter you named*, so the package lands where that interpreter will look. A bare `pip` may belong to a different Python than the `python` you run next.
- **`python -m pytest`** instead of `pytest`, for the same reason. (It also adds the current directory to `sys.path`, which section 4.3 shows can bite.)

To find out where you are:

```bash
which -a python3 pip            # every match on PATH, first one wins (Linux/macOS)
python3 -c "import sys; print(sys.executable)"   # the interpreter that actually ran
python3 -m pip --version        # pip's version AND the site-packages it installs into
```

`sys.executable` is the ground truth. Put it at the top of a bug report and half of "works on my machine" reports answer themselves.

### 4.2 Virtual environments from the inside

A **virtual environment** (venv) is a directory that gives an interpreter its own, separate `site-packages`. You create one with the standard library:

```bash
python3 -m venv .venv
```

Look inside (Linux/macOS layout; Windows uses `Scripts\` instead of `bin/` and `Lib\site-packages`):

```text
.venv/
├── pyvenv.cfg                      home = /usr/bin, version = 3.12.3, include-system-site-packages = false
├── bin/
│   ├── python -> python3 -> /usr/bin/python3     (a symlink to the base interpreter)
│   ├── pip, pip3                    launchers whose first line is #!/.../.venv/bin/python
│   └── activate                     a shell script, optional
└── lib/python3.12/site-packages/    this environment's packages only
```

The mechanism is simple. When an interpreter starts, it looks for a file called **`pyvenv.cfg`** next to its executable or one directory up. If it finds one, it sets **`sys.prefix`** to the venv directory and uses the venv's `site-packages`; **`sys.base_prefix`** still points at the base installation, which provides the standard library. That is all a venv is: no copying of Python, no containers, no magic in the shell.

Consequences that matter in operations:

- **Activation is optional.** `source .venv/bin/activate` only puts `.venv/bin` first in `PATH` (and sets `VIRTUAL_ENV` and the prompt). Running `/srv/brewctl/.venv/bin/python` or `/srv/brewctl/.venv/bin/brewctl` directly uses the venv just as well. Scheduled jobs (C05-L21) should always use the absolute path; they never "activate".
- **A venv is tied to its base interpreter and its path.** Do not copy a venv to another machine or directory, and never commit it to Git: recreate it. If the base Python is upgraded or removed (a distribution upgrade from 3.12 to 3.13), the venv breaks; recreate it.
- **You can tell from inside Python:** `sys.prefix != sys.base_prefix` means "running in a venv".
- **`include-system-site-packages = false`** (the default) means system packages installed with `apt install python3-requests` are invisible. That isolation is the point.

On Ubuntu 24.04 and other current distributions, `pip install` outside a venv into the system Python is refused with `error: externally-managed-environment` (PEP 668). That is deliberate: the system Python belongs to the operating system's own tools. Use a venv for projects and `pipx` or `uv tool` for command-line tools (C05-L18).

### 4.3 How an import is resolved

`import requests` makes Python do this (Figure C05-D06 in section 5):

1. Look in **`sys.modules`**, the cache of already-imported modules. If found, reuse it.
2. Otherwise search the directories in **`sys.path`**, in order, for `requests/` (a package) or `requests.py` (a module) or a compiled extension. **The first match wins.**
3. If nothing matches: `ModuleNotFoundError: No module named 'requests'`.

`sys.path` is built at start-up, in this order:

1. **The script's directory** for `python tool.py`, or **the current directory** for `python -m ...`, `python -c` and the interactive prompt.
2. Entries from the **`PYTHONPATH`** environment variable, if set.
3. The **standard library**.
4. **`site-packages`** of the active environment, plus any paths listed in `.pth` files there (that is how editable installs, `pip install -e .`, point at your `src/` directory).

Read that order again: **your own directory comes before installed packages**. A file you named `requests.py`, `json.py`, `logging.py` or `yaml.py` next to your script hides the real module. The error is confusing because the import *succeeds*, it just imports the wrong thing: `AttributeError: module 'requests' has no attribute 'get'`. Python 3.13 adds a helpful hint, "consider renaming '.../requests.py' if it has the same name as a library you intended to import"; older versions do not. Check with `python -c "import requests; print(requests.__file__)"`.

So the two classic import errors have opposite causes:

| Error | Usual cause |
|---|---|
| `ModuleNotFoundError: No module named 'brewctl'` | Wrong interpreter (not the venv where it is installed), not installed, or installed for another Python |
| `AttributeError: module 'X' has no attribute 'Y'` / `ImportError: cannot import name 'Y' from 'X'` | A local file or directory shadows `X`, or the installed `X` is a different version than the code expects |

The **`src/` layout** (code in `src/brewctl/`, not `brewctl/` at the top) exists precisely so that tests import the *installed* package, not whatever happens to be in the current directory.

### 4.4 Dependencies: ranges, pins, locks and hashes

Your code depends on `requests`, which itself depends on `urllib3`, `idna`, `certifi` and `charset-normalizer`. Those are **transitive** dependencies: you never mentioned them, but your tool breaks if they change in an incompatible way.

There are two different kinds of dependency statement, and mixing them up causes most version drift:

- **Abstract requirements** say what your code is *compatible with*: `requests>=2.32,<3` in `[project] dependencies`. A library must use ranges, or nobody could install it alongside other libraries.
- **A lock** records *exactly what was installed and tested*: every package, transitive ones included, at one version (`urllib3==2.8.0`), ideally with **hashes** of the files. An application or tool you deploy should be installed from a lock.

An unpinned `requirements.txt` that just says `requests` and `ruff` is neither: every `pip install` resolves it afresh, so two machines installing an hour apart can get different versions. While this lesson was being prepared, exactly that happened: the lab's unpinned file installed ruff 0.17.5, released between two runs, where the locked environment had 0.17.4.

Version specifiers you will read: `==2.34.2` exactly; `>=2.32,<3` a range; `~=2.32` "compatible release" (`>=2.32, ==2.*`); `!=2.33.0` excluding a broken release.

**With pip** (no extra tools), the traditional pattern is:

```bash
python -m pip install -r requirements.txt     # direct, loosely specified
python -m pip freeze > requirements.lock       # every installed package, exact versions
python -m pip install -r requirements.lock     # reproduce elsewhere
```

`pip freeze` has weaknesses: it records whatever happened to be in the environment (including leftovers), and it has no hashes. `pip-tools` (`pip-compile --generate-hashes requirements.in`) produces a proper lock with hashes; `pip install --require-hashes -r requirements.lock` then refuses any file whose hash differs. A **constraints file** (`pip install -c constraints.txt ...`) limits versions *if* a package is installed without causing it to be installed; teams use it to pin shared transitive dependencies across several tools.

**With uv** (a fast package and project manager written in Rust, from Astral, the makers of ruff), the project workflow is built in:

```bash
uv lock                 # resolve pyproject.toml into uv.lock (all platforms, with hashes)
uv sync --locked        # create/update .venv to match uv.lock exactly; fail if the lock is stale
uv run pytest           # run a command inside the project's environment
uv add httpx            # add a dependency to pyproject.toml and re-lock
```

`uv.lock` is a TOML file you commit. `--locked` is the CI and deployment flag: if somebody changed `pyproject.toml` without re-locking, `uv sync --locked` stops with "The lockfile at `uv.lock` needs to be updated" instead of silently resolving new versions. uv also implements the familiar commands (`uv venv`, `uv pip install`, `uv pip compile --generate-hashes`), so you can adopt it gradually. This course uses uv for locks and plain `venv` plus `pip` everywhere else, so you understand both.

### 4.5 Reading a dependency conflict

When the requirements cannot all be satisfied, the resolver says so. Read the "conflict is caused by" lines: they name who wants what.

```text
ERROR: Cannot install requests==2.34.2 and urllib3<1.21 because these package versions have conflicting dependencies.
The conflict is caused by:
    The user requested urllib3<1.21
    requests 2.34.2 depends on urllib3<3 and >=1.26
```

Here *you* (or a requirements file) asked for an old `urllib3`, and `requests` needs 1.26 or newer. The fixes, in order of preference: remove the over-tight pin that nobody remembers adding; upgrade or downgrade the package whose range is the odd one out; and only as a last resort split tools into separate environments (which is what `pipx`/`uv tool` do for CLIs). Never "fix" a conflict with `--no-deps` or by installing packages one by one until the error disappears: that produces an environment the resolver says is inconsistent, which fails later and differently.

A different symptom, `pip check` reporting "X has requirement Y<2, but you have Y 2.1", means the environment was modified by hand after resolution. Recreate it from the lock.

### 4.6 `pyproject.toml` as the single configuration file

`pyproject.toml` (TOML format, standardised in PEP 518 and PEP 621) holds, in one file:

```toml
[build-system]                      # how to build the package (C05-L18)
requires = ["hatchling==1.33.0"]
build-backend = "hatchling.build"

[project]                           # name, version and abstract dependencies
name = "brewctl"
version = "0.5.0"
requires-python = ">=3.12"
dependencies = ["requests>=2.32,<3"]

[dependency-groups]                 # development-only tools, not installed for users (PEP 735)
dev = ["pytest==9.2.0", "pytest-socket==0.8.1", "responses==0.26.3", "ruff==0.17.4", "pre-commit==4.7.0"]

[tool.pytest.ini_options]           # each tool reads its own [tool.<name>] table
addopts = "-ra --disable-socket"

[tool.ruff]
line-length = 120
target-version = "py312"

[tool.ruff.lint]
select = ["E", "F", "W", "I", "B", "UP"]
```

Older projects scatter the same settings over `setup.py`, `setup.cfg`, `requirements-dev.txt`, `pytest.ini`, `.flake8`, `mypy.ini` and `tox.ini`. Consolidate when you touch them: one file to read is one file to review. Development tools are pinned exactly in `dev` because they are not shipped to users, and a new lint rule in a minor release should not break your build on a random Tuesday.

### 4.7 Code quality: ruff and mypy

**Linting** is static analysis for likely bugs and bad patterns; **formatting** rewrites code into one consistent layout so diffs show only real changes. **ruff** does both, very quickly, replacing the older combination of flake8, isort, pyupgrade and black:

```bash
ruff check .            # lint; exit 1 if anything is found
ruff check --fix .      # apply safe automatic fixes
ruff format .           # reformat files in place
ruff format --check .   # CI mode: exit 1 if any file would change
```

Rules are selected by code prefix. A sensible start for automation code is `E`, `W` (pycodestyle), `F` (pyflakes: undefined names, unused imports), `I` (import order), `B` (bugbear: likely bugs) and `UP` (pyupgrade: modern syntax). Two examples relevant to operations code: `E722` flags a bare `except:` that swallows `KeyboardInterrupt` and hides failures (C05-L08 and skill validation C05-SV1 test for it), and `B905` flags `zip()` without `strict=`, which silently drops items when two lists have different lengths, such as hosts and their check results.

Some fixes are **unsafe** (they may change behaviour) and ruff applies them only with `--unsafe-fixes`. Decide those by hand: for `zip(hosts, results)`, `strict=True` is almost always what you meant. Silence a rule for one line only with a reason: `# noqa: S603  # argv is a fixed list`.

**Type checking** with **mypy** reads the type hints you wrote (`def pct(used: int, total: int) -> float`) and reports calls and assignments that cannot be right, without running the code:

```text
m.py:4: error: Argument 1 to "pct" has incompatible type "str"; expected "int"  [arg-type]
```

That is the classic operations bug: a number read from an environment variable or a config file is a string. mypy only checks functions that have annotations (unless you configure `strict = true` or `check_untyped_defs = true`), so you can adopt it gradually: annotate the core modules first. Run it on the `src/` tree, and add stub packages such as `types-requests` (and `boto3-stubs` later) when a library ships without types. Python itself ignores the hints at run time; they are documentation that a tool can check.

### 4.8 pre-commit: the same checks, every commit, everywhere

**pre-commit** is a framework that installs a Git **hook** (`.git/hooks/pre-commit`), a script Git runs before recording each commit. It reads `.pre-commit-config.yaml`, downloads each listed tool at a pinned `rev` into its own cache, and runs them on the files being committed:

```yaml
repos:
  - repo: https://github.com/astral-sh/ruff-pre-commit
    rev: v0.17.4
    hooks:
      - id: ruff-check
        args: [--fix]
      - id: ruff-format
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v6.0.0
    hooks:
      - id: check-added-large-files
      - id: check-toml
      - id: end-of-file-fixer
```

```bash
uv run pre-commit install           # once per clone: writes .git/hooks/pre-commit
uv run pre-commit run --all-files   # run every hook on every file (do this after adding a hook)
```

If a hook fails or modifies a file, the commit is stopped; review the change, `git add` it and commit again. Hooks are a convenience for the author, not a guarantee: anyone can skip them with `git commit --no-verify` or never install them. The guarantee is **CI** (C11), which runs the same commands (`ruff check`, `ruff format --check`, `mypy`, `pytest`) on every push and blocks merging on failure. Keep the two in step by pinning the same versions: the `rev` in `.pre-commit-config.yaml` and the `ruff==` pin in `dev` should match. (Ruff's own hook id is `ruff-check`; older configurations use `ruff`, which still works as an alias.)

### 4.9 Supply-chain basics

Every `pip install` runs code written by strangers, often at install time. The basics, with depth in C21:

- **Pin and lock** so you install what you reviewed and tested, not whatever was published this morning.
- **Hashes** (`uv.lock` includes them; `pip install --require-hashes`) mean a file replaced on the index, or by a proxy, is refused.
- **Typosquatting:** attackers publish packages whose names are one keystroke from popular ones (`reqeusts`, `python-dateutils`). Copy package names from official documentation, check the PyPI page (maintainers, history, download counts), and review every new name in a lock-file diff.
- **Prefer fewer, well-maintained dependencies.** For a 200-line tool, the standard library often suffices.
- **Upgrade deliberately:** `uv lock --upgrade-package requests`, run the tests, review the lock diff, commit. Tools such as Dependabot or Renovate (C21) open those pull requests for you.

### Key terms

- **Interpreter:** the `python` executable that runs your code; `sys.executable` names it.
- **Virtual environment (venv):** a directory with `pyvenv.cfg` and its own `site-packages`, tied to one base interpreter.
- **`sys.prefix` / `sys.base_prefix`:** the active environment and the base installation; they differ inside a venv.
- **`site-packages`:** the directory where installed third-party packages live.
- **`sys.path`:** the ordered list of places searched by `import`; first match wins.
- **Shadowing:** a local file or directory hiding an installed module of the same name.
- **Transitive dependency:** a dependency of your dependency.
- **Lock file:** exact versions (and hashes) of every package in a tested environment (`uv.lock`, a compiled `requirements.lock`).
- **Constraints file:** version limits applied to packages if they are installed, without requesting them.
- **Linter / formatter / type checker:** static tools for likely bugs, consistent layout, and type mismatches (ruff, ruff format, mypy).
- **Git hook / pre-commit:** a script run by Git before a commit; the framework that manages such hooks.
- **Typosquatting:** publishing a malicious package under a name similar to a popular one.

## 5. Architecture and working principles

```mermaid
%% C05-D06 How Python resolves an import (sys.path and environments)
%% Used in: C05-L17. Alt text: A command starts an interpreter chosen by the shell's PATH or by an explicit path; the interpreter checks for pyvenv.cfg to decide whether it is in a virtual environment, builds sys.path from the script's directory or current directory, PYTHONPATH, the standard library and the environment's site-packages, and then searches those entries in order for the module, so a local file can shadow a library and a missing entry gives ModuleNotFoundError.
flowchart TD
    CMD["You type: python3 tool.py / python -m pytest / brewctl"] --> WHICH{"Which interpreter?"}
    WHICH -->|"bare name"| PATHS["Shell searches PATH left to right<br/>(activate puts .venv/bin first)"]
    WHICH -->|"absolute path or shebang"| ABS["That exact file, e.g. /srv/brewctl/.venv/bin/python"]
    PATHS --> START["Interpreter starts"]
    ABS --> START
    START --> CFG{"pyvenv.cfg next to it<br/>or one level up?"}
    CFG -->|"yes"| VENV["sys.prefix = the venv<br/>sys.base_prefix = base install<br/>site-packages = venv's own"]
    CFG -->|"no"| SYS["sys.prefix = base install<br/>site-packages = system or user"]
    VENV --> BUILD["Build sys.path in order"]
    SYS --> BUILD
    BUILD --> P0["1. script's directory (python tool.py)<br/>or current directory (python -m, -c, REPL)"]
    P0 --> P1["2. PYTHONPATH entries"]
    P1 --> P2["3. standard library (zip, lib, lib-dynload)"]
    P2 --> P3["4. site-packages (+ .pth files: editable installs)"]
    P3 --> IMP["import requests"]
    IMP --> CACHE{"Already in sys.modules?"}
    CACHE -->|"yes"| USE["Reuse that module object"]
    CACHE -->|"no"| SEARCH["Search sys.path entries in order;<br/>first match wins"]
    SEARCH -->|"./requests.py found in entry 1"| SHADOW["Local file shadows the library<br/>AttributeError: module 'requests' has no attribute ..."]
    SEARCH -->|"found in site-packages"| OK["The installed package is used"]
    SEARCH -->|"not found anywhere"| MNF["ModuleNotFoundError:<br/>wrong interpreter or not installed in this environment"]
```

*Figure C05-D06: from the command you type to the file Python imports.*

1. **The interpreter is chosen first.** A bare name (`python3`, `pytest`, `brewctl`) is looked up in `PATH`; an absolute path or a shebang line names the exact file. Activation only reorders `PATH`.
2. **The interpreter decides whether it is in a venv** by looking for `pyvenv.cfg`, and sets `sys.prefix` and its `site-packages` accordingly.
3. **`sys.path` is built** with the script or current directory first, then `PYTHONPATH`, the standard library and `site-packages` (plus `.pth` entries such as an editable install's `src/`).
4. **`import` checks the module cache**, then searches `sys.path` in order and takes the first match.
5. **Three outcomes:** the intended package; a local file that shadows it (`AttributeError` later); or nothing (`ModuleNotFoundError`, meaning wrong interpreter or not installed *in this environment*).

Diagnosis follows the same path in reverse: `sys.executable` (step 1), `sys.prefix` (step 2), `sys.path` (step 3), `module.__file__` (step 5).

**Alt text:** A command starts an interpreter chosen by the shell's PATH or by an explicit path; the interpreter checks for pyvenv.cfg to decide whether it is in a virtual environment, builds sys.path from the script's directory or current directory, PYTHONPATH, the standard library and the environment's site-packages, and then searches those entries in order for the module, so a local file can shadow a library and a missing entry gives ModuleNotFoundError.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The cron job and the other Python.** A report ran fine by hand because the engineer's shell had `~/.venvs/ops/bin` first in `PATH`. Cron's minimal `PATH` found `/usr/bin/python3`, which had no `requests`, and the job died every night with `ModuleNotFoundError` in a mail nobody read. The fix was the absolute venv interpreter path in the job (C05-L21).
- **The Friday release of a transitive dependency.** A deployment tool pinned its direct dependencies but not their dependencies. A new major version of a transitive HTTP library changed a default, and Monday's fresh CI image failed while every laptop still passed. A lock file and a weekly, reviewed upgrade pull request ended the surprises.
- **`yaml.py` in the scripts folder.** An engineer saved a quick experiment as `yaml.py` next to the team's config generator. The generator then failed with `module 'yaml' has no attribute 'safe_load'`, only when run from that folder. Renaming the file fixed it; a CI check now rejects top-level files named after dependencies.
- **Formatting wars ended by a tool.** Code reviews in an automation repository were half about quotes and line breaks. Adopting `ruff format` with a pre-commit hook and a CI check removed those comments overnight; reviews went back to logic.

## 7. Technical demonstration

Outputs were recorded on Windows 11 with CPython 3.13.17, uv 0.13.8, ruff 0.17.4 and mypy 2.4.1 (user-specific path prefixes shortened to `C:\work` and `C:\Python313`). On Ubuntu the commands are identical except `.venv/bin/python` instead of `.venv\Scripts\python.exe`; expected Linux paths are noted where they differ.

### 7.1 Inside a venv

```bash
python -m venv .venv
.venv/Scripts/python -c "import sys; print(sys.executable); print(sys.prefix); print(sys.base_prefix); print(sys.prefix != sys.base_prefix)"
cat .venv/pyvenv.cfg
```

```text
C:\work\demo17\.venv\Scripts\python.exe
C:\work\demo17\.venv
C:\Python313
True
home = C:\Python313
include-system-site-packages = false
version = 3.13.17
executable = C:\Python313\python.exe
command = C:\Python313\python.exe -m venv C:\work\demo17\.venv
```

On Ubuntu 24.04 the same commands print `/home/you/demo17/.venv/bin/python`, `/home/you/demo17/.venv`, `/usr` and `True`, and `pyvenv.cfg` says `home = /usr/bin` and `version = 3.12.3` (expected, not recorded here). Note that nothing was activated: running the venv's interpreter by path is enough. And the venv starts empty:

```bash
.venv/Scripts/python -c "import requests"
.venv/Scripts/python -m pip --version
```

```text
ModuleNotFoundError: No module named 'requests'
pip 26.2.2 from C:\work\demo17\.venv\Lib\site-packages\pip (python 3.13)
```

`pip --version` tells you which `site-packages` it will install into: the quickest wrong-interpreter check there is.

### 7.2 A local file shadows a library

In the lab's starting repository, somebody left a scratch file `requests.py` at the top level. Running the tests with `python -m pytest` from that directory:

```text
____________________ ERROR collecting tests/test_client.py ____________________
tests\test_client.py:2: in <module>
    import requests
requests.py:4: in <module>
    r = requests.get("http://127.0.0.1:3000/orders", timeout=5)
        ^^^^^^^^^^^^
E   AttributeError: module 'requests' has no attribute 'get' (consider renaming 'C:\work\w17\broken\requests.py' if it has the same name as a library you intended to import)
=========================== short test summary info ===========================
ERROR tests/test_client.py - AttributeError: module 'requests' has no attribu...
!!!!!!!!!!!!!!!!!!! Interrupted: 1 error during collection !!!!!!!!!!!!!!!!!!!!
```

Read the traceback top-down: the test imported `requests`, and the *next* frame is `requests.py:4` in the project directory, not `site-packages/requests/__init__.py`. The scratch file imported itself (it is first on `sys.path`), so `requests.get` does not exist yet. Delete or rename the file; the real package is found again.

Even ruff noticed: with `requests.py` present it classified `requests` as a *first-party* module and complained about import order in `tests/test_client.py` (`I001 Import block is un-sorted or un-formatted`, suggesting `import requests` be moved next to `from brewctl...`). A lint message that suggests something odd is sometimes a symptom of shadowing.

### 7.3 Lock, sync, and a stale lock

```bash
uv lock
uv sync --locked
```

```text
Resolved 25 packages in 5ms
```

The 25 packages are `brewctl`, `requests` and its four dependencies, and the dev group with *its* dependencies (pytest, pre-commit and theirs). The lock pins `urllib3` although `pyproject.toml` never mentions it:

```text
[[package]]
name = "urllib3"
version = "2.8.0"
source = { registry = "https://pypi.org/simple" }
sdist = { url = "https://files.pythonhosted.org/packages/.../urllib3-2.8.0.tar.gz", hash = "sha256:63bf2ead4c879426ebf22ef2a781eeb4aa3b4ae798a0435506f8687fd5bb9b63", size = 458972, upload-time = "2026-09-15T19:29:36.253Z" }
```

Syncing an environment created earlier from the unpinned `requirements.txt` showed the drift the lock removes (the tail of `uv sync --locked`'s output):

```text
 - ruff==0.17.5
 + ruff==0.17.4
```

Now add a dependency to `pyproject.toml` by hand without re-locking, and sync in CI mode:

```text
error: The lockfile at `uv.lock` needs to be updated, but `--locked` was provided.

hint: To update the lockfile, run `uv lock`.
```

This is the behaviour you want in CI and deployment: a stale lock is an error, not a silent re-resolution.

### 7.4 ruff and mypy on brewctl

```bash
uv run ruff check .
```

```text
B905 `zip()` without an explicit `strict=` parameter
  --> tests\test_cli.py:66:22
   |
66 |     for oid, code in zip((1, 2), codes):
   |                      ^^^^^^^^^^^^^^^^^^
help: Add explicit value for parameter `strict=`
note: This is an unsafe fix and may change runtime behavior
```

(trimmed). `ruff format --check .` reported `2 files would be reformatted`; `ruff format .` fixes both. mypy, run over the source tree, found a real type mix-up in the API client:

```bash
uv run --with mypy==2.4.1 mypy src
```

```text
src\brewctl\client.py:37: error: Incompatible types in assignment (expression has type "str", target has type "int")  [assignment]
Found 1 error in 1 file (checked 5 source files)
```

Line 36 builds `params = {"page": page}`, so mypy infers `dict[str, int]`; line 37 then stores the `status` string in it. Python does not mind at run time, but the declared intent is muddled. Annotating `params: dict[str, int | str] = {"page": page}` states what the dictionary really holds, and mypy is satisfied. `uv run --with` adds a tool for one run without adding it to the project.

### 7.5 Diagnosing which interpreter ran (Ubuntu 24.04)

These commands are for Linux; they were not run for this lesson (no Linux machine was available), so the output is the expected form:

```bash
which -a python3
python3 -c "import sys; print(sys.executable, sys.prefix)"
/srv/brewctl/.venv/bin/python -c "import brewctl, sys; print(brewctl.__file__, sys.prefix)"
```

```text
/usr/bin/python3
/bin/python3
/usr/bin/python3 /usr
/srv/brewctl/src/brewctl/__init__.py /srv/brewctl/.venv
```

`/bin` is a symlink to `/usr/bin` on Ubuntu, hence two matches for the same file. The system interpreter's prefix is `/usr`; the venv's is the venv directory, and `brewctl.__file__` shows the editable install pointing at `src/`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB17_Works_On_My_Machine/README.md`](../labs/LAB17_Works_On_My_Machine/README.md). Summary:

- **Starting state (broken):** a Git repository with `brewctl` 0.5.0 and a colleague's report. `./bootstrap.sh` creates a venv from an unpinned `requirements.txt`; the nightly job script runs whatever `python3` is first on `PATH` (`ModuleNotFoundError: No module named 'brewctl'`); a scratch `requests.py` shadows the library; there is no lock file and no pre-commit configuration, and ruff finds lint and format problems.
- **Your task:** diagnose each fault with the techniques of this lesson, then fix it **in the repository**: remove the shadowing file, make the job use the project's interpreter, lock all dependencies with `uv lock`, add `.pre-commit-config.yaml` with ruff hooks, fix lint, and make `./bootstrap.sh` the one command.
- **Validation:** `bash check.sh` inspects the committed tree, then clones it into an empty directory and runs `./bootstrap.sh` there (install from the lock, lint, tests), then the nightly job script. `check.sh` fails after `setup.sh` and passes after a correct fix.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `ModuleNotFoundError` for a package you installed | Installed for a different interpreter, or ran a different one | Compare `sys.executable` with `python -m pip --version`; use `python -m pip`; use the venv's absolute path |
| `ModuleNotFoundError` only from cron, systemd or CI | Their `PATH` has no venv | Absolute path to `.venv/bin/python` or the console script (C05-L21) |
| `AttributeError: module 'X' has no attribute 'Y'` | A local `X.py` or `X/` shadows the library, or wrong version | `python -c "import X; print(X.__file__)"`; rename the file; check the version |
| `error: externally-managed-environment` | `pip install` into the distribution's Python (PEP 668) | Use a venv, or `pipx`/`uv tool` for CLIs; do not use `--break-system-packages` |
| `bad interpreter: No such file or directory` from `.venv/bin/pip` | Venv moved or copied, or base Python removed/upgraded | Delete and recreate the venv; never commit it |
| `ResolutionImpossible` | Two requirements cannot both hold | Read "The conflict is caused by"; relax or update the odd pin |
| `uv sync --locked`: lockfile needs to be updated | `pyproject.toml` changed without `uv lock` | Run `uv lock`, review the diff, commit both |
| Tests pass locally, fail in CI with a new lint rule | Unpinned linter | Pin ruff in `dev` and in the pre-commit `rev` |
| Hook did not run | `pre-commit install` never run in this clone, or `--no-verify` | Install hooks; rely on CI as the real gate |
| `bash: ./bootstrap.sh: /usr/bin/env: 'bash\r'` | CRLF line endings from a Windows checkout | `.gitattributes` with `* text=auto eol=lf` |
| `mypy` errors in a library you did not write | Library has no type information | Install its `types-...` stubs, or `ignore_missing_imports` for that module only |

**Debugging procedure:** read the *first* error; then print `sys.executable`, `sys.prefix`, `sys.path` and `module.__file__` from the failing context (the cron job, the CI step, the colleague's shell), not from yours; compare `python -m pip freeze` or `uv pip list` between a working and a failing machine; reproduce from a fresh clone in an empty directory; fix in the repository and re-run from a fresh clone.

**Security notes:** never commit `.venv`, tokens or `.env` files; review new package names in every lock diff (typosquatting); prefer hash-checked installs (`uv sync --locked`, `pip install --require-hashes`); `curl ... | sh` installers run arbitrary code, so pin the version or install uv from PyPI with a pinned version.

## 10. Best practices

- **One venv per project**, created by a script, never committed, recreated rather than repaired.
- **Name the interpreter explicitly:** `python -m pip`, `python -m pytest`, absolute venv paths in jobs.
- **Ranges in `[project] dependencies`, exact versions in the lock**, and the lock committed.
- **`--locked` / `--require-hashes` in CI and deployment**, so stale or tampered dependencies fail loudly.
- **`src/` layout** and no top-level files named after modules.
- **`pyproject.toml` as the one configuration file** for build, dependencies and tools.
- **ruff check, ruff format, mypy and pytest** run by pre-commit locally and by CI as the gate, at the same pinned versions.
- **Upgrade deliberately** with a reviewed lock diff and a green test run.
- **One command from a clean clone** (`./bootstrap.sh`, `make check`, `uv sync --locked && uv run pytest`), documented in the README.

## 11. Knowledge check

1. **(Conceptual)** What exactly makes a directory a virtual environment, and what does `source .venv/bin/activate` add?
2. **(Multiple choice)** Inside a venv, which is true? a) `sys.prefix == sys.base_prefix` b) `sys.prefix` is the venv directory and `sys.base_prefix` the base installation c) the standard library is copied into the venv d) activation is required for imports to work
3. **(Output interpretation)** `python3 -m pip --version` prints `pip 24.0 from /usr/lib/python3/dist-packages/pip (python 3.12)`, but `which python3` prints `/home/ana/proj/.venv/bin/python3`. How can both be true, and what will `pip install requests` (bare) do?
4. **(Scenario)** `tests/test_yaml_render.py` fails with `AttributeError: module 'yaml' has no attribute 'safe_load'`, but only on Marco's laptop. Give the most likely cause and the one command that confirms it.
5. **(Practical)** Write the commands to add `httpx` to a uv-managed project, lock, install exactly the lock, and run the tests, as you would in CI.
6. **(Output interpretation)** Explain this message and propose a fix: `requests 2.34.2 depends on urllib3<3 and >=1.26` / `The user requested urllib3<1.21`.
7. **(Conceptual)** Why should `[project] dependencies` contain `requests>=2.32,<3` rather than `requests==2.34.2`, while the lock contains `2.34.2`?
8. **(Scenario)** A teammate commits with `--no-verify` to skip a slow hook, and the main branch now fails `ruff format --check`. What protects the main branch, and what would you change?

Answers with explanations: [`../exercises/L17_answers.md`](../exercises/L17_answers.md)

## 12. Practical assignment

**Make your own C05 repository reproducible.** Take the repository holding your course work (brewctl with its tests from C05-L16, or the lab's fixed copy) and:

1. Move all configuration into `pyproject.toml` (project metadata, dev dependency group with exact versions, pytest, ruff, mypy settings).
2. Lock with uv and commit `uv.lock`; delete any `requirements*.txt` that duplicates it, or generate `requirements.lock` from the lock with `uv export --format requirements-txt` for machines without uv.
3. Add `.pre-commit-config.yaml` with ruff check, ruff format and mypy (the `mirrors-mypy` hook, `rev: v2.4.1`) and fix everything they report.
4. Write `bootstrap.sh` (or a `Makefile` target) as the single command, and a README section "Setting up" with the exact command and the supported Python versions.
5. Write `docs/DIAGNOSE.md`: five commands that tell a colleague which interpreter, environment and package versions they are using, with one line each on what to look for.

**Acceptance criteria:**

- In an empty directory: `git clone <repo> && cd <repo> && ./bootstrap.sh` exits 0 on a machine (or container) that has never seen the project.
- `uv sync --locked` succeeds; changing a dependency in `pyproject.toml` without re-locking makes it fail.
- `pre-commit run --all-files` passes; mypy reports no errors on `src/`.
- `git ls-files` shows no `.venv`, no `*.pyc`, and no top-level file named after an imported module.

Hints (open only after a real attempt): [`../exercises/L17_hints.md`](../exercises/L17_hints.md) · Reference solution (open last): [`../exercises/L17_solution.md`](../exercises/L17_solution.md)

## 13. Lesson summary

- The shell picks an **interpreter** from `PATH` unless you give a path; `sys.executable` tells you which ran. Use `python -m pip` and `python -m pytest`.
- A **venv** is a directory with `pyvenv.cfg` and its own `site-packages`; `sys.prefix` points to it. **Activation is optional**; jobs use absolute paths. Never copy or commit a venv.
- **Imports** search `sys.path` in order: script or current directory, `PYTHONPATH`, standard library, `site-packages`. A local `requests.py` **shadows** the library; a missing package in *this* environment gives `ModuleNotFoundError`.
- **Ranges** in `pyproject.toml`, **exact versions and hashes in a lock** (`uv lock`, `pip-compile --generate-hashes`); install with `uv sync --locked` or `--require-hashes`.
- Read **conflicts** from the "conflict is caused by" lines and fix the odd pin.
- **ruff** lints and formats, **mypy** checks types, **pre-commit** runs them before each commit, and **CI** enforces them.
- **Supply chain:** lock, hash, check names for typosquatting, upgrade deliberately (depth in C21).

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): chapter 12, "Virtual Environments and Packages", and chapter 6 on modules and `sys.path`.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Metaprogramming" lecture covers dependency management, versioning and build systems in general terms.
- [Learn X in Y Minutes](https://learnxinyminutes.com/) (community): the TOML page is a quick reference for reading `pyproject.toml` and `uv.lock`.
