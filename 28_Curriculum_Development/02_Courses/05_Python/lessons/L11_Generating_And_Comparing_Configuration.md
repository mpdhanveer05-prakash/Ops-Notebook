---
id: C05-L11
course: C05
module: C05-M3
title: Generating and comparing configuration
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L10]
environment: local
cost: "Free"
tools: ["Ubuntu 24.04 (native, VM or WSL2) or any OS with Python 3.12+", "a virtual environment with PyYAML 6.0.2 and Jinja2 3.1.6"]
diagrams: []
labs: [C05-LAB11]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Generating and comparing configuration

## 1. Lesson introduction

Brewbase runs in three environments: `dev` on a laptop, `staging` with two `orders-api` servers, `prod` with three. Each needs an NGINX upstream block and an `orders-api` settings file. The files are 90 % identical; the differences are a handful of values - host names, server lists, timeouts, a country code. Copying the files by hand and editing them works until the day someone changes the timeout in `prod` and forgets `staging`, or adds a server to one file and not the other. Then the environments drift apart, and "it worked in staging" stops meaning anything.

The common fix is to **generate** configuration: keep one template per file and one small values file per environment, and let a program combine them. The program can also do things people forget: refuse to render when a value is missing, check that values have the right type, show a reviewer exactly what will change, and leave files untouched when nothing changed (so services are not reloaded for nothing). Generation has its own failure modes, though, and most of them come from YAML quietly reading a value differently from how a human meant it.

**The problem this lesson solves:** you will generate configuration files from data and Jinja2 templates per environment, make generation fail loudly on missing or mistyped values, write files idempotently and atomically, produce readable diffs for review, and diagnose the YAML type-coercion and indentation faults that break configuration pipelines.

## 2. Prerequisites

- JSON and YAML in Python, `safe_load`, nested data (C05-L10); YAML syntax (C06-L14).
- Files and `pathlib` (C05-L06); exceptions and exit codes (C05-L08, C05-L09).
- NGINX upstream and server blocks as a reverse proxy (C04 networking, the reverse-proxy lab) - you only need to recognise the directives.
- Install the libraries in your virtual environment: `pip install PyYAML==6.0.2 Jinja2==3.1.6`.

**Self-check:** what does `yaml.safe_load("country: NO")` return? (`{'country': False}`, as you saw in C05-L10.)

## 3. Learning objectives

By the end of this lesson you can:

1. Generate configuration files from data and Jinja2 templates with environment-specific values.
2. Write configuration idempotently, changing a file only when its content differs.
3. Produce a readable diff between the desired and current configuration.
4. Diagnose YAML type-coercion and indentation faults that break a configuration pipeline.

## 4. Conceptual explanation

### 4.1 Templates: text with holes

A **template** is a text file with placeholders that a **template engine** fills in from data. The result of filling it in is called **rendering**. Two options in Python:

- **`string.Template`** (standard library) replaces `$name` or `${name}` with values. `substitute()` raises `KeyError` for a missing value; `safe_substitute()` leaves the placeholder in place. It has no loops or conditions, so it suits one-line messages and very simple files.
- **Jinja2** (third-party, the engine behind Ansible, Flask and many other tools) adds expressions `{{ ... }}`, statements `{% ... %}` for loops and conditions, comments `{# ... #}`, and **filters** written with a pipe, such as `{{ level | upper }}` or `{{ servers | length }}`.

The Jinja2 constructs you will use most in configuration:

| Construct | Example | Effect |
|---|---|---|
| Variable | `{{ server_name }}` | Inserts the value |
| Attribute or key | `{{ s.host }}` | Works for dict keys and object attributes |
| Loop | `{% for s in servers %} ... {% endfor %}` | Repeats a block per item |
| Condition | `{% if s.weight is defined %} weight={{ s.weight }}{% endif %}` | Optional fragments |
| Filter | `{{ log_level \| upper }}`, `{{ x \| default(30) }}`, `{{ names \| join(",") }}`, `{{ data \| tojson }}` | Transforms a value |
| Inline if | `{{ "on" if country in nordic else "off" }}` | Choose between two values |

Two `Environment` options keep generated files tidy: `trim_blocks=True` removes the newline after a `{% ... %}` tag and `lstrip_blocks=True` strips spaces before it, so loops do not leave blank lines. `keep_trailing_newline=True` keeps the final newline of the template, which most tools and `diff` expect.

### 4.2 Missing variables: `StrictUndefined`

By default, Jinja2 renders an unknown variable as an **empty string**. A typo (`{{ keepalvie }}`) or a value missing in one environment silently produces `keepalive ;`, a file that looks generated correctly and fails only when NGINX reads it - or worse, a setting that is silently empty. Creating the environment with **`undefined=StrictUndefined`** makes any use of an undefined variable raise **`jinja2.UndefinedError`** with the variable's name. Rendering then fails on your laptop or in CI instead of on the server.

When a value really is optional, say so in the template: `{{ timeout | default(30) }}` or `{% if tls_cert is defined %}...{% endif %}`. Those are explicit decisions; an accidental gap is not.

### 4.3 Per-environment values and merge rules

A typical layout:

```text
values/base.yaml       keys every environment shares (upstream name, keepalive, log level)
values/dev.yaml        only what differs in dev
values/staging.yaml    only what differs in staging
values/prod.yaml       only what differs in prod
templates/*.j2         one template per output file
```

The generator loads `base.yaml`, then **merges** the environment file over it. You must define the **merge rules**, because there is more than one reasonable choice:

- **Scalars** (strings, numbers): the environment value replaces the base value.
- **Mappings**: usually merged **deeply** - keys from both are kept, the environment wins on conflicts. `{"db": {"host": "a", "pool": 10}}` merged with `{"db": {"pool": 20}}` gives `{"db": {"host": "a", "pool": 20}}`.
- **Lists**: usually **replaced** entirely. Appending is rarely what you want for a server list: prod's three servers should not be added to base's one.

Write these rules down in the generator's docstring; Helm, Ansible and Kustomize each have their own, slightly different, rules, and people assume the one they know.

### 4.4 Validate values before rendering

Templates insert whatever they are given. A boolean `False` renders as the text `False`, a float `1.1` as `1.1`. Since you know what each key must look like, check it after merging and before rendering: types (`country` must be a `str`), formats (two upper-case letters; a version like `1.10`), ranges (ports 1-65535). The schema approach from C05-L10 works here too; for a few keys, a small table of rules in Python is enough. Report every problem with the environment and key name and exit non-zero.

After rendering, validate the **output** with the tool that will consume it if you can: `nginx -t -c file`, `python -m json.tool`, `systemd-analyze verify`, `promtool check config`. The lab ships a small `nginx_check.py` that stands in for `nginx -t` so it runs without NGINX installed.

### 4.5 Idempotent, atomic writes

**Idempotent** means running the generator twice in a row has the same effect as running it once: the second run changes nothing. That matters because tools downstream react to file changes: a configuration management run reloads NGINX when a file's modification time changes, CI commits regenerated files, and a reviewer sees noise. The pattern:

1. Render the new content in memory.
2. If the file exists and its content is identical, do nothing and report `unchanged`.
3. Otherwise write the content to a **temporary file in the same directory**, then **`os.replace(tmp, path)`** to swap it in, and report `changed`.

Step 3 makes the write **atomic**: on Linux, `os.replace` within one filesystem is a rename, which other processes see as happening all at once. A service reading the file sees either the complete old version or the complete new one, never a half-written file - which is what you risk with `open(path, "w")` if the script crashes or the disk fills up halfway. The temporary file must be in the same directory (same filesystem) for the rename to be atomic.

Reporting `changed`/`unchanged` per file (and an overall exit code) lets the caller decide whether to reload a service.

### 4.6 Diffs for human review

Before applying generated changes, especially to production, someone should see what will change. **`difflib.unified_diff(old_lines, new_lines, fromfile=..., tofile=...)`** produces the same format as `diff -u` and `git diff`: a header with `---` (current) and `+++` (desired), then **hunks** that start with `@@ -start,count +start,count @@`, with removed lines prefixed `-`, added lines `+` and context lines a space. Pass lists of lines that keep their line endings (`text.splitlines(keepends=True)`) and print with `sys.stdout.writelines(...)`.

A `--diff` (or `--check`) mode that prints the diff, **writes nothing**, and exits 1 when there are differences is extremely useful in CI: the pipeline fails if the committed files are not what the generator would produce, the same convention `diff` itself and `terraform plan -detailed-exitcode` use.

### 4.7 YAML 1.1 surprises

PyYAML implements YAML 1.1, whose rules for unquoted values (called **implicit typing**) surprise people. All of these were checked with PyYAML 6.0.2:

| You write | You meant | PyYAML gives | Why |
|---|---|---|---|
| `country: NO` | Norway | `False` | `yes/no/on/off/y/n` (any case) are booleans in YAML 1.1 |
| `debug: off` | the word "off" | `False` | same rule |
| `version: 1.10` | version one-ten | `1.1` (float) | looks like a decimal number; trailing zero lost |
| `version: 1.10.2` | a version | `'1.10.2'` | two dots: not a number, stays a string |
| `mode: 010` | ten, or the text 010 | `8` | leading `0` means octal in YAML 1.1 |
| `zip: 012345` | a postcode | `5349` | octal again |
| `time: 22:30` | half past ten | `1350` | base-60 ("sexagesimal") integer: 22 × 60 + 30 |
| `owner: ~` | a tilde | `None` | `~` is null |

YAML 1.2 (2009) removed most of these rules: only `true`/`false` are booleans, and `010` is the decimal 10. Some libraries implement 1.2 (ruamel.yaml by default; Go's yaml.v3 mostly), many tools still use 1.1 rules (PyYAML, Ruby's Psych). The same file can therefore mean different things to two tools. The robust answer is to **quote every string that could look like something else** - `"NO"`, `"1.10"`, `"010"`, `"22:30"` - and to **check types after loading**, because you will not catch every case by eye.

### 4.8 Faults that hide in plain sight

- **Tabs.** YAML forbids tabs for indentation. PyYAML fails with `found character '\t' that cannot start any token` - a clear error, as long as you read the line and column it gives.
- **Wrong indentation that is still valid.** Indenting a key two spaces too far or too little often produces valid YAML with a *different* structure: `timeout` ends up inside `upstream_servers[1]` instead of at the top level. Nothing fails; the value is just not where the template looks. `StrictUndefined` (the top-level key is now missing) and schema validation catch it.
- **Duplicate keys.** `timeout: 30` and later `timeout: 60` in the same mapping is an error in the YAML specification, but PyYAML keeps the **last** value without a warning. A long values file can hide a second definition far below the first. A linter such as `yamllint` reports duplicates (its `key-duplicates` rule), as does ruamel.yaml, which raises an error.
- **Anchors and merge keys.** `&defaults` defines an anchor, `*defaults` refers to it and `<<: *defaults` merges a mapping into another (a YAML 1.1 extension that PyYAML supports). They remove repetition, but a misspelt key in the overriding block (`log_levl: warning`) is simply added next to the inherited `log_level: info` - the override silently does nothing. Prefer the explicit base-plus-environment merge in your generator over anchors in values files, and validate keys against a known list.

### 4.9 Where Ansible takes over

Everything in this lesson - Jinja2 templates, per-environment variables, "changed/unchanged" reporting, `--diff` and check mode - is built into **Ansible**, whose `template` module renders Jinja2 on the control node, compares with the file on each target host, writes only on change, and can notify a handler to reload NGINX. C14-L06 teaches it. A small Python generator is still the right tool when the output is committed to a repository (GitOps), consumed by CI, or when there is no fleet of hosts to manage - and understanding the mechanics here makes Ansible's behaviour unsurprising.

### Key terms

| Term | Meaning |
|---|---|
| Template / render | Text with placeholders; filling them in from data |
| Filter | A Jinja2 function applied with `\|`, such as `upper` or `default` |
| `StrictUndefined` | Jinja2 setting that raises an error for undefined variables |
| Values file | Per-environment data merged over shared defaults |
| Deep merge | Merging nested mappings key by key instead of replacing them |
| Idempotent | Running again changes nothing if nothing needs to change |
| Atomic write | Replace a file in one step (write a temporary file, then rename) |
| Unified diff | The `---`/`+++`/`@@` change format used by `diff -u` and Git |
| Implicit typing | YAML deciding a value's type from how it looks when unquoted |

## 5. Architecture and working principles

### 5.1 The pipeline of a configuration generator

```text
values/base.yaml ─┐
                  ├─ safe_load ─ deep merge ─ validate types ─┐
values/ENV.yaml ──┘                                          ├─ render (StrictUndefined) ─ validate output ─┬─ --diff: unified diff, exit 0/1
templates/*.j2 ──────────────────────────────────────────────┘                                               └─ write if changed (atomic), report
```

1. **Load** each values file with `safe_load`; YAML type rules apply here, so this is where `NO` becomes `False`.
2. **Merge** base and environment with documented rules.
3. **Validate values**: types and formats of the keys you know. Fail with all problems listed.
4. **Render** each template with `StrictUndefined`. A missing variable is an exception naming it.
5. **Validate output** with the consuming tool or a stand-in (`nginx -t`, `nginx_check.py`, `json.loads`).
6. **Compare** with the current file. In diff mode print the difference and stop; otherwise write only changed files atomically and report each as `changed` or `unchanged`.

### 5.2 Working principles

- **Fail before writing.** Every check happens before the first file is touched, so a bad run leaves the previous good configuration in place.
- **Data in YAML, logic in Python, layout in templates.** Templates contain loops and simple conditions; anything clever belongs in the generator where it can be tested.
- **Generate structured formats with serialisers.** JSON output comes from `json.dumps`, YAML from `yaml.safe_dump`; templates are for formats without a Python serialiser (NGINX, `.env`, INI-like files). Templating JSON by hand invites quoting bugs.
- **Same input, same output.** Sort where order does not matter (`dictsort`, `sort_keys=True`), avoid timestamps in generated files, and the second run is a no-op.

## 6. Real-world engineering examples

- **GitOps manifests (illustrative).** A platform team renders Kubernetes manifests for 40 services from one template and a values file per service and environment, commits the output, and runs the generator with `--diff` in CI. A pull request that edits a template shows reviewers the rendered change in all 120 files, not just the template diff.
- **Reload storms.** A configuration job rewrote every NGINX file on every run, even when nothing changed. A file-watcher reloaded NGINX each time - every five minutes on 30 servers - and long uploads were cut off at each reload. Comparing content before writing ended the reloads.
- **Truncated config after a full disk.** A generator wrote `haproxy.cfg` in place with `open(path, "w")`; the disk filled up halfway, HAProxy was restarted by a health check and found half a file. Writing to a temporary file and `os.replace` makes this failure leave the old file intact.
- **The Norway problem.** Lists of country codes containing `NO` are a well-known YAML trap - it has been discussed widely enough to have that nickname. The fix is always the same: quote the value and check types after loading.
- **Silently empty variable.** A template contained `ssl_certificate {{ cert_path }};` and the staging values lacked `cert_path`. Jinja2's default rendered `ssl_certificate ;`, NGINX refused to start, and the deployment tool reported only "reload failed". `StrictUndefined` would have stopped the generator with `'cert_path' is undefined`.

## 7. Technical demonstration

**OS:** any OS with Python 3.12 or newer and the virtual environment from section 2. Outputs recorded with Python 3.13, PyYAML 6.0.2 and Jinja2 3.1.6.

### 7.1 `string.Template` for simple cases

```python
from string import Template

t = Template("upstream $name { server $host:$port; }")
print(t.substitute(name="orders_api", host="10.20.0.11", port=3000))
try:
    t.substitute(name="orders_api", host="10.20.0.11")
except KeyError as e:
    print("KeyError:", e)
print(t.safe_substitute(name="orders_api"))
```

```text
upstream orders_api { server 10.20.0.11:3000; }
KeyError: 'port'
upstream orders_api { server $host:$port; }
```

`substitute` fails loudly on a missing value (good); `safe_substitute` leaves placeholders in the output (useful only when a second pass fills them).

### 7.2 Jinja2 loops, conditions and filters

```python
from jinja2 import Environment

src = """upstream {{ name }} {
{% for s in servers %}
    server {{ s.host }}:{{ s.port }}{% if s.backup %} backup{% endif %};
{% endfor %}
}
# log level {{ level | upper }}, {{ servers | length }} servers, timeout {{ timeout | default(30) }}s
"""
servers = [{"host": "10.20.0.11", "port": 3000, "backup": False},
           {"host": "10.20.0.12", "port": 3000, "backup": True}]
env = Environment(trim_blocks=True, lstrip_blocks=True)
print(env.from_string(src).render(name="orders_api", servers=servers, level="info"))
```

```text
upstream orders_api {
    server 10.20.0.11:3000;
    server 10.20.0.12:3000 backup;
}
# log level INFO, 2 servers, timeout 30s
```

`timeout` was not passed, and `default(30)` supplied it on purpose. Without `trim_blocks` and `lstrip_blocks`, each `{% for %}` and `{% endfor %}` line would leave an empty line behind.

### 7.3 The default `Undefined` versus `StrictUndefined`

```python
from jinja2 import Environment, StrictUndefined, UndefinedError

print(repr(Environment().from_string("keepalive {{ keepalive }};").render()))
try:
    Environment(undefined=StrictUndefined).from_string("keepalive {{ keepalive }};").render()
except UndefinedError as e:
    print("UndefinedError:", e)
```

```text
'keepalive ;'
UndefinedError: 'keepalive' is undefined
```

The first line is a broken NGINX directive produced without any error. The second is the behaviour you want in every generator.

### 7.4 YAML 1.1 coercion, measured

```python
import yaml

print(yaml.safe_load("a: no\nb: yes\nc: on\nd: off\ne: 010\nf: 0o10\ng: 1.10\nh: 1.10.2\n"
                     "i: 22:30\nj: ~\nk: 012345\nl: 0x1F"))
```

```text
{'a': False, 'b': True, 'c': True, 'd': False, 'e': 8, 'f': '0o10', 'g': 1.1, 'h': '1.10.2', 'i': 1350, 'j': None, 'k': 5349, 'l': 31}
```

Note `f`: the YAML 1.2 octal spelling `0o10` is just a string to PyYAML, while `010` is octal. ruamel.yaml (YAML 1.2 by default) loads `NO` as `'NO'` and `010` as `10`.

### 7.5 Duplicate keys and merge keys

```python
import yaml

print(yaml.safe_load("timeout: 30\nreplicas: 2\ntimeout: 60\n"))
print(yaml.safe_load("""
defaults: &defaults
  replicas: 2
  log_level: info
prod:
  <<: *defaults
  replicas: 6
  log_levl: warning
"""))
```

```text
{'timeout': 60, 'replicas': 2}
{'defaults': {'replicas': 2, 'log_level': 'info'}, 'prod': {'replicas': 6, 'log_level': 'info', 'log_levl': 'warning'}}
```

No warning in either case. In the second, prod still logs at `info`: the misspelt override was added as a new key. ruamel.yaml raises `DuplicateKeyError` for the first document; `yamllint` reports both duplicate keys and, with a schema or a key list in your generator, the unknown `log_levl`.

### 7.6 Deep merge of base and environment values

```python
def merge(base, override):
    out = dict(base)
    for key, value in override.items():
        if isinstance(value, dict) and isinstance(out.get(key), dict):
            out[key] = merge(out[key], value)      # mappings: merge key by key
        else:
            out[key] = value                       # scalars and lists: replace
    return out

base = {"keepalive": 16, "db": {"host": "postgres", "pool": 10}, "servers": ["a"]}
prod = {"keepalive": 64, "db": {"pool": 40}, "servers": ["p1", "p2", "p3"]}
print(merge(base, prod))
```

```text
{'keepalive': 64, 'db': {'host': 'postgres', 'pool': 40}, 'servers': ['p1', 'p2', 'p3']}
```

### 7.7 Idempotent, atomic write

```python
import os, tempfile
from pathlib import Path

def write_if_changed(path: Path, text: str) -> bool:
    if path.exists() and path.read_text(encoding="utf-8") == text:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)
    return True

p = Path("out/staging/orders-api.env")
for attempt in (1, 2):
    print(attempt, "changed" if write_if_changed(p, "COUNTRY=NO\n") else "unchanged")
```

```text
1 changed
2 unchanged
```

Run the whole script again and both lines say `unchanged`: the file is already right. `tempfile.mkstemp` creates the file with permissions 0600; if the target must be readable by a service user, `os.chmod` the temporary file before the replace, or copy the old file's mode.

### 7.8 A unified diff for review

```python
import difflib, sys

old = ["COUNTRY=False\n", "API_VERSION=1.1\n", "LOG_LEVEL=INFO\n"]
new = ["COUNTRY=NO\n", "API_VERSION=1.10\n", "LOG_LEVEL=INFO\n"]
sys.stdout.writelines(difflib.unified_diff(old, new, fromfile="current/orders-api.env",
                                           tofile="desired/orders-api.env"))
```

```text
--- current/orders-api.env
+++ desired/orders-api.env
@@ -1,3 +1,3 @@
-COUNTRY=False
-API_VERSION=1.1
+COUNTRY=NO
+API_VERSION=1.10
 LOG_LEVEL=INFO
```

`@@ -1,3 +1,3 @@` means "three lines starting at line 1 in the old file become three lines starting at line 1 in the new one". The unchanged `LOG_LEVEL` line is context.

## 8. Hands-on lab

The full lab is in [`../labs/LAB11_The_Config_Generator_That_Broke_Staging/README.md`](../labs/LAB11_The_Config_Generator_That_Broke_Staging/README.md). Summary:

- **Scenario (broken start):** a provided generator renders the NGINX upstream and `orders-api` settings from YAML values files. Staging NGINX refuses to start and `orders-api` reads the wrong feature flag.
- **Environment and cost:** Ubuntu 24.04 (or any OS with Python 3.12+ and Bash); free; about 60 minutes. `setup.sh` creates `~/c05-lab11` with a virtual environment (PyYAML 6.0.2, Jinja2 3.1.6) and renders all three environments so you can see the symptoms.
- **You will:** find a country code parsed as a boolean, a version parsed as a float and a missing template variable; fix them with quoting, `StrictUndefined` and a validation step; make writes idempotent and atomic; and add a `--diff` mode.
- **Validation:** `check.sh` fails after setup and passes when all three environments render, the shipped validator (`nginx_check.py`, standing in for `nginx -t`) accepts the NGINX files, staging gets `COUNTRY=NO`, `API_VERSION=1.10` and the right flag, a second run reports no changes, `--diff` works, and re-introducing each fault makes the generator fail.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Generated file contains `False`, `True` or `None` where a word was expected | YAML 1.1 turned `NO`/`off`/`~` into bool/None | Quote the value; validate types before rendering |
| Version `1.10` appears as `1.1`; `010` as `8`; `22:30` as `1350` | Float, octal and base-60 implicit typing | Quote; check `isinstance(v, str)` for such keys |
| Directive with an empty argument (`keepalive ;`) | Undefined variable rendered as empty string | `undefined=StrictUndefined` |
| `jinja2.exceptions.UndefinedError: 'dict object' has no attribute 'weight'` | Optional key accessed directly with `StrictUndefined` | `{% if s.weight is defined %}` or `s.weight \| default(1)` |
| Blank lines everywhere in the output | Block tags leave their newline | `trim_blocks=True, lstrip_blocks=True` |
| Diff shows a change on the last line only | Template lost its trailing newline | `keep_trailing_newline=True` |
| Every run reports `changed` | Output contains a timestamp, random order or different line endings | Remove timestamps; sort; write with `newline` handling consistent |
| A value you set in prod is ignored | Wrong indentation moved the key elsewhere, or a misspelt override next to a merge key | Validate known keys; `StrictUndefined`; `yamllint` |
| `found character '\t' that cannot start any token` | Tab in YAML indentation | Spaces only |
| Prod has base's single server added to its list | Merge appended lists | Replace lists in your merge rules |
| Service cannot read the generated file | `mkstemp` created it with mode 0600 | `os.chmod` before `os.replace` |
| `OSError: [Errno 18] Invalid cross-device link` | Temporary file on another filesystem (for example `/tmp`) | Create the temporary file in the target directory |

## 10. Best practices

- Use `StrictUndefined` in every Jinja2 environment that renders configuration; use `default()` only on purpose.
- Quote strings in values files that could be read as booleans, numbers or null; validate types after loading anyway.
- Document merge rules; replace lists, merge mappings.
- Validate values before rendering and output after rendering, before any file is written.
- Write only when content differs, atomically, and report `changed`/`unchanged` per file.
- Offer `--diff`/`--check` that writes nothing and exits 1 on differences; run it in CI.
- Generate JSON and YAML with serialisers, not templates.
- Keep generated files reproducible: sorted, no timestamps, a "generated - do not edit" header.
- Lint values files with `yamllint` (duplicate keys, tabs, truthy values) as part of the pipeline.

## 11. Knowledge check

1. When is `string.Template` enough, and what does Jinja2 add that configuration generators need?
2. A template contains `proxy_read_timeout {{ proxy_read_timeout }}s;`. The staging values omit the key. What is rendered with Jinja2's defaults, what happens later, and what one-line change makes the generator fail instead?
3. Predict what PyYAML loads for each value, then say how to write it so the program receives what the author meant: `country: NO`, `version: 1.10`, `umask: 022`, `backup_time: 02:30`, `enabled: on`.
4. Base values have `servers: [a]` and `db: {host: pg, pool: 10}`. Prod has `servers: [p1, p2]` and `db: {pool: 30}`. With the merge rules from this lesson, what are `servers` and `db` after merging? Why are lists replaced rather than appended?
5. Explain why writing with `open(path, "w").write(text)` can break a running service, and describe the atomic alternative. Why must the temporary file be in the same directory?
6. A generator runs every 10 minutes from cron and NGINX is reloaded whenever the file's modification time changes. Users report dropped connections every 10 minutes. What is wrong with the generator and how do you prove the fix?
7. In this unified diff hunk header, what do the numbers mean: `@@ -12,4 +12,5 @@`?
8. A values file has `log_level: info` near the top and `log_level: debug` 200 lines further down. What does PyYAML do, and which tools would have caught it?

## 12. Practical assignment

**Task: Prometheus targets and hosts entries from one values file.** Write `render_targets.py VALUES.yaml [--out DIR] [--check]` for a values file like this:

```yaml
env: staging
domain: staging.brewbase.local
services:
  orders-api:
    port: 3000
    hosts: [{name: orders1, ip: 10.20.0.11}, {name: orders2, ip: 10.20.0.12}]
  inventory-api:
    port: 8000
    hosts: [{name: inv1, ip: 10.20.0.21}]
```

It must:

1. Write `OUT/<env>-targets.json` in Prometheus file-based service discovery format - a list of `{"targets": ["host.domain:port", ...], "labels": {"env": ..., "service": ...}}`, one entry per service, sorted by service name - produced with `json.dumps(..., indent=2, sort_keys=True)`, not a template.
2. Write `OUT/<env>.hosts` from a Jinja2 template with `StrictUndefined`: one `IP  name.domain name` line per host, services in name order.
3. Validate before writing: required keys `env`, `domain`, `services`; every port an integer 1-65535 (a quoted `"8000"` is an error); every `ip` a valid IP address (use `ipaddress.ip_address`). Report all problems and exit 2.
4. Write each file only when its content changed, atomically, printing `changed: PATH` or `unchanged: PATH`.
5. `--check` prints a unified diff for each file that would change, writes nothing, and exits 1 if anything differs, 0 otherwise.

**Acceptance criteria:** first run reports two `changed` lines and produces the targets shown in the solution; the second run reports two `unchanged`; changing a port makes `--check` print a diff and exit 1; `port: "8000"` and an IP of `10.20.0.321` together produce two error lines and exit 2; removing `domain` exits 2 and names it.

Hints: [`../exercises/L11_hints.md`](../exercises/L11_hints.md) · Reference solution: [`../exercises/L11_solution.md`](../exercises/L11_solution.md) · Knowledge-check answers: [`../exercises/L11_answers.md`](../exercises/L11_answers.md)

## 13. Lesson summary

- Generate configuration from templates plus per-environment values instead of copying files; document merge rules (mappings merged, lists replaced).
- `string.Template` for simple substitution; Jinja2 for loops, conditions and filters, with `trim_blocks`, `lstrip_blocks` and `keep_trailing_newline` for clean output.
- `StrictUndefined` turns missing variables into errors; validate value types before rendering and the output after.
- Idempotent writes: compare first, then write a temporary file in the same directory and `os.replace` it; report changed/unchanged.
- `difflib.unified_diff` produces reviewable diffs; a `--diff` mode that exits 1 on differences belongs in CI.
- YAML 1.1 in PyYAML: `NO`/`on`/`off` are booleans, `1.10` is a float, `010` is octal, `22:30` is base 60. Quote and validate. Tabs, duplicate keys and merge keys hide further mistakes.
- Ansible's `template` module (C14-L06) packages the same ideas for fleets of hosts.

## 14. Further learning

Optional. This lesson is complete without these.

- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (Adam Bard and contributors): the YAML page lists the implicit types, anchors and merge keys in one screen.
- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the standard-library tour introduces `string.Template`; the `difflib`, `tempfile` and `os.replace` reference pages are linked from the library index.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapters on reading and writing files give more practice with the file-handling side of generators.
