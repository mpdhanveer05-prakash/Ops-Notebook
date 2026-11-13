# C05-L08 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: the exception classes</summary>

`class ConfigError(Exception): ...`, `class SettingsFileError(ConfigError): ...` and `class InvalidSetting(ConfigError):` with an `__init__(self, name, value, reason)` that calls `super().__init__(f"{name}={value!r}: {reason}")` and stores the three values as attributes. Callers can then catch `ConfigError` for "any problem with the settings" or one child for one kind.
</details>

<details><summary>Hint 2: reading the file</summary>

`open(path, encoding="utf-8")` can raise `OSError` (missing, permission denied) and `UnicodeDecodeError`; `json.load` can raise `json.JSONDecodeError`. Catch exactly those in `load_settings` and raise `SettingsFileError(...) from exc`. `exc.strerror` gives the operating-system text for an `OSError` ("No such file or directory"). Also reject JSON that is valid but not an object (`[1]`).
</details>

<details><summary>Hint 3: reporting all invalid settings</summary>

Do not raise from inside `validate` for the first problem. Instead, call a helper (for example `check_int`) that raises `InvalidSetting`, catch it in `validate`, append it to a list and carry on; return the list. `main` then logs one ERROR line per item and returns 1 if the list is not empty. Remember `bool` is a subclass of `int`: `isinstance(True, int)` is `True`, so exclude it explicitly.
</details>

<details><summary>Hint 4: exit codes in one place</summary>

`main(argv)` returns the code and the last two lines of the file are `setup_logging()` and `sys.exit(main(sys.argv))`. In `main`: `except SettingsFileError:` returns 2; a final `except Exception:` with `log.exception(...)` returns 3. Those are the only two handlers; nothing else in the script may catch `Exception`.
</details>

<details><summary>Hint 5: two log destinations</summary>

Set the root logger to `DEBUG`. Add a `StreamHandler(sys.stderr)` whose level comes from `os.environ.get("LOG_LEVEL", "INFO")` (call `.upper()` on it; handler levels accept the names as strings). If `LOG_JSON` is set, add a `FileHandler(path, encoding="utf-8")` with a `Formatter` subclass whose `format` returns `json.dumps({...})` with `ts`, `level`, `logger` and `message` (`record.getMessage()`).
</details>

<details><summary>Hint 6: testing it</summary>

Create four files: valid, `{"service": "orders-api", "port": 99999, "replicas": 0}`, `{bad`, and use a path that does not exist. After each run `echo $?`. For the JSON log: `python3 -c 'import json,sys; [json.loads(l) for l in open("run.jsonl")]; print("all lines parse")'`.
</details>
