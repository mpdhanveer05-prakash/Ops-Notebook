# C05-L10 Practical assignment: reference solution

Open only after you have a complete answer of your own.

**Verification status:** run with Python 3.13 and PyYAML 6.0.2; the test run below is real output.

## confconv.py

```python
#!/usr/bin/env python3
"""confconv.py - convert data files between JSON, YAML, TOML (read only) and CSV (C05-L10 assignment).

Usage: confconv.py INPUT OUTPUT [--types COL=int,COL=float,...]
Formats come from the file extensions: .json .yaml/.yml .toml .csv
Exit codes: 0 converted, 1 the data cannot be represented in the output format, 2 usage or parse error.
"""
import argparse
import csv
import datetime
import json
import sys
import tomllib
from pathlib import Path

import yaml

CASTS = {"int": int, "float": float, "str": str,
         "bool": lambda s: {"true": True, "false": False}[s.lower()]}


class ConvertError(Exception):
    pass


def fmt(path):
    ext = path.suffix.lower()
    return {".yml": "yaml"}.get(ext, ext.lstrip("."))


def read(path, types):
    kind = fmt(path)
    if kind == "json":
        return json.loads(path.read_text(encoding="utf-8"))
    if kind == "yaml":
        return yaml.safe_load(path.read_text(encoding="utf-8"))
    if kind == "toml":
        with open(path, "rb") as f:
            return tomllib.load(f)
    if kind == "csv":
        with open(path, newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        for row in rows:
            for col, cast in types.items():
                if row.get(col) not in (None, ""):
                    row[col] = CASTS[cast](row[col])
        return rows
    raise ConvertError(f"unknown input format: {path.suffix}")


def iso_dates(o):
    if isinstance(o, (datetime.date, datetime.datetime)):
        return o.isoformat()
    raise TypeError(f"cannot write {type(o).__name__} as JSON")


def write(data, path):
    kind = fmt(path)
    if kind == "json":
        text = json.dumps(data, indent=2, default=iso_dates, ensure_ascii=False) + "\n"
    elif kind == "yaml":
        text = yaml.safe_dump(data, sort_keys=False, allow_unicode=True)
    elif kind == "csv":
        if not (isinstance(data, list) and all(isinstance(r, dict) for r in data)):
            raise ConvertError("CSV output needs a list of flat objects")
        cols = list(dict.fromkeys(k for r in data for k in r))
        for r in data:
            for k, v in r.items():
                if isinstance(v, (dict, list)):
                    raise ConvertError(f"CSV cannot hold the nested value in column {k!r}")
        with open(path, "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=cols)
            w.writeheader()
            w.writerows(data)
        return
    elif kind == "toml":
        raise ConvertError("writing TOML needs a library such as tomli-w; tomllib only reads")
    else:
        raise ConvertError(f"unknown output format: {path.suffix}")
    path.write_text(text, encoding="utf-8")


def main(argv=None):
    ap = argparse.ArgumentParser(description="Convert between JSON, YAML, TOML and CSV.")
    ap.add_argument("input", type=Path)
    ap.add_argument("output", type=Path)
    ap.add_argument("--types", default="", help="CSV column types, e.g. stock=int,price=float")
    a = ap.parse_args(argv)
    try:
        types = dict(item.split("=", 1) for item in a.types.split(",") if item)
        bad = [t for t in types.values() if t not in CASTS]
        if bad:
            raise ConvertError(f"unknown type(s) {bad}; use {sorted(CASTS)}")
        data = read(a.input, types)
    except (OSError, ValueError, KeyError, yaml.YAMLError, tomllib.TOMLDecodeError, ConvertError) as e:
        print(f"confconv: cannot read {a.input}: {e}", file=sys.stderr)
        return 2
    try:
        write(data, a.output)
    except (ConvertError, TypeError) as e:
        print(f"confconv: {e}", file=sys.stderr)
        return 1
    print(f"wrote {a.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

## Test run

```text
$ printf 'sku,name,stock,price\nCUP-08,Paper cup 8oz,120,0.05\nBEAN-01,House blend 1kg,4,18.50\n' > stock.csv
$ python3 confconv.py stock.csv stock.json --types stock=int,price=float && cat stock.json
wrote stock.json
[
  {
    "sku": "CUP-08",
    "name": "Paper cup 8oz",
    "stock": 120,
    "price": 0.05
  },
  {
    "sku": "BEAN-01",
    "name": "House blend 1kg",
    "stock": 4,
    "price": 18.5
  }
]
$ python3 confconv.py stock.json stock.yaml && cat stock.yaml
wrote stock.yaml
- sku: CUP-08
  name: Paper cup 8oz
  stock: 120
  price: 0.05
- sku: BEAN-01
  name: House blend 1kg
  stock: 4
  price: 18.5
$ python3 confconv.py stock.yaml back.csv && cat back.csv
wrote back.csv
sku,name,stock,price
CUP-08,Paper cup 8oz,120,0.05
BEAN-01,House blend 1kg,4,18.5
$ python3 confconv.py pyproject.toml p.json && grep released p.json
wrote p.json
    "released": "2026-11-12",
$ python3 confconv.py pyproject.toml p.csv; echo "exit=$?"
confconv: CSV output needs a list of flat objects
exit=1
$ python3 confconv.py stock.csv x.toml; echo "exit=$?"
confconv: writing TOML needs a library such as tomli-w; tomllib only reads
exit=1
$ python3 confconv.py stock.csv s.json --types name=int; echo "exit=$?"
confconv: cannot read stock.csv: invalid literal for int() with base 10: 'Paper cup 8oz'
exit=2
```

Note `18.50` became `18.5`: the value is the same float, but the original text is not kept. If the exact text matters (prices, versions), keep the column as `str` or use `decimal.Decimal`.

## Marking notes

- **Must have:** safe YAML loading; `tomllib` opened in binary mode; real numbers in JSON from typed CSV columns; dates as ISO strings; the exit codes as specified; no traceback for bad input.
- **Common deductions:** `yaml.load`; CSV opened without `newline=""` (blank lines on Windows); writing the output file before discovering the data cannot be written; `sort_keys=True` on YAML output (reorders the user's keys).
- **Good extras:** `ensure_ascii=False` / `allow_unicode=True`; a `--types` error that lists the allowed names; writing to a temporary file and renaming it (C05-L11 shows this).
