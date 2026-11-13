# C05-L01 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Pre-flight report for a new Brewbase server: identity, interpreter, CPUs and free disk."""
import os
import platform
import shutil
import socket
import sys

try:
    os_name = platform.freedesktop_os_release()["PRETTY_NAME"]
except OSError:
    os_name = platform.system()

free_gib = shutil.disk_usage("/").free / 1024 ** 3

print("hostname:", socket.gethostname())
print("os:", os_name)
print("kernel:", platform.release())
print("python version:", platform.python_version())
print("python executable:", sys.executable)
print("cpus:", os.cpu_count())
print("root free GiB:", round(free_gib, 1))
if sys.version_info >= (3, 12):
    print("python: supported")
else:
    print("python: TOO OLD")
```

Run on the author's workstation (Windows, CPython 3.13, so `os` and `kernel` show Windows values), the script printed (hostname anonymised):

```text
hostname: workstation01
os: Windows
kernel: 11
python version: 3.13.17
python executable: C:\Users\...\Python313\python.exe
cpus: 12
root free GiB: 323.6
python: supported
```

On ubu1 expect `os: Ubuntu 24.04.x LTS`, a `6.8.0-...-generic` kernel, `python version: 3.12.3`, `python executable: /usr/bin/python3`.

## Marking notes

- Shebang on line 1, docstring, executable bit: required.
- Values: compare with `hostname`, `uname -r`, `nproc`, `which python3` and `df -BG /`. Free space may differ from `df` by up to 1 GiB (rounding) and slightly over time.
- The supported line must come from `sys.version_info`, not from comparing version strings (`"3.9" > "3.12"` is `True` as text, which is wrong).
- Only standard-library imports.
- The traceback explanation should name the file, the line and the exception type (for example `NameError`) correctly.
