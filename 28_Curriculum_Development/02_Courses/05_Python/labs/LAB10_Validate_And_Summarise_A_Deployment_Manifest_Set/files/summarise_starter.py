#!/usr/bin/env python3
"""summarise.py - validate Brewbase Compose and Kubernetes manifests and summarise them (C05-LAB10).

Usage: summarise.py MANIFEST_DIR --schemas SCHEMA_DIR [--output FILE]
Prints a JSON summary (stdout or FILE) and one line per schema error on stderr.
Exit codes: 0 all documents valid, 1 schema errors found, 2 unreadable input.
"""
import argparse
import json
import sys
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator


def main(argv=None):
    ap = argparse.ArgumentParser(description="Validate and summarise manifests")
    ap.add_argument("manifests", type=Path)
    ap.add_argument("--schemas", type=Path, required=True)
    ap.add_argument("--output", type=Path)
    a = ap.parse_args(argv)
    # TODO: load the three schemas, read every *.yaml document with yaml.safe_load_all,
    # validate it, collect services and errors, print the summary.
    return 0


if __name__ == "__main__":
    sys.exit(main())
