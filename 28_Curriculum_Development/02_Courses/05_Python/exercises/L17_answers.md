# C05-L17 Environments, dependencies and code quality: knowledge check answers

1. **What makes a venv.** A `pyvenv.cfg` file next to (or one level above) the interpreter executable. When the interpreter finds it, it sets `sys.prefix` to the venv directory and uses the venv's own `site-packages`, while the standard library still comes from the base installation (`sys.base_prefix`). `activate` only changes the shell: it puts `.venv/bin` first in `PATH`, sets `VIRTUAL_ENV`, and changes the prompt. Running `.venv/bin/python` directly is equivalent without it.

2. **b).** `sys.prefix` is the venv and `sys.base_prefix` the base install. a) is true only *outside* a venv. c) is false: the standard library is used from the base install, which is why a venv breaks when its base Python is removed. d) is false: activation is a convenience.

3. **Two interpreters.** `python3 -m pip` ran *some* `python3` (the first in the shell's hash table or `PATH` at that moment, perhaps before activation, or from an alias), and that interpreter was the system one: its pip lives in `/usr/lib/python3/dist-packages`. `which python3` now resolves to the venv. So the venv was activated after the first command, or a shell alias or hash cache is involved (`hash -r` clears bash's cache). A bare `pip install requests` runs whichever `pip` is first on `PATH`; if that is the system one, Ubuntu 24.04 refuses with `externally-managed-environment`, and if it were `--user` it would install for the wrong interpreter. Fix: always `python -m pip` with the interpreter you intend, and check `sys.executable`.

4. **Shadowing.** Most likely Marco has a local file or directory called `yaml.py` or `yaml/` somewhere on `sys.path` ahead of `site-packages`, typically in the directory he runs from. Confirm with `python -c "import yaml; print(yaml.__file__)"` run from the same directory: it prints a path in his project instead of `.../site-packages/yaml/__init__.py`. (A very old PyYAML without `safe_load` is the much less likely alternative; `print(yaml.__version__)` rules it out.)

5. **uv in CI.**

   ```bash
   uv add httpx            # writes httpx>=<current> to [project] dependencies and re-locks
   uv lock --check         # optional: fails if uv.lock is out of date (should pass after uv add)
   uv sync --locked        # install exactly the lock
   uv run --locked python -m pytest
   ```

   Commit both `pyproject.toml` and `uv.lock`.

6. **Conflict.** Two requirements contradict each other: something you asked for (`The user requested`, i.e. a command-line or requirements-file pin) wants `urllib3` older than 1.21, while `requests 2.34.2` requires `urllib3` 1.26 or newer and below 3. No version satisfies both. Find who added `urllib3<1.21` (often an old workaround nobody remembers) and remove it; if it is genuinely needed for another tool, that tool belongs in a separate environment, or you must use an older `requests` whose range allows it (not recommended for security reasons).

7. **Ranges vs lock.** `[project] dependencies` declares what the code is compatible with, and is what *other* environments read when they install your package. An exact pin there would make your package uninstallable next to anything that needs a different patch release, and would block security updates. The lock records the one tested combination for *deploying this tool*: reproducible, hash-checked, and upgraded deliberately.

8. **The real gate is CI.** Hooks run on the author's machine and can be skipped with `--no-verify` or never installed. The branch is protected by CI running `ruff format --check`, `ruff check`, mypy and pytest on every push and pull request, with branch protection requiring that job to pass before merge (C09, C11). Changes: make the slow hook faster or move it to a `pre-push` stage or CI only; keep pre-commit for fast checks; ensure the CI job is required.
