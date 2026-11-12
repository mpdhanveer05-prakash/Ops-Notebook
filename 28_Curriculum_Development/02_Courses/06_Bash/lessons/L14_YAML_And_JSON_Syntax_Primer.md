---
id: C06-L14
course: C06
module: C06-M5
title: YAML and JSON syntax primer
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L03, C01-L13]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "jq 1.7.1 (Ubuntu 24.04 archive)", "yamllint 1.33 (Ubuntu 24.04 archive; EPEL on Rocky 9)", "Python 3 with PyYAML (python3-yaml) and json.tool", "In-browser YAML/JSON checker (CHK-YAML) on the course website"]
diagrams: [C06-D06]
labs: [C06-LAB14]
browser: {runtime: checker, mode: full, engine: CHK-YAML}
deprecations: [DEP-29]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# YAML and JSON syntax primer

## 1. Lesson introduction

From here on, almost every tool in this curriculum is configured with **YAML** or speaks **JSON**: Docker Compose files (C10), GitHub Actions and GitLab CI pipelines (C11), Ansible playbooks (C14), Kubernetes manifests (C15), cloud-init user data, and the output of `kubectl`, cloud CLIs and every REST API. A Brewbase deployment last month failed because a Kubernetes manifest had one line indented by three spaces instead of four. Another time the Norwegian store disappeared from a report because its country code `NO` had silently become the boolean `false`.

Both formats look simple, and both have strict rules that are easy to break and hard to see. This lesson is the syntax primer the later courses rely on. C01-L13 introduced the two formats as ways to store structured text; here you learn to write them correctly, predict how a value will be typed, and validate files before a pipeline or a cluster does it for you.

**The problem this lesson solves:** you will write valid JSON and YAML, read the error messages that tools print, avoid the YAML typing traps, and check files with `jq`, `python3 -m json.tool` and `yamllint`.

## 2. Prerequisites

- Text files, encodings and line endings; first look at CSV, JSON and YAML (C01-L13).
- Editing files and running commands in Bash (C06-L03).
- A terminal editor that can show whitespace (`nano` with `Alt+P`, or `:set list` in vim).

**Self-check:** in C01-L13, which of CSV, JSON and YAML could represent a menu item with a *list* of allergens without inventing your own convention? (JSON and YAML; CSV has only flat rows.)

## 3. Learning objectives

By the end of this lesson you can:

1. Write valid JSON and explain its strict rules on quoting, commas, comments and types.
2. Write valid YAML mappings, sequences, scalars and multi-line strings with correct indentation.
3. Predict how YAML will type an unquoted value and quote values that would be misread.
4. Validate files with jq, python -m json.tool and yamllint and fix the errors they report.

## 4. Conceptual explanation

### 4.1 One data model, two notations

JSON and YAML describe the same kind of data: a **tree** built from a few types.

| Concept | JSON name | YAML name | Example |
|---|---|---|---|
| key → value pairs | object | mapping | a menu item |
| ordered list | array | sequence | its allergens |
| text | string | scalar (string) | `"Flat white"` |
| number | number | scalar (int/float) | `340` |
| true/false | boolean | scalar (bool) | `true` |
| nothing | null | null | `null`, `~` |

A program that loads either file gets the same in-memory structure: dictionaries, lists, strings, numbers, booleans and null. That is why you can convert between them (C06-L16) and why the rest of this course talks about **paths** such as `.sizes[0].ml` that work for both.

### 4.2 JSON: small and strict

JSON (RFC 8259) has exactly six value types: **object** `{ }`, **array** `[ ]`, **string**, **number**, **boolean** (`true`, `false`) and **null**. Its rules are few and absolute:

- **Strings and keys use double quotes only.** `'name'` and unquoted `name` are errors.
- **Commas separate, they do not terminate.** No comma after the last element of an object or array (`{"a": 1,}` is invalid).
- **No comments.** `//` and `#` are errors. (Formats like JSONC and JSON5 allow them; tools such as VS Code settings accept them; `jq` and most APIs do not.)
- **Literals are lowercase:** `true`, `false`, `null` - not `True`, `NULL`.
- **Numbers** are decimal, without leading zeros (`07` is invalid), without `+`, without hex; `1.5e3` is allowed. NaN and infinity are not.
- **Text is UTF-8** (C01-L13); special characters in strings are escaped: `\"`, `\\`, `\n`, `\t`, `é`.
- **Whitespace between tokens is insignificant**, so indentation is cosmetic and a whole document can be one line - which is how APIs usually send it.

Duplicate keys are not forbidden by the grammar, but behaviour is undefined (most parsers keep the last one); never rely on it.

### 4.3 YAML: structure by indentation

YAML ("YAML Ain't Markup Language") is designed for humans to write. Structure comes from **indentation** and a few indicators instead of brackets.

**Mappings** are `key: value` lines - a colon *followed by a space*. Nested mappings are indented under their key:

```yaml
service:
  name: orders-api
  port: 8080
```

**Sequences** are lines starting with `- ` (dash, space) at the same indentation:

```yaml
allergens:
  - milk
  - nuts
```

**A list of mappings** - the shape of Compose services' ports, Kubernetes containers and CI steps - puts the first key on the dash line and the following keys aligned with it:

```yaml
containers:
  - name: orders-api
    image: brewbase/orders-api:1.4.2
  - name: log-shipper
    image: brewbase/shipper:2.0
```

`name` and `image` are keys of the same mapping, so `image` starts exactly under `name` (two columns after the dash). One space more or less changes the meaning or breaks the file.

Indentation rules:

- **Spaces only.** A TAB character in indentation is an error ("found character '\t' that cannot start any token").
- **Any consistent number of spaces** works; two is the convention in all the tools we use.
- Items of one mapping or sequence must start at **exactly the same column**.
- A sequence under a key may be indented (`  - item`) or not (`- item` at the key's column); both are valid, but be consistent - yamllint can enforce one style.

**Flow style** is YAML's JSON-like inline form: `branches: [main, release]`, `resources: {cpu: 1, memory: 512Mi}`. It is handy for short lists.

**Comments** start with `#` (preceded by a space when on the same line as data) and run to the end of the line.

### 4.4 Scalars and quoting

A YAML scalar can be written **plain** (unquoted), **single-quoted** or **double-quoted**:

- `'single quotes'` - everything literal; a single quote inside is written twice: `'it''s'`.
- `"double quotes"` - backslash escapes work: `"line1\nline2"`, `"tab\there"`.
- plain - convenient, but the loader **guesses the type** from the text, and plain scalars cannot start with indicators such as `*`, `&`, `!`, `{`, `[`, `@` or a backtick, nor contain `: ` or ` #`.

Quote whenever a string contains `: ` or ` #`, starts with a special character, or **looks like something else** - the next section.

### 4.5 How YAML types plain values: 1.1 vs 1.2

The loader decides the type of every plain scalar with a set of rules called a **schema**. Two versions of the YAML specification are in use, and they disagree:

| Plain value | YAML 1.1 loaders (PyYAML, Ruby's Psych, older libraries; Ansible's parser) | YAML 1.2 core schema (yq v4, go-yaml v3 in Kubernetes tools, ruamel.yaml default) |
|---|---|---|
| `yes`, `no`, `on`, `off`, `y`, `n` (any case) | **boolean** | string |
| `true`, `false`, `True`, `FALSE` | boolean | boolean |
| `NO` (Norway) | **false** | string `NO` |
| `1.10` | float **1.1** | float **1.1** |
| `3.10` | float **3.1** | float **3.1** |
| `010` | **8** (octal) | 10 |
| `0o10` | string | 8 |
| `0x1F` | 31 | 31 |
| `12:30` | **750** (base 60) | string |
| `1e3` | string | float 1000.0 |
| `2026-11-12` | date (PyYAML) | string (or timestamp, if the tool enables it) |
| `~`, `null`, empty value | null | null |

(The YAML 1.1 column was checked with PyYAML 6.0; the 1.2 column follows the specification's core schema - this lesson's checker on the website uses those 1.2 rules.)

The famous traps:

- **The "Norway problem":** `country: NO` becomes `false` in a 1.1 loader. So do `answer: no`, `debug: off`, and GitHub Actions' own top-level key `on:` - PyYAML loads it as the boolean `True` (GitHub's parser handles it, but your own scripts that read workflows with PyYAML will not find a key called `"on"`).
- **Version strings:** `python: 3.10` is the number 3.1 in *both* versions. Kubernetes `apiVersion: v1` is safe (it starts with a letter), but `version: 1.10` is not. Quote versions: `"3.10"`.
- **Leading zeros:** `mode: 0644` is octal 420 in YAML 1.1 and decimal 644 in 1.2 - quote file modes (Ansible's documentation asks for exactly this).
- **Times and ports:** `22:22` used to be parsed as a base-60 number in 1.1; Compose files quote port mappings (`"8080:8080"`) partly for this reason.

The rule that works under both versions: **quote every string that could look like a boolean, number, date or time.** It costs two characters and removes the guesswork. yamllint's `truthy` rule warns about unquoted yes/no/on/off.

### 4.6 Multi-line strings

YAML has two **block scalar** styles for text that spans lines:

- **Literal `|`** keeps newlines exactly - for scripts, certificates, config snippets, a message of the day.
- **Folded `>`** joins lines with spaces (a blank line becomes a newline) - for long prose.

A **chomping indicator** after `|` or `>` controls the final newline: none = keep one (**clip**), `-` = remove it (**strip**), `+` = keep all trailing blank lines (**keep**). The content is indented under the key; the indentation is removed from the value.

```yaml
a: |
  l1
  l2
b: >
  l1
  l2
c: |-
  l1
  l2
```

loads as `a = "l1\nl2\n"`, `b = "l1 l2\n"`, `c = "l1\nl2"`. A plain scalar continued over several indented lines is *folded* like `>`, but without a final newline and with all the type-guessing of plain scalars - which is why a multi-line `motd:` written without `|` turns into one long line (LAB14 file 09).

### 4.7 Documents, anchors and aliases

- **Several documents in one file** are separated by a line `---` (and may end with `...`). Kubernetes manifests often hold a Deployment and a Service in one file this way; tools process each document separately (`yq` addresses them with `documentIndex`, C06-L16).
- **Anchors and aliases** reuse a node: `&name` labels it, `*name` refers to it. The merge key `<<: *name` copies a mapping's keys into another and lets you override some:

```yaml
base: &defaults {cpu: 1, mem: 512}
web:
  <<: *defaults
  mem: 1024
```

loads `web` as `{cpu: 1, mem: 1024}`. Anchors keep large CI and Compose files DRY, but they make files harder to read and the merge key belongs to YAML 1.1 (most tools still support it). Support differs between tools (some CI systems long rejected anchors), so check the tool's documentation before relying on them.

### 4.8 YAML is (almost) a superset of JSON

Every JSON document is also valid YAML 1.2: flow mappings `{ }`, flow sequences `[ ]` and double-quoted strings are YAML syntax. So `yq` and PyYAML can read JSON files directly - section 7.1 loads `item.json` with a YAML loader and gets the same tree. "Almost": a few edge cases differ (for example duplicate keys, which YAML forbids, and very long keys), and a YAML 1.1 loader still applies its own scalar rules. The reverse is not true: YAML features such as comments, anchors and block scalars have no JSON equivalent.

### 4.9 Where you will meet them

| File | Format | Course |
|---|---|---|
| `compose.yaml` (Docker Compose) | YAML | C10 |
| `.github/workflows/*.yml`, `.gitlab-ci.yml` | YAML | C11 |
| Ansible playbooks, inventories | YAML | C14 |
| Kubernetes manifests, Helm values | YAML | C15 |
| cloud-init `#cloud-config` user data | YAML | C02, C12 |
| `package.json`, API responses, `kubectl -o json`, cloud CLI output, Terraform state | JSON | C05, C06-L15, C12 |

**What changed (DEP-29):** older guides show Compose files starting with `version: "3.8"` and run them with the `docker-compose` (v1, Python) command. Compose v1 stopped receiving updates in July 2023; use `docker compose` (v2). The current Compose specification ignores the top-level `version` key and v2 warns that it is obsolete - leave it out. C06-L16 removes it from files with yq.

### 4.10 Validators

- **`jq empty file.json`** (or `jq . file.json`) parses JSON; on error it prints the problem with a line and column and exits non-zero. `jq` 1.7 is in the Ubuntu 24.04 archive.
- **`python3 -m json.tool file.json`** parses and pretty-prints JSON with Python's standard library - available wherever Python is.
- **`yamllint file.yaml`** checks YAML *syntax* (it uses a YAML parser) and *style*: indentation, trailing spaces, line length, truthy values, key duplicates, document start. Each finding is a warning or an error, with line and column. Configure it per project in `.yamllint` (or `.yamllint.yaml`), for example:

```yaml
extends: default
rules:
  line-length: {max: 120}
  truthy: {check-keys: false}       # allow GitHub Actions' "on:" key
  document-start: disable
```

`yamllint -d relaxed` uses a built-in lenient preset. A file can pass yamllint and still contain the *wrong values* (an unquoted `NO`), so validation in CI also loads the file and checks key values or uses a schema (Kubernetes `kubectl apply --dry-run=server`, `docker compose config`, C11 and C15).

### Key terms

- **Object / mapping; array / sequence; scalar:** the building blocks.
- **Block style / flow style:** indentation-based YAML / JSON-like inline YAML.
- **Schema (YAML 1.1 vs 1.2 core):** the rules that type plain scalars.
- **Literal `|`, folded `>`, chomping `-`/`+`:** multi-line string styles.
- **Document `---`; anchor `&`, alias `*`, merge `<<`.**
- **Linter (yamllint):** checks syntax and style, not meaning.

## 5. Architecture and working principles

### 5.1 One tree, two spellings

```mermaid
%% C06-D06 The same data in JSON and YAML
flowchart LR
    J["<b>JSON</b><br/>{<br/>&nbsp;&quot;id&quot;: 3,<br/>&nbsp;&quot;name&quot;: &quot;Flat white&quot;,<br/>&nbsp;&quot;price_cents&quot;: 340,<br/>&nbsp;&quot;available&quot;: true,<br/>&nbsp;&quot;allergens&quot;: [&quot;milk&quot;],<br/>&nbsp;&quot;supplier&quot;: null,<br/>&nbsp;&quot;sizes&quot;: [{...}, {...}]<br/>}<br/><i>braces, brackets, quotes, commas</i>"]
    T(("one data tree"))
    subgraph TREE[" "]
      O["object (mapping)"] --> K1["id: number 3"]
      O --> K2["name: string"]
      O --> K3["price_cents: number 340"]
      O --> K4["available: boolean true"]
      O --> K5["allergens: array (sequence)"] --> A1["string milk"]
      O --> K6["supplier: null"]
      O --> K7["sizes: array"] --> S1["object: name small, ml 180"]
      K7 --> S2["object: name large, ml 300"]
    end
    Y["<b>YAML</b><br/>id: 3<br/>name: Flat white<br/>price_cents: 340<br/>available: true<br/>allergens:<br/>&nbsp;&nbsp;- milk<br/>supplier: null<br/>sizes:<br/>&nbsp;&nbsp;- name: small<br/>&nbsp;&nbsp;&nbsp;&nbsp;ml: 180<br/>&nbsp;&nbsp;- name: large ...<br/><i>indentation, key: value, - items</i>"]
    J -- "json.load / jq" --> T
    Y -- "yaml.safe_load / yq" --> T
    T --- O
```

*Figure C06-D06: The same data in JSON and YAML. Both files describe one tree; a loader turns either into the same objects, arrays and scalars.*

1. On the left, JSON marks structure explicitly: braces for objects, brackets for arrays, double quotes for every string and key, commas between elements.
2. On the right, YAML marks the same structure with indentation, `key: value` and `- ` for sequence items; quotes are optional where the value cannot be misread.
3. A loader (`json.load`, `jq`, `yaml.safe_load`, `yq`) parses either file into the tree in the middle: one object with seven keys, two of which hold arrays.
4. Tools then work on the tree, not on the text - which is why a path such as `.sizes[1].ml` (300) means the same thing in both files, and why converting one format to the other is lossless for data (but drops YAML comments).

*Alt text: A concept diagram. On the left, a JSON document for one menu item; on the right, the same item in YAML. Both point to one data tree in the middle: an object with the keys id (number 3), name (string), price_cents (number), available (boolean), allergens (an array with one string), supplier (null) and sizes (an array of two objects with name and ml). Labels show that JSON marks structure with braces, brackets, quotes and commas, while YAML marks it with indentation, "key: value" and "- " for list items.*

### 5.2 What a loader does

1. **Read bytes and decode** (UTF-8; a BOM or another encoding causes errors - C01-L13).
2. **Scan** into tokens: indentation changes, `-`, `:`, quotes, brackets. TABs and stray characters fail here ("found character that cannot start any token").
3. **Parse** tokens into nodes (mappings, sequences, scalars). Bad indentation fails here ("expected <block end>", "mapping values are not allowed here").
4. **Resolve tags**: decide each plain scalar's type with the schema (YAML 1.1 or 1.2). This step never fails - it just guesses, which is where `NO` becomes `false`.
5. **Construct** native objects for the program.

Errors from steps 2-3 carry a line and column. The line reported is where the parser *noticed* the problem, which is often one line after the real mistake (an indentation error on line 6 is reported when line 7 does not fit). Step 4 problems produce no error at all - only wrong values.

### 5.3 Working principles

- **Two spaces, never TABs**; configure your editor to show whitespace and to insert spaces for YAML.
- **Quote strings that could be read as something else**: versions, country codes, yes/no/on/off, times, modes, anything with leading zeros.
- **Use `|` for text that must keep its lines**, `>` for long prose.
- **Validate in two layers:** syntax (jq, yamllint) and values (load and compare, or a schema).
- **Keep machine-written files in JSON and human-written files in YAML** - JSON's strictness is a feature for generated data.
- **Never edit structured files with sed** when a path-aware tool exists (C06-L15, C06-L16).

## 6. Real-world engineering examples

Illustrative scenarios:

- **The Norway problem in a store list.** A reporting job read `stores.yaml` with PyYAML. Oslo's `country: NO` loaded as `false`, the join on country code failed, and Norway vanished from the monthly revenue report until someone quoted the value.
- **The Python 3.1 runner.** A CI matrix listed `python: [3.9, 3.10, 3.11]`. The YAML parser turned `3.10` into `3.1`, and the setup step failed to find Python 3.1. Quoting the versions (`["3.9", "3.10", "3.11"]`) fixed it - a mistake common enough that CI documentation warns about it.
- **One space in a Kubernetes manifest.** A container's `image:` was indented one space deeper than its `name:`. The apply failed with "mapping values are not allowed in this context". LAB14 file 04 reproduces it.
- **The trailing comma.** A developer hand-edited `package.json` and left a comma after the last script. Every build broke with a parse error from the package manager. Editors with JSON validation, and `jq empty` in a pre-commit hook (C06-L20), catch it in seconds.
- **The motd that became one line.** cloud-init wrote a three-line maintenance notice as a single line because the value was a plain multi-line scalar. Changing `motd:` to `motd: |` kept the lines.

## 7. Technical demonstration

On ubu1 (install the tools once: `sudo apt-get install -y jq yamllint python3-yaml`; on rocky1 `sudo dnf install -y epel-release && sudo dnf install -y jq yamllint python3-pyyaml`). Python and PyYAML outputs below were produced with Python 3.13 and PyYAML 6.0; `jq` and `yamllint` output is described from their documented formats, because those two tools were not available on the machine used to write this lesson - run them yourself and compare.

### 7.1 The same item in both formats

Create `item.json` and `item.yaml` with the contents shown in Figure C06-D06 (full versions):

```bash
mkdir -p ~/c06-l14 && cd ~/c06-l14
cat > item.json <<'EOF'
{
  "id": 3,
  "name": "Flat white",
  "price_cents": 340,
  "available": true,
  "allergens": ["milk"],
  "supplier": null,
  "sizes": [{"name": "small", "ml": 180}, {"name": "large", "ml": 300}]
}
EOF
cat > item.yaml <<'EOF'
# the same menu item in YAML
id: 3
name: Flat white
price_cents: 340
available: true
allergens:
  - milk
supplier: null
sizes:
  - name: small
    ml: 180
  - name: large
    ml: 300
EOF
python3 -c '
import json, yaml
j = json.load(open("item.json")); y = yaml.safe_load(open("item.yaml"))
print(j == y, yaml.safe_load(open("item.json")) == j)'
```

```text
True True
```

Both files load to the same tree, and a YAML loader reads the JSON file too (section 4.8).

### 7.2 Validating and reformatting JSON

```bash
python3 -m json.tool --compact item.json
jq -c . item.json
```

```text
{"id":3,"name":"Flat white","price_cents":340,"available":true,"allergens":["milk"],"supplier":null,"sizes":[{"name":"small","ml":180},{"name":"large","ml":300}]}
```

Both print the same compact line (jq's `-c`). Now break it:

```bash
printf '{"a": 1,}' > bad.json
python3 -m json.tool bad.json; echo "exit=$?"
jq empty bad.json; echo "exit=$?"
```

```text
Illegal trailing comma before end of object: line 1 column 8 (char 7)
exit=1
```

That message is from Python 3.13; Python 3.12 (Ubuntu 24.04) words the same error as `Expecting property name enclosed in double quotes: line 1 column 9 (char 8)`. jq reports a parse error with a line and column and exits 2 (jq 1.7 wording differs by version). Whatever the wording, look at the position and the character just before it.

### 7.3 Watching YAML guess types

```bash
cat > types.yaml <<'EOF'
country: NO
version: 1.10
quoted: "1.10"
port: "8080:8080"
on: push
EOF
python3 -c 'import yaml; print(yaml.safe_load(open("types.yaml")))'
```

```text
{'country': False, 'version': 1.1, 'quoted': '1.10', 'port': '8080:8080', True: 'push'}
```

Three surprises in five lines from a YAML 1.1 loader: the country became `False`, the version lost its zero, and the key `on` became the boolean `True`. A YAML 1.2 tool such as yq v4 would keep `NO` and `on` as strings - but would still turn `1.10` into a number. Quoting fixes all of them for every loader.

### 7.4 Multi-line strings

```bash
python3 -c '
import yaml
print(repr(yaml.safe_load("a: |\n  l1\n  l2\nb: >\n  l1\n  l2\nc: |-\n  l1\n  l2\n")))'
```

```text
{'a': 'l1\nl2\n', 'b': 'l1 l2\n', 'c': 'l1\nl2'}
```

### 7.5 Anchors and multiple documents

```bash
python3 -c '
import yaml
print(yaml.safe_load("base: &b {cpu: 1, mem: 512}\nweb:\n  <<: *b\n  mem: 1024\n"))
print(list(yaml.safe_load_all("---\na: 1\n---\na: 2\n")))'
```

```text
{'base': {'cpu': 1, 'mem': 512}, 'web': {'cpu': 1, 'mem': 1024}}
[{'a': 1}, {'a': 2}]
```

### 7.6 Reading a YAML error

Indent one key by three spaces inside a list item:

```bash
printf 'users:\n  - name: deploy\n    groups: [sudo]\n   shell: /bin/bash\n' > ci.yaml
python3 -c 'import yaml; yaml.safe_load(open("ci.yaml"))' 2>&1 | tail -n 4
yamllint ci.yaml
```

```text
yaml.parser.ParserError: while parsing a block collection
  in "ci.yaml", line 2, column 3
expected <block end>, but found '<block mapping start>'
  in "ci.yaml", line 4, column 4
```

Read it as: "I was inside the list that starts at line 2 column 3, and at line 4 column 4 I found something that is neither a new list item nor at a level I can attach it to." Column 4 vs the expected column 5 is the whole story. yamllint reports the same position as a `syntax error` with its own wording, plus style warnings such as a missing `---` document start under the default configuration.

### 7.7 Practise in the browser

The course website's **YAML/JSON checker (CHK-YAML)** for this lesson parses what you type with YAML 1.2 semantics, shows the resulting tree and the type of every value, and points at the line and column of syntax errors. Use it to try the traps in sections 4.5-4.7 without installing anything - then confirm with the real tools on ubu1, remembering that PyYAML and Ansible use YAML 1.1 rules.

## 8. Hands-on lab

The full lab is in [`../labs/LAB14_Repair_Ten_Broken_Config_Files/README.md`](../labs/LAB14_Repair_Ten_Broken_Config_Files/README.md). Summary:

- **Objective:** ten provided files - a Compose file, a CI workflow, a cloud-init file, a Kubernetes-style manifest, `package.json`, a settings JSON, a store list, a versions file, a message of the day and a menu JSON - fail to load or load with the wrong values; each comes with the error a tool printed. Fix indentation, TABs, type surprises, trailing commas, comments and quoting so each validates and loads with the intended values.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes. Broken start: `check.sh` fails after `setup.sh`.
- **You will:** read each error in `errors/`, find the real mistake (often one line above the reported one), make the smallest fix, and re-validate.
- **Validation:** `check.sh` runs `jq` on the JSON files and `yamllint` (relaxed preset) on the YAML files, then loads all ten with Python (PyYAML, a YAML 1.1 loader) and compares each with the values its author intended.

**Browser practice:** the CHK-YAML checker on the lesson page loads YAML and JSON with YAML 1.2 rules and shows the parsed tree - useful for experiments; the lab's checker is deliberately stricter (YAML 1.1), so quote anything ambiguous.

## 9. Common mistakes and troubleshooting

| Error or symptom | Cause | Fix |
|---|---|---|
| `found character '\t' that cannot start any token` | TAB in indentation | Replace with spaces; set the editor to insert spaces |
| `mapping values are not allowed here` | A key indented differently from its siblings, or `: ` inside a plain value | Align keys; quote values containing `: ` |
| `expected <block end>, but found ...` | A line indented to a level that does not exist | Compare columns with the line the error names |
| `did not find expected key` / `- ` item where a key was expected | Mixing a sequence and a mapping at one level | Decide: list (`- `) or keys, not both |
| JSON `Expecting property name enclosed in double quotes` | Trailing comma before `}`, single quotes or unquoted key | Remove the comma; use double quotes |
| JSON `Expecting ',' delimiter` | Missing comma between elements | Add it at the reported position (or just before) |
| JSON error at line 2 with `//` | Comment in JSON | Remove comments (or use a format that allows them) |
| Value is `false`/`true` instead of text | Unquoted yes/no/on/off/NO in a YAML 1.1 loader | Quote it |
| `3.10` became `3.1`; `0644` became `420` | Number typing | Quote versions and modes |
| Multi-line text became one line | Plain scalar is folded | Use `\|` |
| Works locally, fails in another tool | Different YAML version or a duplicate key one tool tolerates | Quote ambiguous values; run yamllint (`key-duplicates`) |

## 10. Best practices

- Use two-space indentation and spaces only; enable "show whitespace" for YAML.
- Quote strings that could be read as booleans, numbers, dates or times - especially versions, country codes and file modes.
- Prefer block style for anything longer than a short list; keep flow style for one-line lists.
- Use `|` for scripts and multi-line text; prefer `|-` when the consumer must not get a trailing newline.
- Never put comments in JSON files meant for `jq` or APIs; document them elsewhere.
- Add a `.yamllint` to each repository and run `yamllint .` and `jq empty` on JSON files in CI (C11) and in a pre-commit hook (C06-L20).
- Validate values, not only syntax: `docker compose config`, `kubectl apply --dry-run=server`, or a test that loads the file.
- Leave the obsolete `version:` key out of Compose files (DEP-29).

## 11. Knowledge check

1. Which of these is valid JSON? a) `{'id': 1}` b) `{"id": 1,}` c) `{"id": 01}` d) `{"id": 1, "tags": []}`
2. Write the YAML for: a mapping `service` with `name: orders-api`, `replicas: 3` and a sequence `ports` containing the strings `8080:8080` and `9090:9090`.
3. What does a YAML 1.1 loader produce for `enabled: off`, `country: NO`, `python: 3.10` and `mode: 0644`? How do you write them so every loader reads strings (except `enabled`, which should be a boolean)?
4. Explain the difference between `|`, `>` and `|-`, and choose one for a shell script stored in a cloud-init file.
5. A Kubernetes manifest fails with `mapping values are not allowed in this context` at line 14, column 16. What do you look for, and on which lines?
6. Why can `yq` (and PyYAML) read a JSON file, but `jq` cannot read most YAML files?
7. `yamllint` passes a file, yet the application reads the wrong value. Give an example of how that happens and how you would catch it in CI.
8. Scenario: a colleague adds `// TODO raise limit` to `settings.json`. What breaks, and what do you suggest instead?

## 12. Practical assignment

**Task: Brewbase store configuration in both formats.** Write `stores.yaml` describing three stores (Oslo, Lisbon, Dublin) with: `city`, `country` (ISO code: NO, PT, IE), `opens` and `closes` times (`"07:00"` style), `seats` (number), `wifi` (boolean), `menu_version` (`"2.10"`), a sequence of `features` and a multi-line `notes` text that keeps its line breaks. Use an anchor for the opening hours shared by two stores.

1. Write the same data as `stores.json` by hand (no conversion tool).
2. Prove both files load to identical data with one Python command, under PyYAML (YAML 1.1).
3. Add a `.yamllint` that extends `default`, allows lines up to 120 characters, and make `yamllint stores.yaml` report no errors.
4. Write `check-stores.sh` that validates both files (yamllint, `jq empty`), then checks with `jq` that every store's `country` is a two-letter string and `menu_version` is the string `"2.10"`; exit non-zero with a message on failure.

**Acceptance criteria:** the equality check prints `True`; no country loads as a boolean; `notes` contains newlines; the script fails if you remove the quotes around `NO` and convert the YAML to JSON with `python3 -c 'import json,yaml,sys; json.dump(yaml.safe_load(sys.stdin), sys.stdout)' < stores.yaml`.

Hints: [`../exercises/L14_hints.md`](../exercises/L14_hints.md) · Reference solution: [`../exercises/L14_solution.md`](../exercises/L14_solution.md) · Knowledge-check answers: [`../exercises/L14_answers.md`](../exercises/L14_answers.md)

## 13. Lesson summary

- JSON and YAML describe the same tree of objects/mappings, arrays/sequences and scalars.
- JSON: double quotes only, no trailing commas, no comments, lowercase literals, no leading zeros.
- YAML: indentation with spaces (never TABs), `key: value`, `- ` items, aligned keys in lists of mappings; flow style is JSON-like.
- Plain YAML values are typed by a schema: YAML 1.1 turns yes/no/on/off/NO into booleans and `010` into octal; both versions turn `1.10` into a number. Quote anything ambiguous.
- `|` keeps line breaks, `>` folds them; `-` and `+` control the final newline.
- `---` separates documents; `&`/`*`/`<<` reuse nodes.
- Valid JSON is (almost) valid YAML 1.2.
- Validate syntax with `jq`, `python3 -m json.tool` and `yamllint`, and validate values with a loader or the target tool.

## 14. Further learning

Optional. This lesson is complete without these.

- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (community): the YAML and JSON pages are one-screen syntax tours, good to keep open while writing configs.
- [jq Manual](https://jqlang.org/manual/) (jq project): the introduction and "Invoking jq" sections cover validation and pretty-printing; the rest is the subject of C06-L15.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the metaprogramming and command-line environment lectures show these formats in build and dotfile configuration.
