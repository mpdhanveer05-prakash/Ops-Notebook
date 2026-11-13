---
id: C05-L10
course: C05
module: C05-M3
title: JSON, YAML and friends in Python
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L09]
environment: local
cost: "Free"
tools: ["Ubuntu 24.04 (native, VM or WSL2) or any OS with Python 3.12+", "a virtual environment with PyYAML 6.0.2 and jsonschema 4.23.0", "optional: ruamel.yaml 0.18.10, pydantic 2.10.4"]
diagrams: []
labs: [C05-LAB10]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# JSON, YAML and friends in Python

## 1. Lesson introduction

Brewbase is described by files, not by servers. A `compose.yaml` lists its five containers; a folder of Kubernetes manifests describes how many copies of `orders-api` run and which image they use; the orders API answers in JSON; finance sends a CSV of supplier prices; and every Python tool has a `pyproject.toml`. Before a release, someone has to answer questions across all of them: *Which services still run an image tagged `latest`? Which environment variables does `orders-api` expect? Did anyone put a port number in quotes again?*

In C06 you answered such questions with `jq` and `yq`. That works for one-liners, but as soon as you need rules ("every Deployment must set `replicas` as a number"), reports across many files and error messages that say *where* the problem is, a real programming language is easier to read, test and extend. Python reads all of these formats into the same lists and dictionaries you already know (C05-L04), so one program can check them all.

**The problem this lesson solves:** you will load and write JSON and YAML safely, walk deeply nested documents without crashing on missing keys, validate documents against a schema and report every error with its location, and convert between JSON, YAML, TOML and CSV without losing types.

## 2. Prerequisites

- Lists, dictionaries and sets (C05-L04); functions (C05-L05); files and `pathlib` (C05-L06); exceptions (C05-L08); `subprocess` (C05-L09).
- YAML and JSON syntax - mappings, sequences, scalars, multi-document files, the indentation rules (C06-L14). This lesson does not re-teach the syntax.
- A virtual environment and `pip install` (C05-L01). Create one for this lesson:

```bash
python3 -m venv ~/c05-venv && source ~/c05-venv/bin/activate
pip install PyYAML==6.0.2 jsonschema==4.23.0 ruamel.yaml==0.18.10 pydantic==2.10.4
```

**Self-check:** in YAML, what is the difference between `port: 3000` and `port: "3000"`? (The first is an integer, the second a string. C06-L14 called this "the type is decided by how the value looks".)

## 3. Learning objectives

By the end of this lesson you can:

1. Load and dump JSON and YAML with the standard library and PyYAML using safe loaders only.
2. Navigate and transform deeply nested documents such as API responses and Compose or Kubernetes manifests.
3. Validate a configuration document against a schema and report every error with its location.
4. Convert between JSON, YAML, TOML and CSV while preserving types.

## 4. Conceptual explanation

### 4.1 Refresher: the shared data model

JSON, YAML and TOML all describe the same three shapes, which C06-L14 called mappings, sequences and scalars. In Python they become:

| Format concept | Python type |
|---|---|
| object / mapping / table | `dict` |
| array / sequence | `list` |
| string | `str` |
| integer, float | `int`, `float` |
| `true` / `false` | `bool` (`True` / `False`) |
| `null` (JSON), `null` or `~` (YAML) | `None` |
| YAML or TOML date/timestamp | `datetime.date` / `datetime.datetime` (JSON has none) |

**Parsing** (also "loading" or "deserialising") turns text into these objects; **serialising** ("dumping") turns objects back into text. Once data is in Python, the format no longer matters: a Kubernetes Deployment from YAML and the same Deployment from `kubectl get -o json` are the same dictionary.

### 4.2 JSON with the `json` module

The standard library's `json` module has four functions. The names are easy to mix up: the ones ending in **s** work with **s**trings.

| Function | From → to |
|---|---|
| `json.load(f)` | open file → Python object |
| `json.loads(text)` | string → Python object |
| `json.dump(obj, f)` | Python object → open file |
| `json.dumps(obj)` | Python object → string |

Useful options on the dump side:

- `indent=2` pretty-prints for humans; leave it out (or use `separators=(",", ":")`) for compact output.
- `sort_keys=True` makes the output stable, so two runs produce identical files and `diff` shows only real changes.
- `default=func` is called for any object JSON does not know, such as a `datetime`. Your function returns something serialisable (for example `o.isoformat()`) or raises `TypeError`.
- `ensure_ascii=False` keeps characters like "é" readable instead of `é`.

Parsing errors raise `json.JSONDecodeError`, which carries `lineno`, `colno` and `msg` - use them in your error message. JSON is strict: no comments, no trailing commas, only double quotes, and keys are always strings (Python's `{1: "a"}` becomes `{"1": "a"}`).

### 4.3 YAML with PyYAML: safe loading only

Python's standard library has no YAML parser. **PyYAML** is the most widely used one. It offers several loaders, and the choice matters for security:

- **`yaml.safe_load(text_or_file)`** builds only plain types: dict, list, str, int, float, bool, None, dates. Use it always.
- **`yaml.load(text, Loader=yaml.UnsafeLoader)`** (or the older `yaml.load(text)` without a loader, which modern PyYAML refuses) understands tags such as `!!python/object/apply:os.system`, which tell the loader to *call Python functions* while parsing. A YAML file from a pull request, a ticket or an API that contains such a tag could run commands on your machine the moment you load it. That is why `yaml.load` on untrusted input is unsafe, and why CI linters flag it.

**What changed:** PyYAML 5.1 (2019) started warning when `yaml.load` was called without a `Loader`, and PyYAML 6.0 (2021) made the `Loader` argument mandatory. Older tutorials that show `yaml.load(f)` fail with `TypeError: load() missing 1 required positional argument: 'Loader'` today; the fix is `yaml.safe_load(f)`, not adding an unsafe loader.

The writing side is **`yaml.safe_dump(obj, sort_keys=False)`**. PyYAML sorts keys by default, which reorders a manifest; `sort_keys=False` keeps your order. `default_flow_style=False` (the default today) writes block style.

YAML 1.1 rules apply in PyYAML: `NO`, `yes`, `on`, `off` become booleans and `1.10` becomes the float `1.1`. You will see this in section 7 and fix it in C05-L11. When you *write* YAML, `safe_dump` quotes strings that would otherwise be misread (it writes `'NO'`), so round-tripping through Python is safe; hand-written files are where the trouble starts.

### 4.4 Multi-document streams

A YAML **stream** can hold several **documents** separated by `---`; Kubernetes uses this to keep a Deployment and its Service in one file. `yaml.safe_load` refuses a file with more than one document (`expected a single document in the stream`). Use **`yaml.safe_load_all`**, which returns a generator: iterate over it, or wrap it in `list()`. Empty documents (two `---` in a row, or a trailing `---`) appear as `None`; skip them. `yaml.safe_dump_all(list_of_docs)` writes a stream back.

### 4.5 Round-trip editing: keeping comments

PyYAML turns YAML into plain dicts and throws away everything that is not data: comments, blank lines, quoting style, key order details and anchors. If a tool loads a commented `values.yaml`, changes one number and dumps it, every comment disappears, and the reviewer of the pull request sees a file rewritten from top to bottom.

**ruamel.yaml** is a YAML library that can **round-trip**: its default `YAML()` loader returns dict-like objects that remember comments and formatting, so a load-modify-dump cycle changes only what you changed. Use it when a program edits files humans maintain (bumping an image tag, adding a host). Use PyYAML when you only read, or when you generate files from scratch. ruamel.yaml implements YAML 1.2 by default, so `NO` stays a string there; be aware that the two libraries can disagree about the same file.

### 4.6 TOML and CSV from the standard library

**TOML** is the format of `pyproject.toml` and many tool configs. Since Python 3.11 the standard library has **`tomllib`**, which **only reads**: `tomllib.load(f)` needs a file opened in binary mode (`open(p, "rb")`), `tomllib.loads(text)` takes a string. TOML has real dates, integers, floats, booleans and arrays, and no YAML-style guessing: strings are always quoted. To write TOML, install a small library such as `tomli-w`.

**CSV** has no types at all: every cell is a string. `csv.DictReader` turns each row into a dict keyed by the header line; `csv.DictWriter` writes dicts back with a header. You must convert types yourself (`int(row["stock"])`) and decide how to flatten nested data, because a cell cannot hold a list.

### 4.7 Converting between formats without losing types

Conversion is "load with one library, dump with another". Types survive between JSON, YAML and TOML for strings, numbers, booleans, lists and maps, with three exceptions to plan for:

- **Dates.** YAML and TOML have dates; JSON does not. Convert with `default=` (to ISO 8601 strings) on the way to JSON, and parse back with `datetime.date.fromisoformat` if you need them again.
- **null.** TOML has no null value; drop the key or choose a sentinel.
- **CSV.** Everything becomes a string, and nested values must be flattened (`"a;b"` or separate columns). Record which columns are numbers and convert on the way in.

YAML-specific problems happen at **load** time (the `NO` and `1.10` surprises), so check the loaded types before you convert; once a version is the float `1.1`, the information "it was 1.10" is gone.

### 4.8 Walking nested data safely

API responses and manifests are deeply nested: a container image in a Deployment lives at `spec.template.spec.containers[0].image`. Indexing with `doc["spec"]["template"]...` raises **`KeyError`** as soon as one level is missing, and `TypeError` if a level has the wrong type (`None` instead of a dict). Choose deliberately:

- **Required data:** index with `[]` and let the `KeyError` happen - or catch it and report "missing spec.template". A missing required key is an error, and hiding it gives wrong answers.
- **Optional data:** `dict.get(key, default)` with a default of the right type, so chains keep working: `doc.get("spec", {}).get("template", {}).get("spec", {}).get("containers", [])`.
- **Beware `None`:** `.get("env", [])` returns `None` if the key exists with value `null` (`env:` with nothing after it in YAML). `doc.get("env") or []` covers both.

For anything more than a few checks, stop hand-writing chains and describe the expected shape in a **schema**.

### 4.9 Schema validation with jsonschema

**JSON Schema** is a standard vocabulary, itself written as JSON, for describing what a valid document looks like: types, required keys, allowed values, number ranges, string patterns, nested objects and arrays. Despite the name it validates any data that has been loaded into Python - including YAML, because by then it is just dicts and lists.

The **jsonschema** library implements it. The key ideas:

- Pick a validator class for the schema's draft: `Draft202012Validator(schema)` for the current 2020-12 draft. `Draft202012Validator.check_schema(schema)` verifies the schema itself.
- `validator.iter_errors(doc)` yields **every** error instead of stopping at the first (which `jsonschema.validate` does). Users fix all problems in one pass.
- Each error has `message` (human text), `absolute_path` (a sequence of keys and indexes to the bad value, such as `['spec', 'replicas']`) and `validator` (which rule failed). Turn the path into `spec.replicas` or `containers[0].image` for your report, and include the file name and document number.

### 4.10 Typed models with pydantic (comparison)

**pydantic** takes another approach: you declare Python classes with type hints, and pydantic validates and **converts** input into instances of those classes. `replicas: int` accepts `"3"` and gives you the integer 3 (in its default "lax" mode). That is convenient inside an application, where you want typed objects and editor completion. For checking configuration files in CI, the strictness of JSON Schema is often what you want: `replicas: "3"` *is* a mistake in a Kubernetes manifest, and the schema is a language-neutral file other tools (editors, kubeconform-style validators) can reuse. A common split: JSON Schema to validate files at the boundary, pydantic models inside services such as FastAPI apps.

### Key terms

| Term | Meaning |
|---|---|
| Parse / load | Turn text into Python objects |
| Serialise / dump | Turn Python objects into text |
| Safe loader | YAML loader that builds only plain data types and never runs code |
| Multi-document stream | Several YAML documents in one file, separated by `---` |
| Round-trip | Load and save a file so that unchanged parts (comments, order) stay as they were |
| JSON Schema | A standard description of valid document shape, used to validate data |
| Validation error path | The keys and indexes leading to the invalid value, such as `spec.replicas` |
| Type coercion | Converting a value to another type automatically, for better (pydantic) or worse (YAML 1.1 `NO`) |

## 5. Architecture and working principles

### 5.1 The path of a manifest through a validation tool

1. **Find files.** `Path("manifests").rglob("*.yaml")`, sorted so the report order is stable.
2. **Parse safely.** `yaml.safe_load_all(text)` produces one Python object per document. A syntax error (bad indentation, a tab) raises `yaml.YAMLError` with a line and column - report it and stop processing that file.
3. **Classify.** Decide which schema applies: a document with `services` is a Compose file; `kind: Deployment` and `kind: Service` get their own schemas.
4. **Validate.** `validator.iter_errors(doc)` lists every problem with its path. Errors are collected, not raised, so one bad file does not hide the others.
5. **Extract.** Walk the (possibly invalid) document with defensive `.get()` chains to pull out images, tags, ports and variable names.
6. **Report.** Dump a JSON summary with `sort_keys=True` for machines and print one `file#document: path: message` line per error to stderr for humans. Exit non-zero if any error was found, so CI fails the pipeline.

### 5.2 Working principles

- **Parse once, then work with Python objects.** Never edit JSON or YAML with string replacement or regular expressions.
- **Safe by default.** `safe_load`, `safe_load_all`, `safe_dump`; nothing else for data you did not write.
- **Validate at the boundary.** Check data as it enters your program; code after the check can rely on the shape.
- **Report everything, precisely.** All errors, each with file, document and path.
- **Stable output.** Sorted keys and sorted lists make output diffable and testable.

## 6. Real-world engineering examples

- **Release gate for image tags (illustrative).** Before each Brewbase release, CI runs a Python script over the Kubernetes manifests and fails if any container image has no tag or the tag `latest`. A missing tag means "whatever was pushed last", so two nodes can run different code under the same manifest.
- **API response to report.** A cloud inventory script loads the JSON from a provider's API (C05-L20 uses boto3), walks `Reservations[].Instances[].Tags[]` with `.get()` chains because some instances have no tags at all, and writes a CSV for the finance team with explicit columns.
- **Schema in the editor and in CI.** A platform team publishes a JSON Schema for its service-definition YAML. Editors with YAML language support highlight mistakes while typing; the same schema runs in CI through `jsonschema`, so the rules exist once.
- **Comment-preserving bump.** A release bot updates `image.tag` in a dozen Helm `values.yaml` files. It used PyYAML first, and reviewers rejected the pull requests because every comment vanished; switching to ruamel.yaml's round-trip mode produced one-line diffs.
- **The `NO` incident (illustrative).** A list of country codes in YAML included `NO` for Norway. PyYAML loaded it as `False`, and a pricing service silently skipped Norway. You will meet this exact fault in C05-LAB11.

## 7. Technical demonstration

**OS:** any OS with Python 3.12 or newer and the virtual environment from section 2 activated. All outputs below were recorded with Python 3.13, PyYAML 6.0.2, jsonschema 4.23.0, ruamel.yaml 0.18.10 and pydantic 2.10.4.

### 7.1 JSON: dump, sort, handle datetimes, read errors

```python
import datetime, json

order = {"id": 1042, "status": "PAID", "total_cents": 1250, "items": ["latte", "croissant"],
         "created_at": datetime.datetime(2026, 11, 12, 8, 30, tzinfo=datetime.timezone.utc)}
try:
    json.dumps(order)
except TypeError as e:
    print("TypeError:", e)

def default(o):
    if isinstance(o, (datetime.datetime, datetime.date)):
        return o.isoformat()
    raise TypeError(f"cannot serialise {type(o).__name__}")

print(json.dumps(order, default=default, sort_keys=True))
print(json.dumps({"b": 1, "a": [1, 2]}, indent=2))
try:
    json.loads('{"id": 1, }')
except json.JSONDecodeError as e:
    print("JSONDecodeError:", e)
```

```text
TypeError: Object of type datetime is not JSON serializable
{"created_at": "2026-11-12T08:30:00+00:00", "id": 1042, "items": ["latte", "croissant"], "status": "PAID", "total_cents": 1250}
{
  "b": 1,
  "a": [
    1,
    2
  ]
}
JSONDecodeError: Illegal trailing comma before end of object: line 1 column 9 (char 8)
```

`default=` is only called for unknown types; everything else is serialised normally. The trailing-comma message is new in Python 3.13; Python 3.12 (Ubuntu 24.04's `python3`) reports the same mistake as `Expecting property name enclosed in double quotes: line 1 column 11 (char 10)`. In both cases `e.lineno` and `e.colno` point you to the spot.

### 7.2 YAML: safe loading and its surprises

```python
import yaml

doc = yaml.safe_load("""
service: orders-api
replicas: 3
country: NO
version: 1.10
port: "3000"
started: 2026-11-12
""")
print(doc)
print(yaml.safe_dump({"service": "orders-api", "country": "NO", "replicas": 3, "tags": ["a", "b"]},
                     sort_keys=False), end="")
```

```text
{'service': 'orders-api', 'replicas': 3, 'country': False, 'version': 1.1, 'port': '3000', 'started': datetime.date(2026, 11, 12)}
service: orders-api
country: 'NO'
replicas: 3
tags:
- a
- b
```

Read the first line slowly: `NO` became `False`, `1.10` became `1.1`, the quoted port stayed a string and the date became a `datetime.date`. When dumping, PyYAML quoted `'NO'` so it survives the next load. Lists are written without extra indentation under their key; that is valid YAML.

### 7.3 Why `safe_load` matters

```python
import yaml

payload = "!!python/object/apply:os.system ['echo pwned']"
try:
    yaml.safe_load(payload)
except yaml.YAMLError as e:
    print(type(e).__name__, str(e).splitlines()[0])
```

```text
ConstructorError could not determine a constructor for the tag 'tag:yaml.org,2002:python/object/apply:os.system'
```

The safe loader refuses the tag. An unsafe loader would have called `os.system("echo pwned")` while parsing - and a real attacker would not write `echo`. Calling `yaml.load(payload)` with no loader fails in PyYAML 6 with `load() missing 1 required positional argument: 'Loader'`.

### 7.4 Multi-document files

```python
import yaml

text = "kind: Deployment\nmetadata: {name: a}\n---\nkind: Service\nmetadata: {name: a}\n"
docs = [d for d in yaml.safe_load_all(text) if d is not None]
print([d["kind"] for d in docs])
try:
    yaml.safe_load(text)
except yaml.YAMLError as e:
    print(str(e).splitlines()[0])
```

```text
['Deployment', 'Service']
expected a single document in the stream
```

### 7.5 Round-trip editing with ruamel.yaml

```python
import sys, yaml
from ruamel.yaml import YAML

src = """# orders-api settings, owned by the payments team
replicas: 2   # raise to 4 for the sale
image: ghcr.io/brewbase/orders-api:2.7.0
"""
rt = YAML()                      # round-trip mode is the default
data = rt.load(src)
data["replicas"] = 4
rt.dump(data, sys.stdout)

plain = yaml.safe_load(src)
plain["replicas"] = 4
print(yaml.safe_dump(plain, sort_keys=False), end="")
```

```text
# orders-api settings, owned by the payments team
replicas: 4   # raise to 4 for the sale
image: ghcr.io/brewbase/orders-api:2.7.0
replicas: 4
image: ghcr.io/brewbase/orders-api:2.7.0
```

The first three lines are ruamel.yaml's output: both comments survived. The last two are PyYAML's: same data, comments gone.

### 7.6 TOML and CSV

```python
import csv, io, sys, tomllib

t = tomllib.loads('[project]\nname = "brewctl"\nversion = "0.3.0"\n'
                  'requires-python = ">=3.12"\ndependencies = ["requests==2.32.3"]\n')
print(t["project"]["name"], t["project"]["dependencies"])

rows = list(csv.DictReader(io.StringIO(
    "sku,name,stock\nCUP-08,Paper cup 8oz,120\nBEAN-01,House blend 1kg,4\n")))
print(rows[1], type(rows[1]["stock"]))
w = csv.DictWriter(sys.stdout, fieldnames=["sku", "stock"], lineterminator="\n")
w.writeheader()
w.writerows({"sku": r["sku"], "stock": int(r["stock"])} for r in rows)
```

```text
brewctl ['requests==2.32.3']
{'sku': 'BEAN-01', 'name': 'House blend 1kg', 'stock': '4'} <class 'str'>
sku,stock
CUP-08,120
BEAN-01,4
```

For a real file use `with open("pyproject.toml", "rb") as f: tomllib.load(f)` (binary mode) and `open("prices.csv", newline="")` for CSV, as the `csv` documentation requires. To convert the CSV to JSON with correct types, convert `stock` with `int()` before `json.dump`; otherwise the JSON says `"stock": "4"`.

### 7.7 Walking nested data

```python
resp = {"data": {"items": [
    {"name": "orders-api", "spec": {"containers": [{"image": "x:1"}]}},
    {"name": "worker"}]}}

for item in resp["data"]["items"]:
    containers = item.get("spec", {}).get("containers", [])
    print(item["name"], [c.get("image") for c in containers])
try:
    print(resp["data"]["items"][1]["spec"])
except KeyError as e:
    print("KeyError:", e)
```

```text
orders-api ['x:1']
worker []
KeyError: 'spec'
```

`name` is required, so it is indexed with `[]`; `spec` and `containers` are optional for this report, so they use `.get()` with defaults of the right type.

### 7.8 Every schema error with its location

```python
from jsonschema import Draft202012Validator

schema = {"type": "object", "required": ["name", "replicas"],
          "properties": {"name": {"type": "string"},
                         "replicas": {"type": "integer", "minimum": 1},
                         "ports": {"type": "array", "items": {"type": "integer", "maximum": 65535}}}}
doc = {"replicas": "3", "ports": [80, 70000]}
v = Draft202012Validator(schema)
for err in sorted(v.iter_errors(doc), key=lambda e: list(e.absolute_path)):
    path = "/".join(map(str, err.absolute_path)) or "(root)"
    print(f"{path}: {err.message}")
```

```text
(root): 'name' is a required property
ports/1: 70000 is greater than the maximum of 65535
replicas: '3' is not of type 'integer'
```

Three errors in one pass. A missing key is reported at the object that should contain it (here the root), because the bad value does not exist.

### 7.9 The same rules as a pydantic model

```python
from pydantic import BaseModel, Field, ValidationError

class Service(BaseModel):
    name: str
    replicas: int = Field(ge=1)
    ports: list[int] = []

print(Service(name="orders-api", replicas="3"))
try:
    Service(replicas=0, ports=[80, "http"])
except ValidationError as e:
    print(e)
```

```text
name='orders-api' replicas=3 ports=[]
3 validation errors for Service
name
  Field required [type=missing, input_value={'replicas': 0, 'ports': [80, 'http']}, input_type=dict]
    For further information visit https://errors.pydantic.dev/2.10/v/missing
replicas
  Input should be greater than or equal to 1 [type=greater_than_equal, input_value=0, input_type=int]
    For further information visit https://errors.pydantic.dev/2.10/v/greater_than_equal
ports.1
  Input should be a valid integer, unable to parse string as an integer [type=int_parsing, input_value='http', input_type=str]
    For further information visit https://errors.pydantic.dev/2.10/v/int_parsing
```

Note the first line: pydantic quietly **converted** `"3"` to `3`, while the JSON Schema in 7.8 rejected it. Neither is wrong; choose the behaviour you want. `model_config = {"strict": True}` makes pydantic reject it too.

## 8. Hands-on lab

The full lab is in [`../labs/LAB10_Validate_And_Summarise_A_Deployment_Manifest_Set/README.md`](../labs/LAB10_Validate_And_Summarise_A_Deployment_Manifest_Set/README.md). Summary:

- **Objective:** read a folder of Brewbase Compose and Kubernetes-style YAML files (including a multi-document file), validate each document against the provided JSON Schemas and write a JSON summary of images, tags, ports and environment variables per service, flagging images tagged `latest` or untagged.
- **Environment and cost:** Ubuntu 24.04 (or any OS with Python 3.12+); free; about 75 minutes. `setup.sh` creates `~/c05-lab10` with a virtual environment holding PyYAML 6.0.2 and jsonschema 4.23.0.
- **You will:** use `safe_load_all`, choose a schema per document, collect every error with `iter_errors` and its path, split image references into repository and tag correctly (a registry port such as `:5000` is not a tag), and produce sorted, stable JSON.
- **Validation:** `check.sh` compares your summary with the expected JSON, requires all four planted schema errors with file, document and path, checks exit code 1 with errors and 0 for a valid set, and fails if `yaml.load` is used.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `TypeError: load() missing 1 required positional argument: 'Loader'` | Old tutorial code `yaml.load(f)` with PyYAML 6 | `yaml.safe_load(f)` |
| `expected a single document in the stream` | `safe_load` on a file with `---` separators | `safe_load_all` and skip `None` documents |
| `TypeError: Object of type datetime is not JSON serializable` | YAML/TOML dates or your own datetimes | `json.dumps(..., default=...)` returning `isoformat()` |
| `'NoneType' object has no attribute 'get'` | Key present with an empty value (`env:`) | `doc.get("env") or []` |
| `KeyError: 'spec'` deep in a loop | Optional section missing in one document | `.get()` with typed defaults, or report it as an error |
| Country `NO` became `False`, version `1.10` became `1.1` | YAML 1.1 implicit typing in PyYAML | Quote the values in YAML; check types after loading (C05-L11) |
| All comments disappeared after a script edited a file | PyYAML does not keep comments | ruamel.yaml round-trip mode |
| `TypeError: File must be opened in binary mode` | `tomllib.load` with a text-mode file | `open(path, "rb")` |
| Numbers from a CSV compare wrongly (`"10" < "9"` is `True`) | CSV values are strings | Convert with `int()`/`float()` on read |
| Validator reports only one error | `jsonschema.validate()` stops at the first | `Validator(schema).iter_errors(doc)` |
| Schema accepts obviously bad data | Typo in a schema keyword (`"requird"`) is silently ignored | `Validator.check_schema(schema)` and test the schema with a bad example |
| `yaml.scanner.ScannerError: ... found character '\t'` | Tab used for indentation | Spaces only; configure your editor |

## 10. Best practices

- Load YAML only with `safe_load`/`safe_load_all`; make linters (C05-L17) flag `yaml.load`.
- Dump JSON with `sort_keys=True` (and YAML with a deliberate `sort_keys`) so output is stable and diffable.
- Validate at the edge of your program with a schema, collect every error, and report file, document and path.
- Keep schemas in files next to the data they describe, version them, and test them with one valid and one invalid example.
- Decide per key whether it is required (`[]`, error if missing) or optional (`.get()` with a typed default).
- Treat CSV as untyped text: declare column types in one place and convert on read.
- Use a round-trip library when a program edits files people maintain.
- Never edit structured files with `sed` or string replacement from Python; parse, change, serialise.

## 11. Knowledge check

1. Which `json` function would you use for each: (a) parse the body of an HTTP response you already have as a string; (b) write a report to an open file; (c) produce a string to log?
2. Why is `yaml.load(request_body, Loader=yaml.UnsafeLoader)` dangerous in a webhook handler? What should the code be?
3. This file loads with PyYAML. What Python values do `country`, `version`, `debug` and `port` get, and how would you write it so all four are strings?
   ```yaml
   country: NO
   version: 1.10
   debug: off
   port: 8080
   ```
4. A script processes `k8s/all.yaml`, which has a Deployment, a Service and a trailing `---`. It uses `yaml.safe_load` and fails. Write the loop that processes each real document.
5. Given `deploy` loaded from a Deployment manifest, write an expression that returns the list of container images, and an empty list (not an exception) if `spec.template.spec.containers` is missing or `null`.
6. A colleague validates manifests with `jsonschema.validate(doc, schema)` inside `try/except ValidationError` and prints the message. Users complain that they fix one error, rerun and get the next. What should change, and what should each reported error include?
7. You must convert `inventory.yaml` (with a `last_counted: 2026-11-01` date and nested `locations` lists per item) to JSON and to CSV. What goes wrong with each target if you do nothing special, and how do you handle it?
8. When would you choose pydantic models over JSON Schema, and why might a CI check for Kubernetes manifests prefer JSON Schema's behaviour for `replicas: "3"`?

## 12. Practical assignment

**Task: `confconv.py`, a type-preserving converter.** Write `confconv.py INPUT OUTPUT [--types COL=TYPE,...]` that converts data files, choosing formats from the file extensions:

1. Reads `.json`, `.yaml`/`.yml` (safe loader only), `.toml` (`tomllib`) and `.csv` (`csv.DictReader`).
2. Writes `.json` (indent 2, dates as ISO 8601 strings), `.yaml` (`safe_dump`, original key order) and `.csv` (header from the keys in first-seen order).
3. `--types stock=int,price=float` converts those CSV columns on read; allowed types are `int`, `float`, `str`, `bool`.
4. Refuses clearly, with exit 1 and a message on stderr: CSV output for data that is not a list of flat objects, and TOML output ("tomllib only reads").
5. Exit 2 with a message (no traceback) for unreadable input: parse errors, unknown types, a value that cannot be converted.

**Acceptance criteria:** `stock.csv` (`sku,name,stock,price` with rows `CUP-08,Paper cup 8oz,120,0.05` and `BEAN-01,House blend 1kg,4,18.50`) converted with `--types stock=int,price=float` to JSON gives numbers, not strings; JSON → YAML → CSV round-trips the same rows; a `pyproject.toml` with `released = 2026-11-12` converts to JSON with `"released": "2026-11-12"`; converting that TOML to CSV exits 1; `--types name=int` exits 2.

Hints: [`../exercises/L10_hints.md`](../exercises/L10_hints.md) · Reference solution: [`../exercises/L10_solution.md`](../exercises/L10_solution.md) · Knowledge-check answers: [`../exercises/L10_answers.md`](../exercises/L10_answers.md)

## 13. Lesson summary

- JSON, YAML and TOML load into the same Python types; dates and `None` need care when converting; CSV is all strings.
- `json.load/loads/dump/dumps`; use `indent`, `sort_keys` and `default=` for datetimes; `JSONDecodeError` has line and column.
- PyYAML: `safe_load`, `safe_load_all` for `---` streams, `safe_dump(sort_keys=False)`. Unsafe loaders can run code; PyYAML 6 requires an explicit loader.
- PyYAML follows YAML 1.1: `NO`/`off` become booleans and `1.10` a float. ruamel.yaml keeps comments when editing and defaults to YAML 1.2.
- `tomllib` reads TOML (binary mode, read only); `csv.DictReader`/`DictWriter` handle CSV with explicit type conversion.
- Walk nested data with `[]` for required and `.get()` with typed defaults for optional keys.
- `jsonschema`'s `iter_errors` reports every error with its `absolute_path`; pydantic converts and validates into typed objects and is lenient by default.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the "Input and Output" chapter introduces `json`; the library reference pages for `json`, `csv` and `tomllib` are linked from there.
- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (Adam Bard and contributors): one-page YAML and JSON refreshers to keep beside this lesson.
- [jq Manual](https://jqlang.org/manual/) (jq project): useful for comparing the Python approach with the jq filters from C06-L15 when you decide which tool fits a task.
