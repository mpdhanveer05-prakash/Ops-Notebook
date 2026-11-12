---
id: C06-L15
course: C06
module: C06-M5
title: Querying and transforming JSON with jq
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C06-L14]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "jq 1.7.1 (Ubuntu 24.04 archive; Rocky 9 ships jq 1.6 - differences noted)", "curl", "python3 (local API stub)"]
diagrams: []
labs: [C06-LAB15]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Querying and transforming JSON with jq

## 1. Lesson introduction

The Brewbase inventory service answers `GET /inventory` with a JSON document of every item in a store. Each morning someone opens it in a browser, scrolls, and writes down which items are below their reorder level. The cloud team does something similar with the output of `aws ec2 describe-instances` - 2,000 lines of JSON - to find servers nobody owns. And the Kubernetes team pipes `kubectl get pods -o json` into `grep "phase"` and counts by eye.

C06-L14 explained what JSON *is*. Reading it with grep and sed is the wrong tool: JSON's structure is a tree, its line breaks are meaningless, and the same value may be formatted on one line or ten. **jq** is a command-line processor that parses JSON and lets you select, filter, reshape and compute with short expressions called **filters**. It is to JSON what awk is to lines, and it is installed on almost every CI runner and cloud shell.

**The problem this lesson solves:** you will extract and filter values from API and CLI JSON, reshape it into new JSON, CSV or plain text for scripts, pass shell values into jq safely, handle missing fields and nulls, and make scripts fail loudly when the data is not what they expect.

## 2. Prerequisites

- JSON types, objects and arrays; YAML/JSON as trees and paths (C06-L14).
- Pipes, exit statuses, `set -euo pipefail` (C06-L03, C06-L10, C06-L07).
- `curl` for HTTP requests (C02-L18 and C04).
- Parameter expansion and quoting in Bash (C06-L02).

**Self-check:** in `{"items":[{"sku":"A","stock":4}]}`, what is the path to the number 4? (`.items[0].stock`.)

## 3. Learning objectives

By the end of this lesson you can:

1. Extract fields, iterate arrays and filter with select using jq filters and pipes.
2. Reshape JSON into new objects, CSV or TSV, and produce raw output for shell use.
3. Pass shell values into jq safely with --arg and --argjson instead of string interpolation.
4. Handle missing fields and nulls, and make scripts fail on unexpected data with jq -e.

## 4. Conceptual explanation

### 4.1 How jq thinks: filters and streams

A jq program is a **filter**: it takes an input value and produces **zero or more** output values. jq reads each JSON value from its input (a file or stdin), runs the filter, and prints every output - pretty-printed by default.

- `.` is the identity filter: output = input. `jq . file.json` validates and pretty-prints.
- `.name` selects a key; `.a.b` goes deeper; `."odd key"` or `.["odd key"]` handles keys with special characters.
- `.[0]`, `.[-1]` index arrays; `.[2:4]` slices.
- `.[]` **iterates**: it outputs each element of an array (or each value of an object) as a separate result. This is the key idea - after `.[]` the rest of the filter runs once per element.
- `|` pipes the outputs of the left filter into the right one, like the shell's pipe but for values.
- `,` produces the outputs of both sides: `.name, .stock`.

So `.items[] | .sku` means "for each element of `.items`, output its `sku`" - a stream of strings.

Missing keys give `null`, not an error: `.nosuchkey` on an object outputs `null`. Indexing something of the wrong type *is* an error (`.foo` on an array: "Cannot index array with "foo""). Append `?` to suppress such errors: `.[]?`, `.tags[]?` outputs nothing when `.tags` is missing or null.

### 4.2 Selecting and testing

| Filter | Meaning |
|---|---|
| `select(cond)` | output the input unchanged if `cond` is true, otherwise nothing |
| `==`, `!=`, `<`, `<=`, `>`, `>=` | comparisons; `and`, `or`, `not` |
| `has("key")` | does the object have this key? (true even if its value is null) |
| `length` | array length, object key count, string length, absolute value of a number |
| `keys` | sorted list of an object's keys |
| `type` | `"object"`, `"array"`, `"string"`, `"number"`, `"boolean"`, `"null"` |
| `any(gen; cond)`, `all(gen; cond)` | does any / every value produced by `gen` satisfy `cond`? |
| `test("regex")` | string matches a regex (PCRE-like syntax from the Oniguruma library) |
| `map(f)` | `[.[] | f]` - apply `f` to every element, keep an array |

A common pattern keeps the array shape: `.items | map(select(.stock < .reorder_level))` returns an array of low-stock items; `.items[] | select(...)` returns the same items as a stream.

### 4.3 Building new values

- **Object construction:** `{sku, left: .stock}` builds `{"sku": ..., "left": ...}` - a bare key copies the field of the same name.
- **Array construction:** `[.items[] | .sku]` collects a stream into an array.
- **String interpolation:** `"\(.sku) has \(.stock) left"` - expressions inside `\( )` are evaluated and converted to text.
- **Arithmetic:** `+ - * / %`; `+` also concatenates strings and arrays and merges objects.
- **Aggregation:** `add` sums an array of numbers (or concatenates strings/arrays), `min`, `max`, `min_by(f)`, `max_by(f)`, `sort`, `sort_by(f)`, `group_by(f)` (sorts, then groups equal keys into sub-arrays), `unique`, `unique_by(f)`, `reduce`.

`reduce .[] as $o (0; . + $o.total_cents)` starts an accumulator at 0 and updates it for every element - the general form behind `add`.

### 4.4 Output formats for the shell

By default jq prints JSON: strings keep their quotes. Scripts usually want plain text:

| Option / filter | Effect |
|---|---|
| `-r` (`--raw-output`) | print strings without quotes and escapes - one per line |
| `-c` (`--compact-output`) | one JSON value per line, no pretty-printing - ideal for `while read` loops |
| `-s` (`--slurp`) | read all inputs into one array first (e.g. several JSON documents, or JSON lines) |
| `-n` | do not read input; `null` is the input (useful to build JSON from `--arg` values) |
| `-e` | set the exit status from the last output (see 4.6) |
| `@csv`, `@tsv` | format an **array** as one CSV or TSV line (strings quoted for CSV, escaped for TSV); use with `-r` |
| `@sh` | quote a string (or array of strings) safely for the shell |
| `@json`, `@text`, `@base64`, `@base64d`, `@uri` | other encoders |

`["a", 1] | @csv` gives `"a",1`. `@tsv` leaves strings unquoted and escapes tabs and newlines inside them, so the result can be split safely with `IFS=$'\t' read -r`.

### 4.5 Passing values in: `--arg`, `--argjson`, `$ENV`

Never build a jq program with shell interpolation:

```bash
jq ".items[] | select(.sku == \"$sku\")" inventory.json     # WRONG
```

A value containing `"` or `\` breaks the filter, and a crafted value can change what it does. Pass values as **variables**:

- `--arg name value` - `$name` is a **string**.
- `--argjson name json` - `$name` is the value parsed as JSON: numbers, booleans, objects. Use it when the type matters: `.stock < $min` with `--arg` would compare a number with a string (in jq, every number sorts before every string, so the test is always true).
- `$ENV.NAME` or `env.NAME` - read an environment variable as a string.
- `--slurpfile name file`, `--rawfile name file` - load a file's contents into a variable.

The rule is the same as for awk's `-v` (C06-L12) and SQL parameters: **values travel as data, never as code.**

### 4.6 Missing fields, nulls and `jq -e`

Real data has gaps. jq's tools for them:

- `.field // default` - the **alternative operator**: if the left side is `null` or `false` (or produces nothing), use the right side. `.supplier // "unknown"`. Careful: it also replaces a genuine `false`.
- `has("key")` vs `.key != null` - a key can exist with a null value.
- `select(.owner == null)` finds missing *or* null owners.
- `.tags[]?` and `(.Tags // [])[]` iterate safely over an optional array.

By default jq exits 0 whenever the filter ran without an error - even if it printed `null` or nothing. For scripts that must stop on unexpected data, use **`-e` (`--exit-status`)**: the exit status is 0 if the last output was neither `false` nor `null`, 1 if it was `false` or `null`, and 4 if there was no output at all (errors still give 5, usage problems 2). So `jq -e '.version' release.json` fails when `version` is missing, and

```bash
jq -e 'all(.items[]; (.stock | type) == "number")' inventory.json > /dev/null \
  || { echo "inventory: an item has no numeric stock" >&2; exit 1; }
```

turns "some item lacks `stock`" into a clear failure *before* any report is written.

### 4.7 Updating JSON

jq never edits files in place; it outputs a new document you redirect (to a temporary file, then `mv`, as in C06-L08).

- `.a = value` sets a path; `.a |= f` updates it relative to its current value: `.stock |= . + 10`.
- `.items |= map(if .sku == $sku then .reorder_level = $level else . end)` updates one element.
- Avoid `.items[] |= select(...)`-style shortcuts: when the right side of `|=` produces no output, jq 1.7 *deletes* the element (1.6 behaved differently). The `map(if ... else . end)` form keeps every element on every version.
- `del(.supplier)`, `del(.items[] | select(.stock == 0))` remove keys or elements.
- `to_entries` turns `{"a":1}` into `[{"key":"a","value":1}]`; `from_entries` reverses it; `with_entries(f)` applies `f` to each entry - for renaming or filtering keys, e.g. tags.

### 4.8 Where JSON comes from

| Source | Command | Notes |
|---|---|---|
| REST APIs | `curl -fsS URL \| jq ...` | `-f` makes curl fail on HTTP errors instead of passing an HTML error page to jq |
| AWS CLI | `aws ec2 describe-instances --output json` | tags are an array of `{"Key","Value"}` objects |
| Azure / Google Cloud CLIs | `az ... -o json`, `gcloud ... --format=json` | have their own query flags (`--query`, `--filter`), jq works everywhere |
| Kubernetes | `kubectl get pods -o json` | a `List` with `.items[]`, each with `.metadata` and `.status` |
| Docker | `docker inspect`, `docker compose config --format json` | arrays of objects |

The lab uses saved sample outputs of these commands, so no cloud account or cluster is needed.

**Version note:** Ubuntu 24.04 ships jq 1.7.1; Rocky 9 ships jq 1.6. Everything in this lesson works in both, except that newer additions such as `pick()`, `have_literal_numbers` and `--raw-output0` need 1.7 or later, and some error messages are worded differently.

### Key terms

- **Filter:** a jq program; takes one input, produces zero or more outputs.
- **Iteration `.[]`, pipe `|`, comma `,`:** produce a stream, chain, combine.
- **`select`, `map`, `group_by`, `sort_by`, `add`, `reduce`:** filter and aggregate.
- **Raw output `-r`:** strings without JSON quoting.
- **`--arg` / `--argjson`:** pass shell values as jq variables.
- **Alternative operator `//`:** default for null/false/empty.
- **`-e`:** exit status reflects the result.

## 5. Architecture and working principles

### 5.1 What happens in `curl ... | jq -r '.items[] | select(.stock < .reorder_level) | .sku'`

1. `curl -fsS` fetches the document; on an HTTP error it prints a message to stderr and exits non-zero (`-f`), so jq never sees an HTML error page.
2. jq **parses** the whole input into a tree. Invalid JSON stops here with a parse error and exit status 2 (5 for some errors in 1.6).
3. The filter runs on the root value. `.items` outputs one array; `.[]` turns it into a stream of ten objects.
4. For each object, `select(...)` either passes it on or outputs nothing.
5. `.sku` turns each surviving object into a string.
6. `-r` prints each string on its own line without quotes - ready for `while read -r sku`.

The stream model explains most surprises: a filter that outputs nothing is not an error (exit 0 without `-e`); a filter that outputs two values prints two lines; and `[ ... ]` around a stream turns it back into one array.

### 5.2 Working principles

- **Validate first, then report.** One `jq -e` check that the shape and types are what you expect, then the real queries. Write outputs only after the check passes.
- **Raw output for the shell, JSON for programs.** `-r` with `@tsv` or `@csv` for text; `-c` for one JSON object per line.
- **Values in with `--arg`/`--argjson`.**
- **Say what you want for missing data:** `//` defaults, `?`, `has()`. Decide whether a gap is "use a default" or "stop".
- **Keep long filters readable:** split them over lines inside single quotes, or put them in a file and use `jq -f report.jq`.
- **Prefer the tool's own filter for big data** (`kubectl -o jsonpath`, `aws --query`) only when it saves real time; jq is the portable default.

## 6. Real-world engineering examples

Illustrative scenarios:

- **Ownership audit.** A platform team runs a weekly job: `aws ec2 describe-instances` piped into a jq filter that lists instances without an `owner` tag, posted to a chat channel. The filter has to handle instances with no `Tags` key at all - the first version crashed on them with "Cannot iterate over null".
- **Release gating.** A CI step reads the API's `/version` endpoint after a deploy: `curl -fsS https://.../version | jq -e --arg v "$EXPECTED" '.version == $v'`. If the old version is still answering, `-e` returns 1 and the pipeline stops before traffic shifts (C11).
- **Pods that will not start.** During an incident, `kubectl get pods -A -o json | jq -r '.items[] | select(.status.phase != "Running" and .status.phase != "Succeeded") | "\(.metadata.namespace)/\(.metadata.name) \(.status.phase)"'` gives a clean list where `kubectl get pods` would show hundreds of healthy lines.
- **The injected SKU.** An internal tool built a filter with `"select(.sku == \"$1\")"`. A product name containing a quote broke every report for a week; `--arg` fixed it.
- **Silent zero.** A cost script summed `.items[].cost` and reported 0 for a month: the API had renamed the field to `cost_usd`, `.cost` was `null` everywhere, and `add` of nulls is `null`, printed as 0 by the next stage. A `jq -e` shape check would have failed the first night.

## 7. Technical demonstration

On ubu1 or rocky1, after `bash setup.sh` from LAB15 (copies the sample data to `~/c06-lab15` and starts the stub API on port 8065). jq was not installed on the machine this lesson was written on: the outputs below were derived from the sample data with an equivalent Python calculation and checked by hand against jq's documented output formats. Run the commands and compare.

```bash
cd ~/c06-lab15
curl -fsS http://127.0.0.1:8065/inventory.json -o inventory.json
jq '.items | length' inventory.json
jq '.items[0]' inventory.json
```

```text
10
{
  "sku": "BEAN-ETH",
  "name": "Ethiopia beans 1kg",
  "stock": 4,
  "reorder_level": 10,
  "supplier": "brewbase-supply"
}
```

### 7.1 Iterate, select, raw output

```bash
jq -r '.items[] | select(.stock < .reorder_level) | .sku' inventory.json
```

```text
BEAN-ETH
BEAN-DEC
MILK-WHL
CUP-08
CROIS
```

The order is the file's order. To sort, collect into an array first: `jq -r '.items | map(select(.stock < .reorder_level)) | sort_by(.sku)[] | .sku'`.

### 7.2 New objects and compact output

```bash
jq -c '.items[] | select(.stock < .reorder_level) | {sku, short: (.reorder_level - .stock)}' inventory.json | head -n 2
```

```text
{"sku":"BEAN-ETH","short":6}
{"sku":"BEAN-DEC","short":2}
```

### 7.3 TSV for the shell

```bash
jq -r '.items | map(select(.stock < .reorder_level)) | sort_by(.sku)[]
       | [.sku, .name, .stock, .reorder_level] | @tsv' inventory.json |
while IFS=$'\t' read -r sku name stock level; do
  printf '%-9s %-26s %3d of %3d\n' "$sku" "$name" "$stock" "$level"
done
```

```text
BEAN-DEC  Decaf beans 1kg              3 of   5
BEAN-ETH  Ethiopia beans 1kg           4 of  10
CROIS     Croissants (frozen, 24)      1 of   3
CUP-08    Paper cups 8oz (50)          2 of   8
MILK-WHL  Whole milk 1l               12 of  30
```

`@tsv` makes splitting safe even though names contain spaces and parentheses.

### 7.4 Grouping orders into CSV

```bash
curl -fsS http://127.0.0.1:8065/orders.json |
  jq -r '["status","count","total_cents"],
         (group_by(.status)[] | [.[0].status, length, (map(.total_cents) | add)]) | @csv'
```

```text
"status","count","total_cents"
"cancelled",9,3470
"paid",26,12350
"pending",4,2860
"refunded",1,580
```

`group_by(.status)` sorts by status and produces an array of arrays; for each group, `.[0].status` is its key and `length` its size. `@csv` quotes strings and leaves numbers bare.

### 7.5 Passing values in safely

```bash
min=5
jq -r --argjson min "$min" '.items[] | select(.stock < $min) | .sku' inventory.json
jq -r --arg min "$min" '.items[] | select(.stock < $min) | .sku' inventory.json | wc -l
```

```text
BEAN-ETH
BEAN-DEC
CUP-08
CROIS
10
```

With `--argjson`, `$min` is the number 5 and four items have less stock. With `--arg`, `$min` is the *string* `"5"`; numbers always sort before strings in jq, so every one of the ten items "matches". The type of a variable matters.

### 7.6 Missing data: `//`, `?` and `-e`

```bash
jq -r '.items[] | "\(.sku): \(.supplier // "no supplier")"' inventory.json | tail -n 2
jq -r '.Reservations[].Instances[] | select(any(.Tags[]?; .Key == "owner") | not) | .InstanceId' \
  samples/ec2-describe-instances.json
```

```text
LID-12: brewbase-supply
CROIS: no supplier
i-0a1b2c3d4e5f60002
i-0a1b2c3d4e5f60003
i-0a1b2c3d4e5f60005
```

Instance `...0003` has no `Tags` key at all - `.Tags[]?` yields nothing instead of failing. Instance `...0005` has a tag `Owner` with a capital O: tag keys are case-sensitive, so by the team's rule it has no owner.

```bash
jq -e '.version' inventory.json; echo "exit=$?"
jq -e 'all(.items[]; (.stock | type) == "number")' inventory.json; echo "exit=$?"
```

```text
null
exit=1
true
exit=0
```

### 7.7 Updating a document

```bash
jq --arg sku MILK-WHL --argjson level 36 \
   '.items |= map(if .sku == $sku then .reorder_level = $level else . end)' inventory.json > inventory.new
jq -c '.items[] | select(.sku == "MILK-WHL") | {sku, reorder_level}' inventory.new
jq -c 'del(.items) | to_entries | map(.key)' inventory.new
```

```text
{"sku":"MILK-WHL","reorder_level":36}
["store","generated_at"]
```

`to_entries` keeps the object's key order; `keys` would sort them.

### 7.8 Kubernetes and safe shell quoting

```bash
jq -r '.items[] | select(.status.phase != "Running") | "\(.metadata.name) \(.status.phase)"' samples/kubectl-get-pods.json
jq -r '[.items[].metadata.name] | @sh' samples/kubectl-get-pods.json
```

```text
orders-api-7d9f-fghij Pending
migrate-db-x7k2p Failed
'orders-api-7d9f-abcde' 'orders-api-7d9f-fghij' 'menu-api-55c4-klmno' 'migrate-db-x7k2p'
```

`@sh` produces words quoted for the shell - for example to build an argument list with `eval set -- "$(jq -r ... | @sh)"` when names may contain spaces.

## 8. Hands-on lab

The full lab is in [`../labs/LAB15_Inventory_Report_From_API_JSON/README.md`](../labs/LAB15_Inventory_Report_From_API_JSON/README.md). Summary:

- **Objective:** using JSON from a local stub of the Brewbase inventory and orders APIs and saved AWS-CLI and kubectl sample outputs, produce a low-stock report, a CSV of orders by status, a list of instances without an owner tag, a list of pods that are not running, and a modified inventory with one field updated - all from one script using jq.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 75 minutes.
- **You will:** start the stub with `setup.sh`, explore the data with small filters, write `inventory-report.sh` with a shape check (`jq -e`) before any output, pass the SKU and level with `--arg`/`--argjson`, and test it against the stub.
- **Validation:** `check.sh` serves the data on another port, runs your script, compares all five outputs with answers computed in Python, then serves an inventory where one item lacks `stock` and requires a non-zero exit, a message on stderr and no report.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Cannot index array with "name"` | Forgot `.[]` before a key | `.items[].name` |
| `Cannot iterate over null` | Optional array missing | `.tags[]?` or `(.tags // [])[]` |
| Output has quotes in shell variables | No `-r` | `jq -r` |
| `@csv` error: "Cannot be csv-formatted, only an array can be" | Input to `@csv` was not an array | Build `[a, b, c]` first |
| `parse error: Invalid numeric literal at line 1, column 10` | Input is not JSON (HTML error page, YAML, log text) | `curl -f`; check the source; `yq` for YAML |
| Comparison matches everything | `--arg` makes a string | `--argjson` for numbers |
| Filter breaks on a value with `"` | Shell interpolation in the filter | `--arg` |
| Script continues with `null` values | jq exits 0 on null | `jq -e`, or a shape check |
| `// "default"` replaced a real `false` | `//` treats false like null | `if .x == null then "default" else .x end` |
| Update deleted elements | `|=` with a right side that outputs nothing (jq 1.7) | `map(if ... then ... else . end)` |
| Different error text on Rocky | jq 1.6 vs 1.7 | Rely on exit statuses, not messages |

## 10. Best practices

- Fetch with `curl -fsS` so HTTP errors stop the pipeline.
- Check the shape of the data with `jq -e` before using it; fail with a clear message.
- Pass every external value with `--arg`, `--argjson` or `$ENV`.
- Use `-r` with `@tsv`/`@csv` for text, `-c` for line-by-line JSON.
- Write updates to a temporary file and `mv` it into place; never `jq ... file > file`.
- Keep complex filters in a `.jq` file with comments (`#` works in jq programs).
- Sort explicitly (`sort_by`) when order matters; JSON arrays from APIs may arrive in any order.
- Pin the jq version in CI images, and test filters with the version your servers run.

## 11. Knowledge check

1. What does `jq '.items[].sku'` output for an inventory with three items, and how does that differ from `jq '[.items[].sku]'`?
2. Write a filter that prints, raw, the names of items whose `stock` is 0.
3. Why does `jq ".[] | select(.name == \"$name\")"` break, and what is the correct command?
4. `--arg limit 10` and `select(.stock < $limit)` returns every item. Explain and fix.
5. A script uses `jq -r '.version' meta.json` and continues even when `version` is missing. What is printed, and how do you make the script stop?
6. Write a filter that produces CSV lines `id,status` for every order, with a header.
7. What does `.owner // "unassigned"` output when `owner` is `false`? When is that a problem?
8. Why must you never run `jq '.a = 1' f.json > f.json`, and what do you do instead?

## 12. Practical assignment

**Task: an orders summary for the morning stand-up.** Write `standup.sh [BASE_URL]` that fetches `/orders.json` from the LAB15 stub and prints:

1. The number of orders per status, as aligned text (`status count`), sorted by count descending.
2. Paid revenue in euros with two decimals (`Revenue: 123.50 EUR`), computed in jq from cents.
3. The three largest paid orders as `id total` lines.
4. The number of distinct customer email addresses (without printing any address).
5. A `--since TIME` option (ISO timestamp) passed with `--arg` that restricts everything to orders with `created_at` >= TIME (ISO strings compare correctly as strings).
6. A shape check with `jq -e` that every order has `status`, `total_cents` and `created_at`; on failure, a message on stderr and exit 1. Exit 2 if the API cannot be reached.

**Acceptance criteria:** on the lab data without `--since`: 26 paid orders and revenue `123.50 EUR`; the largest paid order is printed first; ShellCheck finds nothing; deleting `created_at` from one order in a copy of the data makes the script exit 1.

Hints: [`../exercises/L15_hints.md`](../exercises/L15_hints.md) · Reference solution: [`../exercises/L15_solution.md`](../exercises/L15_solution.md) · Knowledge-check answers: [`../exercises/L15_answers.md`](../exercises/L15_answers.md)

## 13. Lesson summary

- jq filters take a value and output a stream: `.key`, `.[n]`, `.[]`, `|`, `,`.
- `select`, `map`, `has`, `keys`, `length`, `type`, `any`/`all` test and filter; `{...}`, `[...]`, `"\(...)"` build new values; `group_by`, `sort_by`, `unique_by`, `add`, `reduce` aggregate.
- `-r` gives shell-friendly text; `@csv`, `@tsv`, `@sh` format arrays; `-c` gives one JSON per line; `-s` slurps.
- `--arg` (string) and `--argjson` (typed) pass values safely; never interpolate shell strings into filters.
- Missing data: `//` defaults, `?`, `has()`; `jq -e` turns null/false/no output into a failing exit status.
- Updates: `=`, `|=`, `del`, `to_entries`/`from_entries`; write to a temporary file and move it.

## 14. Further learning

Optional. This lesson is complete without these.

- [jq Manual](https://jqlang.org/manual/) (jq project): the authoritative reference for every builtin in this lesson; the online playground linked from it is handy for experiments.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): short jq tips alongside other data-processing one-liners.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the data-wrangling lecture places jq among the other text tools from C06-L10 to L12.
