#!/usr/bin/env python3
"""gen.py - render Brewbase NGINX upstream and orders-api settings for one environment.

Usage: gen.py ENV [--values DIR] [--templates DIR] [--out DIR] [--diff]
Values: values/base.yaml merged with values/ENV.yaml (environment wins).
Output: OUT/ENV/nginx-upstream.conf and OUT/ENV/orders-api.env
Files are only replaced when their content changes; each is reported as changed or unchanged.
--diff shows what would change and writes nothing.
Exit codes: 0 rendered (or, with --diff, no differences), 1 --diff found differences,
            2 invalid values or a missing template variable.
"""
import argparse
import difflib
import os
import re
import sys
import tempfile
from pathlib import Path

import yaml
from jinja2 import Environment, FileSystemLoader, StrictUndefined, UndefinedError

TEMPLATES = {"nginx-upstream.conf.j2": "nginx-upstream.conf", "orders-api.env.j2": "orders-api.env"}

# Keys whose values must be strings: YAML 1.1 turns NO into False and 1.10 into 1.1.
RULES = {
    "country": (str, re.compile(r"^[A-Z]{2}$"), "a quoted two-letter country code such as \"NO\""),
    "api_version": (str, re.compile(r"^\d+\.\d+(\.\d+)?$"), "a quoted version such as \"1.10\""),
    "server_name": (str, re.compile(r"^[a-z0-9.-]+$"), "a host name"),
}


class ValuesError(Exception):
    pass


def merge(base, override):
    """Deep-merge two dicts: nested dicts are merged, everything else is replaced."""
    out = dict(base)
    for key, value in override.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = merge(out[key], value)
        else:
            out[key] = value
    return out


def load_values(values_dir, env):
    values = {}
    for name in ("base.yaml", f"{env}.yaml"):
        doc = yaml.safe_load((values_dir / name).read_text(encoding="utf-8")) or {}
        if not isinstance(doc, dict):
            raise ValuesError(f"{name}: top level must be a mapping")
        values = merge(values, doc)
    problems = []
    for key, (typ, pattern, wanted) in RULES.items():
        if key not in values:
            continue                      # StrictUndefined reports missing keys when rendering
        v = values[key]
        if not isinstance(v, typ) or not pattern.match(v):
            problems.append(f"{key}: got {v!r} ({type(v).__name__}), expected {wanted}")
    if problems:
        raise ValuesError(f"{env}: " + "; ".join(problems))
    values["env"] = env
    return values


def write_if_changed(path, text):
    """Replace path atomically if its content differs; return True if it changed."""
    if path.exists() and path.read_text(encoding="utf-8") == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)
    return True


def main(argv=None):
    ap = argparse.ArgumentParser(description="Render Brewbase configuration for one environment.")
    ap.add_argument("env", choices=["dev", "staging", "prod"])
    ap.add_argument("--values", type=Path, default=Path("values"))
    ap.add_argument("--templates", type=Path, default=Path("templates"))
    ap.add_argument("--out", type=Path, default=Path("out"))
    ap.add_argument("--diff", action="store_true", help="show differences, write nothing")
    a = ap.parse_args(argv)

    jinja = Environment(loader=FileSystemLoader(a.templates), trim_blocks=True,
                        lstrip_blocks=True, keep_trailing_newline=True, undefined=StrictUndefined)
    try:
        values = load_values(a.values, a.env)
        rendered = {name: jinja.get_template(t).render(values) for t, name in TEMPLATES.items()}
    except ValuesError as e:
        print(f"gen.py: invalid values: {e}", file=sys.stderr)
        return 2
    except UndefinedError as e:
        print(f"gen.py: {a.env}: template variable missing: {e.message}", file=sys.stderr)
        return 2

    target = a.out / a.env
    differences = False
    for name, text in rendered.items():
        path = target / name
        if a.diff:
            old = path.read_text(encoding="utf-8").splitlines(keepends=True) if path.exists() else []
            diff = list(difflib.unified_diff(old, text.splitlines(keepends=True),
                                             fromfile=f"{path} (current)", tofile=f"{path} (desired)"))
            if diff:
                differences = True
                sys.stdout.writelines(diff)
        else:
            print(f"{'changed' if write_if_changed(path, text) else 'unchanged'}: {path}")
    return 1 if differences else 0


if __name__ == "__main__":
    sys.exit(main())
