---
id: C05-L18
course: C05
module: C05-M5
title: Packaging and distributing internal tools
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L17]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "hatchling 1.33.0 and build 1.6.1", "pipx 1.18.16, uv 0.13.8", "twine 7.0.0 and pypiserver 2.4.3 (local index demonstration only)", "Git"]
diagrams: []
labs: [C05-LAB18]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Packaging and distributing internal tools

## 1. Lesson introduction

`brewctl` works. It has tests, a clean environment and a tidy interface. Now the platform team asks the question every internal tool eventually meets: "How do the other 40 engineers, and the CI runners, get it?" The current answer is a wiki page: clone the repository, create a virtual environment, `pip install requests`, remember to run `python -m brewctl.cli` from the right directory. Three people did it differently, one ended up on an old checkout and one has two copies that disagree about the default thresholds. Nobody can say which version produced last night's report.

**Packaging** is the discipline of turning source code into a versioned, installable artifact that anyone can install with one command and remove with one command, on a machine that has no copy of your repository. For a command-line tool it also means that typing `brewctl` just works, with its own dependencies kept apart from every other Python program on that machine.

This lesson takes `brewctl` from a flat directory of modules to a proper Python package: a `src/` layout, a `pyproject.toml` with a build backend, a console-script entry point, package data that travels with the code, a version that is stored once and visible at runtime, and a wheel you build, install with `pipx` or `uv tool` and run from a directory that has never seen your source. It finishes by comparing the realistic ways to hand a tool to colleagues (a private package index, a container image, a single-file zipapp) so you can choose with eyes open.

**The problem this lesson solves:** a tool that exists only as a source checkout cannot be installed, versioned, rolled back or audited; an installable, versioned package can.

## 2. Prerequisites

- Virtual environments, `pip`, `pyproject.toml` basics and `uv` from [C05-L17](L17_Environments_Dependencies_And_Code_Quality.md), including why `pip install` into the system Python is refused on current Ubuntu (PEP 668).
- The `brewctl` CLI from [C05-L15](L15_Command_Line_Tools_With_Argparse_And_Typer.md) and its tests from [C05-L16](L16_Testing_Automation_With_Pytest.md).
- Git basics: commits and annotated tags (C09 covers branching and release workflows in depth).

**Self-check:**
1. Why do you run `python -m pytest` instead of `pytest` when an environment might be confused?
2. What does `pip install -e .` do differently from `pip install .`?
3. What is in `sys.path` first when you run `python tool.py`, and what problem can that cause?

## 3. Learning objectives

After this lesson you will be able to:

1. **Package** a tool with `pyproject.toml`, a build backend and console-script entry points.
2. **Build** wheels and source distributions and install them in isolation with `pipx` or `uv tool`.
3. **Version** releases with semantic versioning and expose the version at runtime.
4. **Compare** distribution channels for internal tools: a private package index, a container image and a single-file zipapp.

## 4. Conceptual explanation

### 4.1 Vocabulary: package, distribution, wheel, sdist

Four words are used loosely, and mixing them up causes most confusion.

- A **module** is one `.py` file; a **(import) package** is a directory of modules you `import`, such as `brewctl`.
- A **distribution** (or "project") is what you install and version: `brewctl` 1.0.0. One distribution usually contains one import package, but the distribution name (`pip install brewctl`) and the import name (`import brewctl`) are separate things that happen to match here.
- A **wheel** (`.whl`) is a built distribution: a zip file whose contents are copied almost directly into `site-packages` when installed. Installing a wheel runs no build code.
- An **sdist** (source distribution, `.tar.gz`) is an archive of the source plus metadata. Installing one first builds a wheel from it, so it needs the build backend and runs the project's build step.

Why both? The **wheel** is what you install; the **sdist** is what you keep, so that someone can rebuild the wheel for another platform or audit what was built from. Public projects publish both.

### 4.2 The src layout and package data

Compare two ways to arrange `brewctl`:

```text
flat layout                      src layout
brewctl/                         src/
  __init__.py                      brewctl/
  cli.py                             __init__.py  cli.py  ...
tests/                           tests/
pyproject.toml                   pyproject.toml
```

In the flat layout, running `pytest` or `python -c "import brewctl"` from the project root imports the package straight from the working directory, because the current directory is on `sys.path` (C05-L17, diagram C05-D06). Tests pass even if the *installed* package would be broken, for example when `pyproject.toml` forgets to include a data file. In the **src layout** the package is not importable from the root, so the tests can only import it after it is installed (normally `pip install -e .`), which is exactly what your users will have. It catches "works on my machine" packaging errors early.

**Package data** means non-code files that must travel with the package, such as `brewctl/defaults.toml` with the default thresholds. Code must find them through the package, never through a relative path from the current directory:

```python
from importlib.resources import files
text = files("brewctl").joinpath("defaults.toml").read_text(encoding="utf-8")
```

This works from a source tree, from an installed wheel and even from a zip file, while `open("defaults.toml")` works only if the user happens to stand in the right directory. Whether the build backend copies the file into the wheel depends on the backend's rules, so **always check the wheel's contents**, as the lab does.

### 4.3 pyproject.toml: three tables you need

`pyproject.toml` (the standard configuration file for Python projects, defined by PEPs 517, 518 and 621) has three tables for packaging:

```toml
[build-system]                       # how to build: which backend, pinned
requires = ["hatchling==1.33.0"]
build-backend = "hatchling.build"

[project]                            # what the distribution is: metadata
name = "brewctl"
version = "1.0.0"
description = "Command-line operations tool for Brewbase"
readme = "README.md"
requires-python = ">=3.12"
license = "MIT"
authors = [{ name = "Brewbase operations team" }]
dependencies = ["requests>=2.32,<3"]

[project.scripts]                    # console-script entry points
brewctl = "brewctl.cli:main"
```

- **`[build-system]`** names the **build backend**, the program that turns source into a wheel and sdist. Common choices: **hatchling** (used in the lab), **setuptools** (the oldest, still very common), **flit-core**, **pdm-backend** and uv's own `uv_build`. They all read the same `[project]` table, so the choice mostly affects how you configure *what files are included*. Pin the backend version for reproducible builds, as the lab does.
- **`[project]`** holds the metadata: the name, the version, the Python versions you support and the runtime `dependencies`. Use ranges that express compatibility (`>=2.32,<3`), not exact pins, in a library or tool that other things might share an environment with; exact pins belong in a lock file (C05-L17).
- **`[project.scripts]`** declares an **entry point**: `brewctl = "brewctl.cli:main"` means "create a command named `brewctl` that imports `brewctl.cli` and calls `main()`, and exits with whatever it returns". The installer generates the small launcher script for the platform (a file in `bin/` on Linux and macOS, an `.exe` on Windows). Because `brewctl.cli.main(argv=None) -> int` returns the exit code, the launcher turns that return value into the process exit status: your exit-code contract from C05-L15 survives installation.

Everything else (`[tool.pytest.ini_options]`, `[tool.ruff]`) is configuration for other tools living in the same file.

### 4.4 Building: frontends and backends

Two roles are separate:

- A **build frontend** is the command you run: `python -m build` (from the `build` package, the PyPA reference frontend) or `uv build`. It creates an isolated temporary environment, installs the backend listed in `requires`, and asks it to build.
- The **build backend** (`hatchling.build`) does the actual work.

Both frontends run the same two steps and produce `dist/brewctl-1.0.0.tar.gz` and `dist/brewctl-1.0.0-py3-none-any.whl`. Because the build happens in a clean environment, a missing declaration cannot be hidden by something that happens to be installed on your laptop.

### 4.5 Reading a wheel's file name

`brewctl-1.0.0-py3-none-any.whl` is five fields separated by dashes: **name**, **version**, **Python tag** (`py3`: any Python 3), **ABI tag** (`none`: no compiled extension) and **platform tag** (`any`: any operating system). A **pure-Python wheel** ends in `py3-none-any`: one file works everywhere Python 3 does. A package with compiled code produces a wheel such as `cp313-cp313-manylinux_2_28_x86_64`, built once per Python version and platform. `brewctl` itself is pure Python, but note that its dependencies may not be: when you install it, `pip` picks the matching wheel for each dependency (for example `charset-normalizer` ships compiled wheels for common platforms).

### 4.6 Installing a tool in isolation: pipx and uv tool

You do not want `brewctl`'s dependencies in the same environment as every other program on the machine, and on current Linux distributions you are not allowed to install into the system Python (PEP 668). Both `pipx` and `uv tool` solve this the same way: **one private virtual environment per application**, plus a link of the application's entry-point scripts into a directory on `PATH`.

```bash
pipx install ./brewctl-1.0.0-py3-none-any.whl      # or: uv tool install ./brewctl-1.0.0-py3-none-any.whl
brewctl --version
pipx upgrade brewctl      # uv: uv tool upgrade brewctl
pipx uninstall brewctl    # uv: uv tool uninstall brewctl
```

`pipx` places environments under `PIPX_HOME` and launcher links under `PIPX_BIN_DIR` (by default `~/.local/bin` on Linux, which must be on `PATH`: `pipx ensurepath` fixes that); the uv equivalents are `UV_TOOL_DIR` and `UV_TOOL_BIN_DIR`. The lab sets those variables to empty temporary directories to simulate a fresh machine without touching your own tools. Use `pip install` into a project's virtual environment when the package is a *library* your code imports; use `pipx` or `uv tool` when it is an *application* you run.

### 4.7 Versioning: semantic versions and one source of truth

**Semantic versioning** (semver) writes versions as `MAJOR.MINOR.PATCH`. The rules, in your own tool's terms:

| Increment | When | `brewctl` examples |
|---|---|---|
| **PATCH** (1.0.0 to 1.0.1) | Bug fix, no interface change | Fix an off-by-one in a threshold |
| **MINOR** (1.0.1 to 1.1.0) | New backwards-compatible feature | Add `logs errors`; add the `--timeout` option |
| **MAJOR** (1.1.0 to 2.0.0) | Breaking change | Rename a JSON key; change an exit code's meaning; remove an option |

For a CLI the "public API" is more than function names: **options, output formats, JSON keys and exit codes** are all part of it, because other scripts depend on them (C05-L15). Versions below 1.0.0 (`0.x`) signal "anything may change"; moving to 1.0.0 is a promise.

Python's own version syntax, PEP 440, is similar but not identical: pre-releases are written `1.1.0rc1`, `1.1.0a1` or `1.1.0.dev3`, not `1.1.0-rc.1` (pip accepts and normalises the dash form, but build tools may warn). Pip never installs a pre-release unless asked (`--pre`) or unless it is the only way to satisfy a request.

Where does the number live? **In exactly one place**, `pyproject.toml`'s `version`, because the build copies it into the wheel's metadata. At runtime the code reads it back from the installed metadata instead of keeping a second copy:

```python
from importlib.metadata import PackageNotFoundError, version

try:
    __version__ = version("brewctl")           # reads the installed package's metadata
except PackageNotFoundError:                   # running from a source tree that was never installed
    __version__ = "0.0.0+unknown"
```

A hand-maintained `__version__ = "1.0.0"` in `__init__.py` next to `version = "1.0.0"` in `pyproject.toml` will, sooner or later, disagree. The remaining question is the link to Git: **a release is a Git tag** (`git tag -a v1.0.0 -m "brewctl 1.0.0"`) on the commit you built. Your release process (C09 and C11) should fail if the tag and the `pyproject.toml` version differ; the lab's `check.sh` does exactly that. Some build plugins (for example `hatch-vcs` or `setuptools-scm`) derive the version from the tag instead; they are worth knowing about, but this lesson keeps the simpler explicit version.

### 4.8 Distribution channels for internal tools

A built wheel is only useful if people can get it. Four channels are realistic inside a company:

1. **A private package index.** A server that speaks the same protocol as PyPI, so `pip` and `uv` work unchanged. In a DevOps team this is usually a repository manager such as **Nexus Repository** (C11) in three roles: a *hosted* repository for your own wheels, a *proxy* of public PyPI (cached, scannable) and a *group* that presents both under one URL. Developers and CI install with `pip install brewctl` after one configuration line. You publish with `twine upload` (or `uv publish`) using a token with write access. Benefits: versions, rollback (`pip install brewctl==1.0.0`), one source of truth, dependency resolution, access control and an audit trail. Costs: someone runs the server, and clients need credentials.
2. **A container image** (C12). The tool, its Python and its dependencies in one image: `docker run registry.example.test/brewctl:1.0.0 logs report ...`. Benefits: no Python version or dependency issues on the host, perfect for CI runners and Kubernetes jobs. Costs: much larger than a wheel, needs a container runtime, awkward for interactive daily use.
3. **A zipapp** (`python -m zipapp`): one executable `.pyz` file containing the code and pure-Python dependencies; you copy it and run `python brewctl.pyz`. Benefits: no installation, easy to attach to a ticket or an Ansible task. Costs: the target must already have a compatible Python; dependencies with compiled code are platform-specific and cannot be loaded from inside a zip; no automatic upgrades; and no isolation guarantees.
4. **Direct from Git or a file share:** `pipx install git+https://git.example.test/platform/brewctl.git@v1.0.0` or `pip install --no-index --find-links /mnt/wheels brewctl`. Fine for a small team or an air-gapped host; weaker than an index because there is no search, no access policy per package and the build happens on the user's machine for a Git install.

| Channel | Install command | Python needed on target | Dependencies handled | Upgrades and rollback | Best for |
|---|---|---|---|---|---|
| Private index | `pipx install brewctl` | yes | yes, resolved | easy, by version | The default for tools used by many people and pipelines |
| Container image | `docker run ...` | no | baked in | by image tag | CI jobs, scheduled jobs, Kubernetes |
| Zipapp | `python brewctl.pyz` | yes, compatible | bundled (pure Python only) | manual copy | A single helper on a few hosts |
| Git or file share | `pipx install git+https://...@v1.0.0` or `--find-links` | yes | resolved at install | by tag or file | Small teams, air-gapped hosts |

**Security notes for indexes.** Do not use `--extra-index-url` to add your private index next to public PyPI: pip considers every index equally and installs the *highest version number it finds anywhere*, so anyone who publishes a package called `brewctl` with version `99.0` on the public index can hijack your installs (a *dependency confusion* attack). Point clients at **one** index (your group repository that proxies PyPI) with `--index-url`, and reserve internal names. Never put the upload token in `pyproject.toml` or the repository; supply credentials through a `~/.netrc` file, environment variables or the CI system's secret store, and prefer short-lived or read-only tokens for installation.

## 5. Architecture and working principles

The life of a release, from source to a running command, in seven stages:

1. **Source and tag.** `pyproject.toml` says `version = "1.0.0"`; the commit is tagged `v1.0.0`.
2. **Build.** `python -m build` creates an isolated environment, installs `hatchling==1.33.0`, builds an sdist, then builds the wheel *from the sdist* (so a broken sdist is found immediately).
3. **Artifacts.** `dist/brewctl-1.0.0.tar.gz` and `dist/brewctl-1.0.0-py3-none-any.whl`. The wheel contains the package files, the dist-info metadata and `entry_points.txt`. In CI, these two files are what you archive and promote, never rebuilt per environment.
4. **Publish.** `twine upload` (or `uv publish`) sends both files to the index, which records the version immutably: you cannot replace 1.0.0, so a fix is 1.0.1.
5. **Install.** `pipx install brewctl` (on the user's machine) asks the index for the newest version, downloads the wheel, creates a private virtual environment, installs the wheel and its dependencies (resolved by pip), and links `brewctl` into the `bin` directory.
6. **Run.** The generated launcher starts the environment's Python, imports `brewctl.cli`, calls `main()` and passes the returned integer to `sys.exit`.
7. **Report.** `brewctl --version` reads the version from the installed metadata: the answer to "which version produced last night's report?" is now one command.

Two properties follow from this design. **Reproducibility:** one tag produces one set of artifacts, so what you tested is what is installed. **Isolation:** the tool's environment is separate from the system and from other tools, so upgrading `brewctl`'s `requests` cannot break `ansible` on the same machine.

## 6. Real-world engineering examples

- **The wiki-page installer.** A team's "install" instructions were eleven steps. Two engineers ran a six-month-old checkout and reported different error rates for the same log. After packaging, `pipx install brewctl` replaced the wiki page and `brewctl --version` went into every incident template. (An illustrative scenario, typical of teams without a distribution channel.)
- **The missing data file.** The default thresholds file `defaults.toml` was read with `open("defaults.toml")`. It worked in the repository and failed on every installed copy with `FileNotFoundError`. Moving to `importlib.resources` and checking the wheel's file list in CI fixed it permanently.
- **The version that lied.** A release was tagged `v2.3.0` but `pyproject.toml` still said `2.2.9`, so the index received a file named 2.2.9, which already existed, and the upload was rejected. A CI step comparing tag and metadata (like the lab's check) turned a confusing failure into a one-line message.
- **Container for the scheduled job, wheel for the humans.** The same wheel is installed with `pipx` by engineers and copied into a slim container image for the nightly Kubernetes job. One artifact, two channels.

## 7. Technical demonstration

Recorded on Windows 11 with Git Bash, CPython 3.13.17, build 1.6.1, hatchling 1.33.0, pipx 1.18.16, uv 0.13.8, twine 7.0.0 and pypiserver 2.4.3, using the LAB18 starter and solution (user-specific paths shortened). Commands are the same on Ubuntu 24.04; the generated launcher is `brewctl` there and `brewctl.exe` on Windows.

### 7.1 The flat layout cannot even be built

The starter's `pyproject.toml` has no `[build-system]` table, so the build falls back to setuptools, which refuses to guess:

```bash
python -m build --wheel .
```

```text
* Creating isolated environment: venv+pip...
* Installing packages in isolated environment:
  - setuptools >= 40.8.0
* Getting build dependencies for wheel...
error: Multiple top-level packages discovered in a flat-layout: ['data', 'brewctl'].

To avoid accidental inclusion of unwanted files or directories,
setuptools will not proceed with this build.
...
ERROR Backend subprocess exited when trying to invoke get_requires_for_build_wheel
```

The folder `data/` (sample log) sits next to the package, so automatic discovery sees two "packages". The src layout removes the ambiguity: only what is under `src/` is a candidate.

### 7.2 Build the release

After `git mv brewctl src/brewctl`, replacing `pyproject.toml` with the one in section 4.3, making `__version__` read the metadata and tagging the commit:

```bash
git describe --tags
python -m build --outdir dist .
ls dist
```

```text
v1.0.0
* Creating isolated environment: venv+pip...
* Installing packages in isolated environment:
  - hatchling==1.33.0
* Getting build dependencies for sdist...
* Building sdist...
* Building wheel from sdist
...
* Building wheel...
brewctl-1.0.0-py3-none-any.whl
brewctl-1.0.0.tar.gz
```

Note `Building wheel from sdist`: the wheel is built from the archive you would publish.

### 7.3 What is inside the wheel and the sdist

```bash
python - <<'EOF'
import zipfile, glob
z = zipfile.ZipFile(glob.glob("dist/*.whl")[0])
for i in z.infolist():
    print(i.file_size, i.filename)
print(z.read("brewctl-1.0.0.dist-info/entry_points.txt").decode())
print(z.read("brewctl-1.0.0.dist-info/WHEEL").decode())
EOF
```

```text
327 brewctl/__init__.py
3995 brewctl/cli.py
2114 brewctl/client.py
131 brewctl/defaults.toml
1372 brewctl/logparse.py
489 brewctl/thresholds.py
710 brewctl-1.0.0.dist-info/METADATA
87 brewctl-1.0.0.dist-info/WHEEL
45 brewctl-1.0.0.dist-info/entry_points.txt
750 brewctl-1.0.0.dist-info/RECORD

[console_scripts]
brewctl = brewctl.cli:main

Wheel-Version: 1.0
Generator: hatchling 1.33.0
Root-Is-Purelib: true
Tag: py3-none-any
```

Three things to check on every release: `brewctl/defaults.toml` is present (package data was included), the entry point is declared, and there is no `tests/` directory in the wheel. The sdist, by contrast, contains the tests, the sample `data/access.log`, `README.md` and `pyproject.toml`, so that the project can be rebuilt and tested from it. `RECORD` lists every installed file with its hash; it is how `pip uninstall` knows what to remove.

### 7.4 Install in isolation and run from anywhere

```bash
export PIPX_HOME=/tmp/dp/pipx PIPX_BIN_DIR=/tmp/dp/bin     # an empty "fresh machine"
pipx install dist/brewctl-1.0.0-py3-none-any.whl
/tmp/dp/bin/brewctl --version
```

```text
  installed package brewctl 1.0.0, installed using Python 3.13.17
  These apps are now available
    - brewctl.exe
brewctl 1.0.0
```

(`brewctl.exe` is the Windows spelling of the launcher.) The same with uv, which also resolves and installs the dependencies in its own private environment:

```bash
uv tool install dist/brewctl-1.0.0-py3-none-any.whl
```

```text
 + charset-normalizer==3.5.2
 + idna==3.20
 + requests==2.34.2
 + urllib3==2.8.0
Installed 1 executable: brewctl
```

`uv build` produces the same two files as `python -m build` (`brewctl-1.0.0.tar.gz` and `brewctl-1.0.0-py3-none-any.whl`), so either frontend can be used in a pipeline.

### 7.5 A zipapp, and its limits

```bash
pip install --target za .                      # the package and its dependencies, as plain files
python -m zipapp za -m "brewctl.cli:main" -o brewctl.pyz
python brewctl.pyz --version
ls -l brewctl.pyz
find za -name "*.pyd" -o -name "*.so"
```

```text
brewctl 1.0.0
-rwxr-xr-x 1 user group 2991353 Nov 13 10:40 brewctl.pyz
za/charset_normalizer/cd.cp313-win_amd64.pyd
za/charset_normalizer/md.cp313-win_amd64.pyd
```

It runs, `--version` works through the bundled `.dist-info`, and the file is about 3 MB. But look at the last two lines: `charset-normalizer`, a dependency of `requests`, brought *compiled* modules built for CPython 3.13 on 64-bit Windows. Python cannot load compiled extensions from inside a zip file, and the archive is only valid for the platform it was built on. Here the archive still ran, because those compiled parts are optional speedups, but a different dependency might not be so forgiving. Build a zipapp per platform and Python version, or keep it for pure-Python tools. (On Linux add `-p "/usr/bin/env python3"` so that the file starts with a shebang line and can be executed directly.)

### 7.6 A private index, locally

`pypiserver` is a tiny stand-in for Nexus, enough to rehearse the commands without a server to administer (authentication switched off with `-a . -P .`; never do that on a real network):

```bash
pypi-server run -p 8081 -a . -P . pkgs &
twine upload --repository-url http://127.0.0.1:8081 -u u -p p dist/*
python -m venv cv
cv/bin/python -m pip install --index-url http://127.0.0.1:8081/simple/ \
  --extra-index-url https://pypi.org/simple brewctl
cv/bin/brewctl --version
```

```text
Uploading distributions to http://127.0.0.1:8081
Uploading brewctl-1.0.0-py3-none-any.whl
Uploading brewctl-1.0.0.tar.gz
brewctl 1.0.0
```

The `--extra-index-url` here is only so that `requests` can come from public PyPI on a machine without a proxying group repository; section 4.8 explains why a real setup should use one index that proxies PyPI instead. Offline distribution works too:

```bash
python -m pip install --no-index --find-links ./dist brewctl==1.0.0
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB18_Ship_Brewctl_As_An_Installable_Package/README.md`](../labs/LAB18_Ship_Brewctl_As_An_Installable_Package/README.md). Summary:

- **Starting state:** `setup.sh` creates `~/c05-lab18/brewctl`, a Git repository holding `brewctl` 0.5.0 in the flat layout (a `brewctl/` directory next to `tests/` and `data/`, no build system, not installable), plus a tools environment with `build` and `pipx`.
- **Your task:** move the package under `src/`, write a `pyproject.toml` with hatchling and a `[project.scripts]` entry point, make `__version__` come from the installed metadata, set the version to `1.0.0`, commit, tag `v1.0.0` and build a wheel and an sdist.
- **Validation:** `bash check.sh` builds from the tagged commit in a clean clone, verifies the file names, the package data, the entry point and that tests are not shipped, installs the wheel with `pipx` into an empty `PIPX_HOME`, and runs `brewctl --version` and a log report from a directory that has no source tree. The reported version must equal the tag.
- **Stretch (manual):** publish to a local package index container and install from it.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `error: Multiple top-level packages discovered in a flat-layout` | No `[build-system]`, so setuptools guesses; several top-level folders | Use the src layout and declare the backend |
| `ModuleNotFoundError: No module named 'brewctl'` after `pip install` of a wheel | The wheel does not contain the package (wrong `packages` setting) | List the wheel (`python -m zipfile -l dist/*.whl`); set `[tool.hatch.build.targets.wheel] packages = ["src/brewctl"]` |
| `FileNotFoundError: ... defaults.toml` only on installed copies | Data read by relative path, or not included in the wheel | `importlib.resources.files("brewctl")`; inspect the wheel's file list |
| `brewctl: command not found` after `pipx install` | The pipx bin directory is not on `PATH` | `pipx ensurepath`, then open a new shell; or run the full path |
| `brewctl --version` shows `0.0.0+unknown` | Running from a source tree where the package was never installed | `pip install -e .` in a venv, or run the installed tool |
| `brewctl --version` prints the old number after a release | Version hard-coded in `__init__.py`, or the old wheel is still installed | Read it with `importlib.metadata`; `pipx upgrade` or `pipx install --force` |
| `error: externally-managed-environment` | `pip install` into the OS Python (PEP 668) | Use a venv, or `pipx` / `uv tool` for applications |
| Upload rejected: `File already exists` (HTTP 400 or 409) | Index versions are immutable | Bump the version (1.0.1) and rebuild; never reuse a version |
| `No matching distribution found for brewctl` from the private index | Wrong URL (`/simple/` path), no credentials, or the name is different | Check `pip config list`, try `curl <index>/simple/brewctl/`, check the spelling and the credentials |
| Wheel named `brewctl-1.0.0-cp313-...` instead of `py3-none-any` | Compiled code or a build option made it platform-specific | Only legitimate for compiled packages; check the build configuration |
| Build works locally, fails in CI with `hatchling` not found | Backend not pinned or network blocked | Pin `requires = ["hatchling==1.33.0"]`; point CI at the index mirror |

**Debugging a package:** list what is inside (`python -m zipfile -l dist/*.whl`, `tar tzf dist/*.tar.gz`); read `METADATA` and `entry_points.txt`; install the wheel into a throwaway venv and run `python -c "import brewctl, sys; print(brewctl.__file__)"` to confirm it came from `site-packages` and not from your working directory; use `pip show -f brewctl` to see every installed file; `pip install -v` shows where pip downloaded from.

**Security notes:** pin the build backend; do not use `--extra-index-url` to mix private and public indexes (dependency confusion, section 4.8); keep publish tokens out of the repository and out of `pyproject.toml`; use read-only credentials for installs; never publish an internal tool to the public PyPI by accident (a private index that is the only upload target prevents that; PyPI also accepts the name unless it is taken, so reserve internal names).

## 10. Best practices

- **Use the src layout** and test the installed package, not the working directory.
- **One source of truth for the version** (`pyproject.toml`); read it at runtime with `importlib.metadata.version`. A release is a signed or annotated tag that CI checks against that version.
- **Pin the build backend,** use dependency *ranges* in `[project]` and a lock file for deployments (C05-L17).
- **Ship data as package data** and read it with `importlib.resources`.
- **Inspect the wheel on every release:** data file present, entry point declared, tests absent, name `py3-none-any` for pure Python.
- **Treat options, JSON keys and exit codes as the public API** when choosing the next version number; write a changelog.
- **Install applications with `pipx` or `uv tool`,** libraries with `pip` into a project environment.
- **Publish immutable artifacts once;** promote the same files through environments instead of rebuilding.
- **Prefer one index (a proxying group repository)** over mixing indexes; keep credentials out of files in the repository.
- **Choose the channel by who runs it:** index for people and pipelines, container for jobs, zipapp for a single helper on a few hosts.

## 11. Knowledge check

1. **(Multiple choice)** Which file name is a pure-Python wheel of `brewctl` 1.2.0? a) `brewctl-1.2.0.tar.gz` b) `brewctl-1.2.0-py3-none-any.whl` c) `brewctl-1.2.0-cp313-cp313-win_amd64.whl` d) `brewctl_1.2.0.whl`
2. **(Conceptual)** What is the difference between a wheel and an sdist, and why does a release usually publish both?
3. **(Output interpretation)** `python -m build` fails with `error: Multiple top-level packages discovered in a flat-layout: ['data', 'brewctl']`. What is happening and what are the two fixes?
4. **(Practical)** Write the `[project.scripts]` table that creates a command `brewctl` calling `main()` in `brewctl/cli.py`, and explain how the exit code of `main()` reaches the shell.
5. **(Scenario)** After `pipx install`, `brewctl logs report access.log` fails with `FileNotFoundError: defaults.toml`, but it works in the repository. Give two causes and how you would find out which applies.
6. **(Decision)** `brewctl` adds a new subcommand and renames the JSON key `error_rate_pct` to `error_rate`. Which part of the version changes, from 1.4.2, and why?
7. **(Practical)** Write the Python that returns the installed version of `brewctl` and falls back sensibly when the package is not installed.
8. **(Scenario)** A release was tagged `v1.3.0`, but the index rejected the upload with "File already exists". What most likely went wrong, and how do you recover?
9. **(Decision)** Compare a private index, a container image and a zipapp for (a) 40 engineers' laptops, (b) a nightly Kubernetes job, (c) a helper script used once on three legacy servers.
10. **(Conceptual)** Why is `--extra-index-url https://pypi.org/simple` next to a private index a security risk?

Answers with explanations: [`../exercises/L18_answers.md`](../exercises/L18_answers.md)

## 12. Practical assignment

**Cut release 1.1.0 and prove it.** Starting from your finished `v1.0.0` repository from the lab:

1. Add `src/brewctl/__main__.py` so that `python -m brewctl --version` works, bump the version to `1.1.0` in `pyproject.toml` only, commit and create the annotated tag `v1.1.0`.
2. Write `release_check.sh` that, run on the tagged commit, exits non-zero with a clear `FAIL` message unless all of these hold: the commit is exactly on a tag; the tag (without the leading `v`) equals the version declared in `pyproject.toml`; a wheel named `brewctl-<version>-py3-none-any.whl` builds; the wheel contains `brewctl/defaults.toml` and no `tests/`; and a fresh `pipx` or `uv tool` install of that wheel reports `brewctl <version>`.
3. Show that the script catches a mistake: commit a `pyproject.toml` whose version differs from a new tag and capture the `FAIL` line.
4. In `RELEASING.md`, write at most 10 lines: the release steps, and which channel (index, container or zipapp) you would use for the nightly CI job and why.

**Acceptance criteria:** `bash release_check.sh` prints a `PASS` line on `v1.1.0` and exits 0; the deliberate mismatch exits non-zero with a message naming both versions; `python -m brewctl --version` prints `brewctl 1.1.0` in an environment where the package is installed; no secrets in any file; `RELEASING.md` gives a reason that mentions at least one trade-off from section 4.8.

Hints (open only after a real attempt): [`../exercises/L18_hints.md`](../exercises/L18_hints.md) · Reference solution (open last): [`../exercises/L18_solution.md`](../exercises/L18_solution.md)

## 13. Lesson summary

- **Packaging** turns source into a versioned artifact installable with one command on a machine without your repository.
- Use the **src layout** so tests exercise the installed package; ship data as **package data** and read it with `importlib.resources`.
- `pyproject.toml`: **`[build-system]`** (pinned backend such as hatchling), **`[project]`** (name, version, `requires-python`, dependency ranges), **`[project.scripts]`** (console entry points; `main()`'s return value is the exit code).
- **`python -m build`** or **`uv build`** produce a **wheel** (what gets installed) and an **sdist** (the source archive); a pure-Python wheel is `py3-none-any`.
- Install applications in isolation with **`pipx`** or **`uv tool`**; they create one private environment per tool.
- **Semantic versioning** applied to a CLI: options, output formats, JSON keys and exit codes are the API. Store the version once and read it with **`importlib.metadata.version`**; tag the release and verify the tag against the metadata.
- **Channels:** a private index (Nexus-style hosted, proxy and group repositories) is the default; a container image suits jobs; a zipapp suits one helper and is limited by compiled dependencies; a single index beats `--extra-index-url`.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): chapter 12, "Virtual Environments and Packages", and chapter 6 on modules and packages.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Metaprogramming" lecture covers build systems, dependency management and versioning in general terms.
- [Learn X in Y Minutes](https://learnxinyminutes.com/) (community): the TOML page is a fast reference for reading and writing `pyproject.toml`.
