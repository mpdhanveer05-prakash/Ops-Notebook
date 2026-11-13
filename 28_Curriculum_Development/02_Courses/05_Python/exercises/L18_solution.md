# C05-L18 Packaging and distributing internal tools: reference solution

Verified on 2026-11-13 on Windows 11 with Git Bash, CPython 3.13.17, build 1.6.1, hatchling 1.33.0 and uv 0.13.8, starting from the `v1.0.0` repository that the LAB18 `solution.sh` produces.

## `src/brewctl/__main__.py`

```python
"""Allow `python -m brewctl` as well as the `brewctl` command."""

import sys

from brewctl.cli import main

sys.exit(main())
```

## `pyproject.toml` change

Only one line: `version = "1.1.0"`. `__init__.py` is untouched because it reads the version from the installed metadata.

```bash
git add -A
git commit -m "brewctl 1.1.0: python -m brewctl"
git tag -a v1.1.0 -m "brewctl 1.1.0"
```

## `release_check.sh`

```bash
#!/usr/bin/env bash
# Verify that the tag, pyproject.toml version, wheel name, wheel contents and installed version agree.
# Usage: bash release_check.sh        (run from the repository root, on the tagged commit)
set -euo pipefail
tag=$(git describe --tags --exact-match)           # fails if HEAD is not exactly on a tag
want=${tag#v}
declared=$(python - <<'PY'
import tomllib
print(tomllib.load(open("pyproject.toml", "rb"))["project"]["version"])
PY
)
[[ $declared == "$want" ]] || { echo "FAIL tag $tag but pyproject.toml says $declared"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
python -m build --outdir "$work/dist" . >/dev/null 2>&1
whl=$(ls "$work"/dist/*.whl)
[[ $(basename "$whl") == "brewctl-$want-py3-none-any.whl" ]] || { echo "FAIL wheel name $(basename "$whl")"; exit 1; }
names=$(python -c "import sys,zipfile; print('\n'.join(zipfile.ZipFile(sys.argv[1]).namelist()))" "$whl")
grep -qx 'brewctl/defaults.toml' <<<"$names" || { echo "FAIL defaults.toml missing from wheel"; exit 1; }
! grep -q '^tests/' <<<"$names" || { echo "FAIL tests/ shipped in wheel"; exit 1; }
export UV_TOOL_DIR=$work/tools UV_TOOL_BIN_DIR=$work/bin
uv tool install --quiet "$whl"
got=$("$work"/bin/brewctl --version | tr -d '\r')
[[ $got == "brewctl $want" ]] || { echo "FAIL installed tool reports '$got'"; exit 1; }
echo "PASS release $tag: pyproject, wheel, contents and installed version agree"
```

Observed:

```text
PASS release v1.1.0: pyproject, wheel, contents and installed version agree
```

After committing `version = "1.1.1"` and tagging `v1.1.2` the script prints, and exits 1:

```text
FAIL tag v1.1.2 but pyproject.toml says 1.1.1
```

In an environment where the package is installed, `python -m brewctl --version` prints `brewctl 1.1.0`.

## `RELEASING.md` (example)

```text
1. Update version in pyproject.toml and CHANGELOG.md; run the tests.
2. Commit, then: git tag -a vX.Y.Z -m "brewctl X.Y.Z"
3. Run: bash release_check.sh   (must print PASS)
4. CI builds the wheel and sdist from the tag and uploads both to the private index.
5. Never reuse a version: a fix is a new patch release.
Channel for the nightly CI job: a container image built from the released wheel. The job runs on
Kubernetes nodes without a guaranteed Python, so the image's baked-in Python and dependencies remove
that risk; the cost is a larger artifact than the wheel itself. Humans install the same wheel with
pipx from the private index.
```

## Marking notes

- **Release check (40 %):** all five conditions are tested, each with its own `FAIL` message; the build happens in a temporary directory; the script cleans up after itself; it exits non-zero on failure.
- **Mismatch demonstration (20 %):** the failing run is captured and names both versions.
- **Entry point and metadata (15 %):** `python -m brewctl --version` works; the version is stored only in `pyproject.toml`.
- **Channel reasoning (15 %):** names the channel and a concrete trade-off (size, Python on the target, upgrades, credentials).
- **Hygiene (10 %):** no secrets, no build outputs committed (`dist/` is ignored), tags are annotated.
- Common errors: grepping the version out of `pyproject.toml` instead of parsing it; comparing the tag with the version including the `v`; forgetting that `git describe` without `--exact-match` accepts commits after the tag; checking the working tree instead of a clean build; leaving `dist/` or a pipx environment behind.
