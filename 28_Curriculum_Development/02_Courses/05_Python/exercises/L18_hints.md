# C05-L18 Packaging and distributing internal tools: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: python -m brewctl</summary>

`python -m brewctl` runs the file `brewctl/__main__.py`. It needs only three lines: import `main` from `brewctl.cli`, import `sys`, and call `sys.exit(main())`. Put it in `src/brewctl/` next to `__init__.py`. Install the package (`pip install -e .` in a venv) before trying it, because in the src layout the package is not importable from the repository root.
</details>

<details>
<summary>Hint 2: exactly on a tag</summary>

`git describe --tags --exact-match` prints the tag only if `HEAD` is exactly that tagged commit, and fails otherwise. With `set -e` that failure stops the script, which is what you want, but add your own `FAIL` message so the reason is visible. Strip the leading `v` with `${tag#v}`.
</details>

<details>
<summary>Hint 3: reading the declared version</summary>

Python 3.11 and newer can parse TOML: `python -c "import tomllib; print(tomllib.load(open('pyproject.toml','rb'))['project']['version'])"`. Do not grep for `version =`: a dependency or tool table could contain the same word.
</details>

<details>
<summary>Hint 4: inspecting the wheel</summary>

Build into a temporary directory (`mktemp -d`) so nothing is left in the repository: `python -m build --outdir "$work/dist" .`. List the wheel with `python -c "import sys, zipfile; print('
'.join(zipfile.ZipFile(sys.argv[1]).namelist()))" file.whl` and test with `grep -qx 'brewctl/defaults.toml'` (match the whole line) and `grep -q '^tests/'`.
</details>

<details>
<summary>Hint 5: a fresh install</summary>

Set `UV_TOOL_DIR` and `UV_TOOL_BIN_DIR` (or `PIPX_HOME` and `PIPX_BIN_DIR`) to subdirectories of the temporary directory, install the wheel, and run the launcher by its full path in the bin directory. On Windows the launcher is `brewctl.exe`; strip a trailing carriage return from its output before comparing.
</details>

<details>
<summary>Hint 6: provoking the failure</summary>

Change `version` in `pyproject.toml` to something else, commit it, and create a new annotated tag whose number differs. Run the script: the first check should fail with both numbers in the message. Delete the extra tag afterwards (`git tag -d <tag>`) and reset the commit.
</details>
