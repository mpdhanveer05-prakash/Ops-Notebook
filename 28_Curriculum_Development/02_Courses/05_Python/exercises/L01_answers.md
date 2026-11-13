# C05-L01 Knowledge check: answers

1. **b).** Calling an API, comparing JSON fields across many records and producing a report needs data structures, parsing and logic: Python's strengths. a), c) and d) are short command glue that Bash does in one line or a few.

2. Any two of: Go compiles to a single static binary, so the agent installs on 2,000 hosts without a Python runtime or library versions to manage; Go is faster and uses less memory for long-running processes; Go has built-in concurrency for handling many connections; most cloud-native tooling (Kubernetes, Prometheus exporters) is Go, so libraries and examples exist.

3. Python compiles the whole file before running it, so the 3.11-only syntax causes a `SyntaxError` (or, for a 3.11-only library function, an `AttributeError` or `ImportError` when that line runs). The job exits with status 1 every night. Fixes: install a newer interpreter alongside (`sudo dnf install python3.12`) and point the shebang or cron line at it; or rewrite the script so it works on 3.9; and in both cases test on the target with `python3 --version` first. (Upgrading or replacing the system `python3` is not a fix: the OS depends on it.)

4. Ubuntu marks its Python as **externally managed** (PEP 668) because the operating system's own tools depend on its packages; pip would install over them and could break `apt` helpers or `cloud-init`. Instead, create a virtual environment for the project and install there (C05-L17), or install the distribution package (`sudo apt install python3-requests`) if a system-wide copy is really needed.

5. The file has Windows **CRLF** line endings, so the shebang line ends with an invisible carriage return and `env` looks for a program literally named `python3\r`. Convert the file (`sed -i 's/\r$//' report.py` or `dos2unix report.py`) and set the editor to save with LF.

6. `which python3` (or `type -a python3` to see every match in `PATH` order), and `python3 -c 'import sys; print(sys.executable)'`.

7. File `/home/learner/c05/check.py`, line 12, top-level code (`<module>`); error type `NameError`: the name `lod` was never assigned. It is almost certainly a typo for `load`, as Python suggests; change `lod` to `load`.

8. `/` is true division and always gives a float: `7 / 2` shows `3.5`. `//` is floor division and rounds down: `7 // 2` shows `3` (an int). In Python 2, `7 / 2` gave `3`, which is why old scripts sometimes behave differently.
