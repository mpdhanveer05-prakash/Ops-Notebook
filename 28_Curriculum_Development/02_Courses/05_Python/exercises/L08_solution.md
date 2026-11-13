# C05-L08 Practical assignment: reference solution

```python
#!/usr/bin/env python3
"""Validate a Brewbase deployment settings file before a release continues.

Usage: check_deploy_config.py SETTINGS.json
Environment: LOG_LEVEL (console level, default INFO), LOG_JSON (path of a JSON-lines log file, optional)
Exit: 0 all settings valid, 1 invalid setting(s), 2 file unreadable or not JSON, 3 unexpected bug.
"""
import json
import logging
import os
import sys
import time

log = logging.getLogger("check_deploy_config")


class ConfigError(Exception):
    """The settings cannot be used."""


class SettingsFileError(ConfigError):
    """The file is missing, unreadable or not valid JSON."""


class InvalidSetting(ConfigError):
    def __init__(self, name, value, reason):
        super().__init__(f"{name}={value!r}: {reason}")
        self.name, self.value, self.reason = name, value, reason


class JsonFormatter(logging.Formatter):
    def format(self, record):
        entry = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created)) + "Z",
                 "level": record.levelname, "logger": record.name, "message": record.getMessage()}
        if record.exc_info:
            entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(entry)


def setup_logging():
    root = logging.getLogger()
    root.setLevel(logging.DEBUG)
    console = logging.StreamHandler(sys.stderr)
    console.setLevel(os.environ.get("LOG_LEVEL", "INFO").upper())
    console.setFormatter(logging.Formatter("%(asctime)s %(levelname)-8s %(message)s", "%H:%M:%S"))
    root.addHandler(console)
    path = os.environ.get("LOG_JSON")
    if path:
        handler = logging.FileHandler(path, encoding="utf-8")
        handler.setFormatter(JsonFormatter())
        root.addHandler(handler)


def load_settings(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except OSError as exc:
        raise SettingsFileError(f"cannot read {path}: {exc.strerror}") from exc
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise SettingsFileError(f"{path} is not valid UTF-8 JSON: {exc}") from exc
    if not isinstance(data, dict):
        raise SettingsFileError(f"{path} must contain a JSON object, not {type(data).__name__}")
    return data


def check_int(settings, name, low, high):
    value = settings.get(name)
    if isinstance(value, bool) or not isinstance(value, int):
        raise InvalidSetting(name, value, "must be a whole number")
    if not low <= value <= high:
        raise InvalidSetting(name, value, f"must be {low}-{high}")


def validate(settings):
    """Return a list of InvalidSetting, one per bad setting (empty if all are fine)."""
    problems = []
    service = settings.get("service")
    if not isinstance(service, str) or not service:
        problems.append(InvalidSetting("service", service, "must be a non-empty string"))
    for name, low, high in (("port", 1, 65535), ("replicas", 1, 20)):
        try:
            check_int(settings, name, low, high)
        except InvalidSetting as exc:
            problems.append(exc)
    return problems


def main(argv):
    if len(argv) != 2:
        print("usage: check_deploy_config.py SETTINGS.json", file=sys.stderr)
        return 3
    try:
        settings = load_settings(argv[1])
        log.debug("loaded %d settings from %s", len(settings), argv[1])
        problems = validate(settings)
    except SettingsFileError as exc:
        log.error("%s", exc)
        print("FAILED: settings file unusable")
        return 2
    except Exception:                       # outer edge: a bug in this script
        log.exception("unexpected error")
        print("FAILED: unexpected error")
        return 3
    for p in problems:
        log.error("invalid setting %s", p)
    if problems:
        print(f"FAILED: {len(problems)} invalid setting(s)")
        return 1
    log.info("all settings valid")
    print("OK")
    return 0


if __name__ == "__main__":
    setup_logging()
    sys.exit(main(sys.argv))
```

## Results (CPython 3.13, run against the four test files)

| Input | Console output (stderr) and stdout | Exit |
|---|---|---|
| valid file | `INFO all settings valid` then `OK` | 0 |
| `port: 99999`, `replicas: 0` | `ERROR invalid setting port=99999: must be 1-65535`, `ERROR invalid setting replicas=0: must be 1-20`, `FAILED: 2 invalid setting(s)` | 1 |
| file containing `{bad` | `ERROR junk.json is not valid UTF-8 JSON: Expecting property name enclosed in double quotes: line 1 column 2 (char 1)` | 2 |
| missing file | `ERROR cannot read nope.json: No such file or directory` | 2 |
| no argument | `usage: check_deploy_config.py SETTINGS.json` | 3 |

## Marking notes

- Full marks need all four exit codes, **all** invalid settings reported (not only the first), `from exc` chaining in `load_settings`, no bare `except` and `except Exception` only in `main`.
- The JSON log file must parse line by line; check with a short `json.loads` loop.
- Common mistakes: catching `Exception` in `load_settings` (hides bugs); raising on the first invalid setting; forgetting that `True` is an `int`; calling `sys.exit` inside helper functions; adding a second `basicConfig`; printing the log messages with `print` instead of logging.
- Exit code 3 is hard to trigger on purpose; a reviewer can test it by temporarily making `validate` raise `RuntimeError`.
- Extension: add `--strict` that treats unknown keys as invalid, and a test with `pytest` after C05-L16.
