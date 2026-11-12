---
id: C06-L16
course: C06
module: C06-M5
title: Editing YAML safely with yq
level: intermediate
type: hands-on
estimated_minutes: 105
prerequisites: [C06-L15]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "yq v4 by Mike Farah (Go), v4.44.3 installed from the official GitHub release by the lab", "yamllint", "Python 3 with PyYAML (checker)", "Optional: Docker Compose v2 (docker compose config)"]
diagrams: []
labs: [C06-LAB16]
browser: {runtime: linux, mode: full}
deprecations: [DEP-29, DEP-38]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Editing YAML safely with yq

## 1. Lesson introduction

Brewbase is releasing orders-api 1.5.0. The image tag `brewbase/orders-api:1.4.2` appears in two Compose files, a Kubernetes Deployment (twice: an init container runs the migrations) and a release workflow. The last time someone bumped it, they ran `sed -i 's/1.4.2/1.5.0/g'` across the repository. It also changed a shipper sidecar that happened to be on 1.4.2, a comment explaining an old incident, and an environment variable - and nobody noticed until the sidecar failed to pull.

The same month, the CI workflows needed their GitHub actions moved to current major versions (the old ones run on a retired Node.js runtime), and the Compose files still carried the obsolete `version:` key.

YAML is a tree (C06-L14). Changes to a tree should be made **by path** - "the `image` of the `orders` service" - not by text pattern. **yq** brings jq's query language (C06-L15) to YAML: it reads YAML (and JSON, XML, TOML, properties), selects and updates nodes by path, and writes YAML back, preserving comments and most formatting.

**The problem this lesson solves:** you will identify which yq you have, read and update YAML values in place - including in multi-document files - convert between YAML and JSON, merge files, and make bulk changes across a repository safely, with validation before and after.

## 2. Prerequisites

- YAML syntax, typing traps and multi-document files (C06-L14).
- jq filters: paths, `select`, `|=`, `//`, `--arg` (C06-L15).
- `find -print0`, loops over files, temporary directories and traps (C06-L10, C06-L08).

**Self-check:** in jq, what is the difference between `.a = 1` and `.a |= . + 1`? (`=` sets a value computed from the original input; `|=` updates a path relative to its current value.)

## 3. Learning objectives

By the end of this lesson you can:

1. Identify which yq is installed and explain why two incompatible tools share the name.
2. Read and update YAML values in place with yq v4 expressions, including in multi-document files.
3. Convert between YAML and JSON and merge files with eval-all.
4. Make bulk configuration changes safely with validation before and after the edit.

## 4. Conceptual explanation

### 4.1 Two programs called yq

| | **mikefarah/yq** (this course) | **kislyuk/yq** |
|---|---|---|
| Language | Go, single static binary | Python package |
| How it works | its own jq-like language, implemented natively | converts YAML to JSON and runs the real **jq** |
| Comments and formatting | preserved on edit | lost (output is re-serialised) |
| In-place edit | `yq -i` | `yq -yi` (with limits) |
| Typical install | GitHub release binary, snap, Homebrew, preinstalled on GitHub-hosted runners | `pip install yq`, some distribution packages |
| `yq --version` prints | `yq (https://github.com/mikefarah/yq/) version v4.44.3` | `yq 3.x.y` |

Both are legitimate tools, but their syntax and flags differ, so a script written for one fails with the other - often with a confusing error. **Always check `yq --version` first,** and make scripts check it too. Within mikefarah/yq, **version 4** changed the syntax completely from v3 (`yq r file a.b` became `yq '.a.b' file`); old blog posts use v3 commands.

This course uses mikefarah/yq v4. Distribution packages are not a reliable way to get it: a package called `yq` may contain either tool or an old version, and Rocky 9 has none - so the lab downloads a pinned release from the project's GitHub releases and verifies its checksum (GitHub-hosted Ubuntu runners already include mikefarah/yq v4).

### 4.2 Reading values

yq's expressions are deliberately close to jq's:

```bash
yq '.services.orders.image' compose.yaml          # one value
yq '.services | keys' compose.yaml                # the service names
yq '.services[].image' compose.yaml               # every service's image
yq '.services[] | select(.image == "postgres*") | .image' compose.yaml
```

Differences from jq worth knowing:

- yq **reads YAML and writes YAML** by default. Scalars are printed without quotes (`brewbase/orders-api:1.4.2`), so no `-r` is needed for strings (`-r` exists and controls "unwrapping" scalars).
- `==` with a string containing `*` is a **wildcard match**: `select(.image == "brewbase/*")`. For regular expressions use `test("^brewbase/")`.
- `..` recurses into every node; `key` returns the key of the current node; `tag` returns its YAML type (`!!str`, `!!int`, `!!map`, `!!seq`, `!!null`). Together they find every `image:` key anywhere: `.. | select(key == "image")`.
- `parent`, `path`, `line`, `head_comment`/`line_comment` give access to a node's context.

### 4.3 Updating values in place

- `yq '.a.b = "x"' file` prints the modified document; **`-i`** writes it back to the file.
- `=` sets; `|=` updates relative to the current value: `yq -i '.spec.replicas |= . + 1' deploy.yaml`.
- `del(.version)` deletes a key; `del(.services.debug)` a whole service.
- Update everything a selection matches by putting the selection on the left: `(.services[] | select(.image == "brewbase/orders-api:*") | .image) = "brewbase/orders-api:1.5.0"`.

**Values from the shell** - the same rule as jq and awk: never interpolate into the expression.

```bash
export TAG=1.5.0
yq -i '.services.orders.image = "brewbase/orders-api:" + strenv(TAG)' compose.yaml
```

`strenv(NAME)` reads an environment variable as a **string** (so `TAG=1.10` stays `"1.10"`); `env(NAME)` parses it as YAML (so `REPLICAS=3` becomes the number 3). Pass variables only through the environment: `TAG=1.5.0 yq -i '...strenv(TAG)...' file`.

### 4.4 Multi-document files

A file with several documents separated by `---` is evaluated **one document at a time**: `yq '.kind' all.yaml` prints the kind of each document, separated by `---`. To target one:

```bash
yq 'select(documentIndex == 0) | .spec.replicas' k8s/orders.yaml      # first document only
yq 'select(.kind == "Service") | .spec.ports[0].port' k8s/orders.yaml  # by content - more robust
```

When you update in place, **every document is written back**, including the ones your expression did not select - as long as the expression is an update (`(select(.kind == "Deployment") | .spec.replicas) = 5`). A plain `select(...)` without an update *filters*: with `-i` it would delete the other documents from the file. Always put the selection inside the parenthesised left-hand side of `=` or `|=`.

### 4.5 Converting and pretty-printing

- `-o json` (or `-oj`) outputs JSON: `yq -o json compose.yaml | jq ...` lets you use jq when you prefer it.
- `-p json` reads JSON: `yq -p json -o yaml package.json` converts JSON to YAML. (Recent v4 versions detect the input format from the file extension.)
- `-P` (pretty print) turns flow style (`{a: 1}`) into block style and normalises indentation.
- `-I 4` sets the indentation for output.

Conversion loses what the target cannot express: YAML comments and anchors disappear in JSON; JSON has no comments to keep.

### 4.6 Merging files: `eval-all` and `*`

`yq eval` (the default command) processes each file and each document separately. **`yq eval-all`** (short `ea`) loads *all* documents from all files first, so an expression can combine them:

```bash
yq eval-all '. as $item ireduce ({}; . * $item)' compose.yaml compose.override.yaml
```

The `*` operator **deep-merges** maps: keys from the right side override the left, nested maps are merged recursively; by default arrays are *replaced*, not concatenated (`*+` appends arrays, `*?` merges only existing keys, `*n` only new keys). `ireduce` folds every loaded document into one, left to right - the "later file wins" rule used by Compose overrides and Helm values. Using `eval-all` on a single huge file costs memory, because everything is loaded at once.

### 4.7 What survives an edit

mikefarah/yq keeps **comments**, key order, quoting style of untouched values and flow/block style of untouched collections. It does not promise byte-for-byte fidelity:

- Indentation is normalised to yq's setting (2 spaces by default) - including sequence indentation, so a file using `- ` flush with its parent key may be re-indented.
- Blank lines are usually kept, but not always.
- A comment attached to a node you **delete** goes with it; a comment above the first key of a document can be attached to that key (deleting `version:` at the top of a Compose file may delete the file's header comment too).
- Values you set get yq's default style unless you set `style`.

So: run yq on the files once, commit the formatting changes separately, and review diffs (`git diff`) after bulk edits.

### 4.8 Bulk changes, safely

The pattern for changing many files with confidence:

1. **Validate before** - if the repository already fails, stop: you cannot tell your breakage from existing breakage.
2. **Edit a copy** (a temporary directory) - never the original in a loop that may stop half-way.
3. **Use path-based expressions** with narrow selections: the key, the type, a regex on the value.
4. **Validate after** - `yamllint`, `yq 'true' file` (parses every document), and the real consumers: `docker compose -f compose.yaml config -q` (Compose resolves and validates the file), `kubectl apply --dry-run=server -f k8s/` (C15), `actionlint` for workflows (C11).
5. **Write back only if everything passed**, and only files that changed. Then review the diff and commit.

**What changed (DEP-29, DEP-38):** Compose v2 ignores the top-level `version` key and warns that it is obsolete - remove it. GitHub retires old Node.js runtimes for JavaScript actions, so old action majors (for example `actions/checkout@v3`) stop working; keep a mapping of current majors in one data file and let a script apply it, instead of editing dozens of workflows by hand.

### Key terms

- **mikefarah/yq vs kislyuk/yq:** Go tool with its own jq-like language vs Python wrapper around jq.
- **`-i`:** in-place edit; **`strenv()`/`env()`:** read environment variables as string / as YAML.
- **`..`, `key`, `tag`:** recursive descent, key name, YAML type of a node.
- **`documentIndex`:** position of a document in a multi-document file.
- **`eval-all`, `*`, `ireduce`:** load everything, deep-merge, fold documents.
- **Validate before and after:** the safety pattern for bulk edits.

## 5. Architecture and working principles

### 5.1 What `yq -i` does with a file

```text
compose.yaml --parse--> node tree (values + comments + style)  --expression--> modified tree
                                                                                    |
compose.yaml <--rename-- temporary file <--encode (2-space indent, comments kept)---+
```

yq parses each document into a node tree that keeps comments and style information next to the values. The expression runs on that tree. With `-i`, the result is encoded back to YAML and replaces the file. Because the file is re-encoded, any formatting yq does not track (unusual indentation, some blank lines) is normalised - section 4.7.

### 5.2 The bulk-edit pipeline in the lab

```text
validate(repo) --fail--> stop, write nothing
      |
copy repo -> /tmp/work --yq -i on each file--> validate(work) --fail--> stop, write nothing
                                                     |
                                       copy back only changed files --> git diff, review, commit
```

Every arrow that can fail leads to "write nothing". The repository is either fully updated or untouched - the same all-or-nothing idea as the atomic release switch in C06-L08.

### 5.3 Working principles

- **Check which yq you run** (`yq --version`), in scripts too.
- **Select narrowly by key, type and value**, never by bare text.
- **Values through the environment** with `strenv()`.
- **Put selections inside the left side of an update** when using `-i` on multi-document files.
- **Validate before and after; edit a copy; write back all or nothing.**
- **Expect formatting normalisation**; separate "reformat" commits from "change" commits.
- **Use the consumer's own validator** (`docker compose config`, `kubectl --dry-run=server`, `actionlint`) in addition to yamllint.

## 6. Real-world engineering examples

Illustrative scenarios:

- **Release bump in CI.** A release pipeline (C11) runs `TAG=$VERSION yq -i '(.. | select(key == "image") | select(test("^brewbase/orders-api:"))) |= "brewbase/orders-api:" + strenv(TAG)' k8s/*.yaml`, then `kubectl apply --dry-run=server`, then opens a pull request with the diff - people review a two-line change instead of trusting a script.
- **The vanished Service.** Someone ran `yq -i 'select(.kind == "Deployment") | .spec.replicas = 5' app.yaml`. The file now contained only the Deployment: the Service document was gone, and the next apply deleted the Service in production with pruning enabled. The correct form is `(select(.kind == "Deployment") | .spec.replicas) = 5`.
- **The wrong yq.** A developer's laptop had the Python yq from `pip`; a script using `yq -i` failed with "unrecognized arguments". The script now begins with a version check that prints which yq it needs.
- **Helm values per environment.** `yq eval-all '. as $i ireduce ({}; . * $i)' values.yaml values-prod.yaml > merged.yaml` shows exactly which settings production overrides - a review aid before an upgrade (C15).
- **Action majors.** After a GitHub announcement that an old Node.js runtime would be removed, a platform team updated 140 workflow files across 30 repositories with a mapping file and a yq loop, validated them with `actionlint`, and opened one pull request per repository (DEP-38).

## 7. Technical demonstration

On ubu1 or rocky1 after `bash setup.sh` from LAB16 (installs yq v4 and copies the sample repository to `~/c06-lab16/repo`). yq was not available on the machine this lesson was written on; the outputs below follow yq v4's documented behaviour and the sample files, and are confirmed by the lab's checker in CI. Run them and compare.

### 7.1 Which yq?

```bash
yq --version
```

```text
yq (https://github.com/mikefarah/yq/) version v4.44.3
```

If you see `yq 3.x` (no URL), you have the Python wrapper; run the lab's `setup.sh` or call `/usr/local/bin/yq` explicitly.

### 7.2 Reading

```bash
cd ~/c06-lab16/repo
yq '.services | keys' compose.yaml
yq '.services[].image' compose.yaml
yq '.services[] | select(.image == "brewbase/*") | .image' compose.yaml
```

```text
- orders
- menu
- db
brewbase/orders-api:1.4.2
brewbase/menu-api:2.0.1
postgres:16
brewbase/orders-api:1.4.2
brewbase/menu-api:2.0.1
```

`keys` returns a YAML sequence; `.services[].image` streams scalars without quotes; `== "brewbase/*"` is a wildcard match.

### 7.3 Multi-document files

```bash
yq '.kind' k8s/orders.yaml
yq 'select(.kind == "Service") | .spec.ports[0].targetPort' k8s/orders.yaml
```

```text
Deployment
---
Service
8080
```

### 7.4 Finding every image key

```bash
yq '.. | select(key == "image") | select(tag == "!!str")' compose.yaml k8s/orders.yaml
```

```text
brewbase/orders-api:1.4.2
brewbase/menu-api:2.0.1
postgres:16
brewbase/orders-api:1.4.2
brewbase/orders-api:1.4.2
brewbase/shipper:2.0
```

The `RELEASE_NOTE` variable mentions the same text but its key is not `image`, so it is not selected - the difference between a path-based and a text-based edit. (Depending on the yq version, a `---` separator line may also appear where results from different documents meet.)

### 7.5 Updating in place, with a value from the shell

```bash
cp compose.yaml /tmp/compose.before
TAG=1.5.0 yq -i '(.. | select(key == "image") | select(tag == "!!str") | select(test("^brewbase/orders-api:")))
  |= "brewbase/orders-api:" + strenv(TAG)' compose.yaml
yq -i 'del(.version)' compose.yaml
diff -u /tmp/compose.before compose.yaml
```

Expected diff (the exact header-comment handling may differ between yq versions - section 4.7):

```text
@@ ... @@
 # Brewbase local stack - used by developers and by the CI smoke test
-version: "3.8"
 services:
   orders:
-    image: brewbase/orders-api:1.4.2
+    image: brewbase/orders-api:1.5.0
```

Everything else - the `RELEASE_NOTE` line, both comments in the file and the database image - stays as it was. Restore the original afterwards: `cp /tmp/compose.before compose.yaml`.

### 7.6 Safe and unsafe updates of one document

```bash
yq '(select(.kind == "Deployment") | .spec.replicas) = 5' k8s/orders.yaml | yq '.kind'
yq 'select(.kind == "Deployment") | .spec.replicas = 5' k8s/orders.yaml | yq '.kind'
```

```text
Deployment
---
Service
Deployment
```

The first form updates the Deployment and keeps the Service. The second filters the stream to the Deployment first - with `-i`, the Service document would be deleted from the file.

### 7.7 Converting and merging

```bash
yq -o json compose.prod.yaml
```

```text
{
  "version": "3.8",
  "services": {
    "orders": {
      "image": "brewbase/orders-api:1.4.2",
      "deploy": {
        "replicas": 3
      }
    }
  }
}
```

The inline comment `# pinned by the release script` has no place in JSON and is dropped. Now merge the development Compose file with the production overrides:

```bash
yq eval-all '. as $f ireduce ({}; . * $f) | .services.orders' compose.yaml compose.prod.yaml
```

```text
image: brewbase/orders-api:1.4.2 # pinned by the release script
ports:
  - "8080:8080"
environment:
  DB_HOST: db
  # informational only - not an image reference
  RELEASE_NOTE: "brewbase/orders-api:1.4.2 is the last release before the menu rewrite"
deploy:
  replicas: 3
```

The production file adds `deploy` and wins for `image` (with its comment); keys only in the development file (`ports`, `environment`) are kept - a deep merge.

### 7.8 Validate after editing

```bash
find . -name '*.y*ml' -print0 | while IFS= read -r -d '' f; do yq 'true' "$f" > /dev/null || echo "broken: $f"; done
yamllint -d relaxed .
```

`yq 'true'` parses every document of a file and prints `true` for each, failing on invalid YAML. In real projects add the consumers' validators: `docker compose -f compose.yaml config -q`, `kubectl apply --dry-run=server -f k8s/`, `actionlint`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB16_Bump_Versions_Across_A_Repository_Of_YAML/README.md`](../labs/LAB16_Bump_Versions_Across_A_Repository_Of_YAML/README.md). Summary:

- **Objective:** a provided directory holds Compose files, Kubernetes-style manifests and GitHub Actions workflows for Brewbase. Write `bump.sh` with yq that bumps the orders-api image tag everywhere, removes the obsolete `version` key from Compose files, upgrades action references to the majors listed in `action-majors.yaml`, and refuses to write if any file fails validation.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes. `setup.sh` installs yq v4.44.3 from the official release (checksum verified), yamllint and PyYAML.
- **You will:** explore the files with read-only yq queries, build each update on the command line, then combine them in a script that validates before, edits a copy, validates after and writes back only changed files.
- **Validation:** `check.sh` runs your script on a fresh copy, checks every value with Python (bumped images, untouched decoys and sidecar, two documents still in the Kubernetes file, action majors, third-party action untouched), confirms that comments in untouched sections survived, runs it a second time (no changes), and runs it on a copy with one invalid file (non-zero exit, nothing written).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error: unknown command` / `unrecognized arguments` | Wrong yq (Python wrapper, or v3 syntax) | `yq --version`; install mikefarah v4 |
| Other documents vanished after `-i` | `select()` outside the update | `(select(...) \| .path) = value` |
| Value became `1.1` or a number | `env()` parsed it as YAML, or the literal was unquoted | `strenv()`; quote literals in the expression |
| `Error: cannot test on non-string` style messages | `test()` applied to maps or nulls | `select(tag == "!!str")` before `test()` |
| Too many lines changed in the diff | yq normalised indentation | Reformat once in a separate commit; set `-I` |
| Header comment disappeared | It was attached to the deleted first key | Re-add it or move it above `services:` before deleting |
| Script half-way through left mixed files | Edited originals in a loop | Edit a copy; write back all or nothing |
| `yq -i` on a symlink replaced the link | Rename-based write | Edit the target path |
| Merge lost a list entry | `*` replaces arrays | `*+` to append, or merge the lists explicitly |

## 10. Best practices

- Pin the yq version in scripts and CI images, and check it at the start of every script.
- Edit by path and key; add type and value conditions; never use `sed` on YAML trees.
- Pass values with `strenv()`/`env()`; quote literal strings inside expressions.
- Keep data that changes (versions, action majors) in a data file, not in the script.
- Validate before and after; use the consumer's validator, not only yamllint.
- Work on a copy and write back atomically; review `git diff` before committing.
- Remove the obsolete Compose `version` key and keep action majors current (DEP-29, DEP-38).

## 11. Knowledge check

1. How do you tell which yq is installed, and why does it matter?
2. Write a yq command that prints the `image` of the `menu` service in `compose.yaml`.
3. Write a command that sets `.spec.replicas` to the value of the shell variable `REPLICAS` (a number) in place in `deploy.yaml`.
4. A file has a Deployment and a Service. What happens with `yq -i 'select(.kind == "Service") | .spec.type = "NodePort"' app.yaml`, and what is the correct command?
5. Why is `yq '.. | select(key == "image")'` safer for a version bump than `sed -i 's/1.4.2/1.5.0/g'`? Name two things the sed command could break.
6. What does `yq eval-all '. as $f ireduce ({}; . * $f)' a.yaml b.yaml` produce, and what happens to lists that appear in both files?
7. Convert `package.json` to YAML with yq, and name one thing that cannot survive the way back from YAML to JSON.
8. Describe the steps of a safe bulk edit across 50 YAML files.

## 12. Practical assignment

**Task: environment overlays.** Brewbase keeps `base.yaml` (settings for all environments) and `staging.yaml` / `prod.yaml` (overrides) for the orders-api configuration.

1. Write the three files: base with `log_level: info`, `replicas: 2`, a `features` map (three flags) and a list `allowed_origins`; staging overriding `log_level: debug` and one feature; prod overriding `replicas: 4` and adding one origin.
2. Write `render.sh ENV` that prints the merged configuration for `staging` or `prod` using `yq eval-all` and `*`, with prod's origins **appended** to the base list rather than replacing it, and exits 2 for any other environment name.
3. Write `set-flag.sh ENV FLAG true|false` that sets `features.FLAG` in the overlay file with `strenv()`, in place, keeping comments, and refuses unknown flags (flags not present in `base.yaml`) with exit 1.
4. Both scripts check that mikefarah yq v4 is installed and pass ShellCheck.

**Acceptance criteria:** `render.sh prod` shows `replicas: 4`, all base origins plus the new one, and the base log level; `set-flag.sh staging nonexistent true` exits 1 and changes nothing; a comment in `staging.yaml` survives `set-flag.sh`.

Hints: [`../exercises/L16_hints.md`](../exercises/L16_hints.md) · Reference solution: [`../exercises/L16_solution.md`](../exercises/L16_solution.md) · Knowledge-check answers: [`../exercises/L16_answers.md`](../exercises/L16_answers.md)

## 13. Lesson summary

- Two tools are called yq: use mikefarah/yq v4 and check `yq --version` in scripts.
- yq uses jq-like paths on YAML: `.a.b`, `.[]`, `select`, `keys`, plus `..`, `key`, `tag` and wildcard `==`.
- `-i` edits in place; `=` sets, `|=` updates; `del()` removes; `strenv()`/`env()` bring in shell values safely.
- Multi-document files are processed per document; keep selections inside the left side of updates.
- `-o json`, `-p json`, `-P` convert and pretty-print; `eval-all` with `*` deep-merges (arrays replaced unless `*+`).
- yq keeps comments and most style but normalises indentation; review diffs.
- Bulk edits: validate, edit a copy, validate, write back all or nothing.

## 14. Further learning

Optional. This lesson is complete without these.

- [jq Manual](https://jqlang.org/manual/) (jq project): yq's expression language follows jq closely; the manual's sections on paths, `select` and assignment apply almost unchanged.
- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (community): the YAML page is a quick refresher on the syntax yq preserves.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): tips for working with structured data on the command line.
