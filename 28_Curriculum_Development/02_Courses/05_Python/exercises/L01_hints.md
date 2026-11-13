# C05-L01 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: which module has which value</summary>

`socket.gethostname()`, `platform.freedesktop_os_release()["PRETTY_NAME"]`, `platform.release()`, `platform.python_version()`, `sys.executable`, `os.cpu_count()`, `shutil.disk_usage("/").free`. Import `os`, `sys`, `socket`, `platform` and `shutil` at the top.
</details>

<details><summary>Hint 2: GiB with one decimal</summary>

Bytes divided by `1024 ** 3` gives GiB. `round(value, 1)` gives one decimal. `df -BG /` rounds up to whole GiB, so a difference below 1 GiB is expected.
</details>

<details><summary>Hint 3: the version test</summary>

`sys.version_info` compares like a tuple: `sys.version_info >= (3, 12)` is `True` on 3.12.3 and 3.13, `False` on 3.9. Put it in an `if`/`else` with two indented `print` lines.
</details>

<details><summary>Hint 4: it runs with python3 but not as ./preflight.py</summary>

Check, in order: the shebang is the very first line; `chmod +x preflight.py`; `head -c 30 preflight.py | od -c` shows no `\r`.
</details>
