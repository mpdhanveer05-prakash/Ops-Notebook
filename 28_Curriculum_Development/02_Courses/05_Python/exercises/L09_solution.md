# C05-L09 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**Verification status:** run with Python 3.13 and Git for Windows (Git Bash) against a fresh repository; the outputs below are from that run. The script uses only the standard library; it was not run on Ubuntu here, but nothing in it is Windows-specific.

## predeploy.py

```python
#!/usr/bin/env python3
"""predeploy.py - refuse to deploy a dirty or non-main Git working copy (C05-L09 assignment).

Usage: predeploy.py [--json] PATH_TO_REPO
Exit codes: 0 safe to deploy, 1 not safe, 2 usage error, 3 git missing or git error.
"""
import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path


class GitError(Exception):
    pass


def git(repo, *args):
    try:
        r = subprocess.run(["git", "-C", str(repo), *args], capture_output=True,
                           text=True, check=True, timeout=10, stdin=subprocess.DEVNULL)
    except subprocess.CalledProcessError as e:
        raise GitError(e.stderr.strip() or f"git exited {e.returncode}") from None
    except subprocess.TimeoutExpired:
        raise GitError(f"git {args[0]} timed out after 10s") from None
    return r.stdout


def main(argv=None):
    p = argparse.ArgumentParser(description="Check that a Git working copy is safe to deploy.")
    p.add_argument("repo", type=Path)
    p.add_argument("--json", action="store_true")
    a = p.parse_args(argv)
    if not a.repo.is_dir():
        p.print_usage(sys.stderr)
        print(f"predeploy.py: {a.repo} is not a directory", file=sys.stderr)
        return 2
    if shutil.which("git") is None:
        print("predeploy.py: git is not installed", file=sys.stderr)
        return 3
    try:
        dirty = [line[3:] for line in git(a.repo, "status", "--porcelain=v1").splitlines()]
        branch = git(a.repo, "rev-parse", "--abbrev-ref", "HEAD").strip()
        commit = git(a.repo, "rev-parse", "--short", "HEAD").strip()
    except GitError as e:
        print(f"predeploy.py: {e}", file=sys.stderr)
        return 3
    safe = not dirty and branch == "main"
    if a.json:
        print(json.dumps({"safe": safe, "branch": branch, "commit": commit, "dirty_files": dirty}))
    elif safe:
        print(f"OK {branch} {commit}")
    else:
        if dirty:
            print("refusing: uncommitted changes in " + ", ".join(dirty), file=sys.stderr)
        if branch != "main":
            print(f"refusing: on branch {branch}, not main", file=sys.stderr)
    return 0 if safe else 1


if __name__ == "__main__":
    sys.exit(main())
```

## Test run

```text
$ git init -q -b main repo && ... first commit ...
$ python3 predeploy.py repo; echo "exit=$?"
OK main a14d17c
exit=0
$ echo v2 >> repo/app.txt
$ python3 predeploy.py repo; echo "exit=$?"
refusing: uncommitted changes in app.txt
exit=1
$ python3 predeploy.py --json repo; echo "exit=$?"
{"safe": false, "branch": "main", "commit": "a14d17c", "dirty_files": ["app.txt"]}
exit=1
$ git -C repo checkout -q -- app.txt; git -C repo switch -qc feature
$ python3 predeploy.py repo; echo "exit=$?"
refusing: on branch feature, not main
exit=1
$ python3 predeploy.py notrepo; echo "exit=$?"
predeploy.py: fatal: not a git repository (or any of the parent directories): .git
exit=3
$ python3 predeploy.py nosuch; echo "exit=$?"
usage: predeploy.py [-h] [--json] repo
predeploy.py: nosuch is not a directory
exit=2
```

Your commit hash differs.

## Marking notes

- **Must have:** argument lists only; `timeout` and `check=True` on every Git call; the four exit codes as specified; dirty files named on stderr; `OK main <hash>` on stdout.
- **Common deductions:** `git status` without `--porcelain` (human output, translated on some systems); catching `Exception` and exiting 0; printing errors to stdout (breaks `--json` consumers); checking only for `"main" in branch` (accepts `main-old`).
- **Good extras:** `stdin=subprocess.DEVNULL` so a credential prompt cannot hang the script; reporting both problems when the copy is dirty *and* on the wrong branch; `--json` output that is identical in shape for safe and unsafe results.
- Paths with spaces in porcelain v1 output are quoted by Git; for a production tool use `--porcelain=v1 -z` and split on `\0`.
