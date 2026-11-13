# C05-L05 Practical assignment: reference solution

`backup_checks.py`

```python
"""Pure helpers for judging how old Brewbase's newest backup is.

Importing this module has no side effects; `today` is always a parameter.
"""
from datetime import date

PREFIX = "backup-"
SUFFIX = ".tar.gz"


def backup_date(filename: str) -> date | None:
    """Return the date in a name like backup-20261112.tar.gz, or None if the name does not match."""
    if not (filename.startswith(PREFIX) and filename.endswith(SUFFIX)):
        return None
    digits = filename[len(PREFIX):-len(SUFFIX)]
    if len(digits) != 8 or not digits.isdigit():
        return None
    try:
        return date(int(digits[:4]), int(digits[4:6]), int(digits[6:]))
    except ValueError:                      # e.g. month 13: the pattern matched but it is not a date
        return None


def age_in_days(d: date, today: date) -> int:
    """Whole days from d to today."""
    return (today - d).days


def newest_age(names: list[str], today: date) -> int | None:
    """Age in days of the newest valid backup in names, or None when there is none."""
    dates = [d for d in (backup_date(n) for n in names) if d is not None]
    if not dates:
        return None
    return age_in_days(max(dates), today)


def judge(age: int | None, warn_days: int = 2, crit_days: int = 4) -> tuple[int, str]:
    """Return (exit_code, label). A missing backup (None) is CRITICAL."""
    if age is None or age >= crit_days:
        return 2, "CRITICAL"
    if age >= warn_days:
        return 1, "WARNING"
    return 0, "OK"
```

`check_backup_age.py`

```python
#!/usr/bin/env python3
"""Usage: check_backup_age.py DIRECTORY   Exit 0 OK, 1 WARNING, 2 CRITICAL, 3 UNKNOWN."""
import os
import sys
from datetime import date

import backup_checks


def main(argv: list[str]) -> int:
    if len(argv) != 1 or not os.path.isdir(argv[0]):
        print("UNKNOWN - usage: check_backup_age.py DIRECTORY (must exist)")
        return 3
    age = backup_checks.newest_age(os.listdir(argv[0]), date.today())
    code, label = backup_checks.judge(age)
    if age is None:
        print(f"{label} - no backup found in {argv[0]}")
    else:
        print(f"{label} - newest backup is {age} days old")
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
```

`test_backup_checks.py`

```python
from datetime import date

import backup_checks as b

assert b.backup_date("backup-20261112.tar.gz") == date(2026, 11, 12)
assert b.backup_date("notes.txt") is None
assert b.backup_date("backup-20261312.tar.gz") is None
assert b.newest_age(["backup-20261110.tar.gz", "backup-20261112.tar.gz", "x"], date(2026, 11, 13)) == 1
assert b.newest_age(["x"], date(2026, 11, 13)) is None
assert b.judge(1) == (0, "OK")
assert b.judge(2) == (1, "WARNING")
assert b.judge(4) == (2, "CRITICAL")
assert b.judge(None)[0] == 2
print("all tests passed")
```

Run (CPython 3.13, on the day of recording; ages are relative to the current date, so the test folders are built with backup files dated 0, 3 and 5 days ago):

```text
$ python3 test_backup_checks.py
all tests passed
$ python3 -c "import backup_checks"          (no output)
$ python3 check_backup_age.py fresh; echo "exit $?"
OK - newest backup is 0 days old
exit 0
$ python3 check_backup_age.py three_days; echo "exit $?"
WARNING - newest backup is 3 days old
exit 1
$ python3 check_backup_age.py five_days; echo "exit $?"
CRITICAL - newest backup is 5 days old
exit 2
$ python3 check_backup_age.py empty; echo "exit $?"
CRITICAL - no backup found in empty
exit 2
$ python3 check_backup_age.py nodir; echo "exit $?"
UNKNOWN - usage: check_backup_age.py DIRECTORY (must exist)
exit 3
```

## Marking notes

- Library and script are separate; the module has no top-level code besides imports and constants, and the script has `main()` plus the `__main__` guard.
- All four functions are pure: `today` is passed in, nothing is printed or read from the environment inside them. Reject `date.today()` inside `newest_age`.
- Type hints and docstrings present on every function.
- `backup_date` returns `None` for names that do not match and for impossible dates (`backup-20261312.tar.gz`); a crash on those is a defect.
- Boundary values: age 2 is WARNING and age 4 is CRITICAL (`>=`); `None` is CRITICAL.
- Exit 3 for a missing directory, not a traceback.
- Accept different message wording if it starts with the state.
