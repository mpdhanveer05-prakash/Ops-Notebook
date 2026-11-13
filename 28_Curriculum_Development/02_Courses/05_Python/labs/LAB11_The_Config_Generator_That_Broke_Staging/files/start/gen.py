#!/usr/bin/env python3
"""gen.py - render Brewbase NGINX upstream and orders-api settings for one environment.

Usage: gen.py ENV [--values DIR] [--templates DIR] [--out DIR]
Values: values/base.yaml merged with values/ENV.yaml (environment wins).
Output: OUT/ENV/nginx-upstream.conf and OUT/ENV/orders-api.env
"""
import argparse
import sys
from pathlib import Path

import yaml
from jinja2 import Environment, FileSystemLoader

TEMPLATES = {"nginx-upstream.conf.j2": "nginx-upstream.conf", "orders-api.env.j2": "orders-api.env"}


def merge(base, override):
    """Deep-merge two dicts: nested dicts are merged, everything else is replaced."""
    out = dict(base)
    for key, value in override.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = merge(out[key], value)
        else:
            out[key] = value
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description="Render Brewbase configuration for one environment.")
    ap.add_argument("env", choices=["dev", "staging", "prod"])
    ap.add_argument("--values", type=Path, default=Path("values"))
    ap.add_argument("--templates", type=Path, default=Path("templates"))
    ap.add_argument("--out", type=Path, default=Path("out"))
    a = ap.parse_args(argv)

    values = yaml.safe_load((a.values / "base.yaml").read_text())
    values = merge(values, yaml.safe_load((a.values / f"{a.env}.yaml").read_text()))
    values["env"] = a.env

    jinja = Environment(loader=FileSystemLoader(a.templates), trim_blocks=True, lstrip_blocks=True)
    target = a.out / a.env
    target.mkdir(parents=True, exist_ok=True)
    for template, name in TEMPLATES.items():
        text = jinja.get_template(template).render(values)
        (target / name).write_text(text)
        print(f"wrote {target / name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
