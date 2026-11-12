# C06-LAB14 Repair ten broken config files

> Lesson: [C06-L14 YAML and JSON syntax primer](../../lessons/L14_YAML_And_JSON_Syntax_Primer.md) · Tier: `local-vm` · Cost: free · About 60 minutes · **Broken start** · Status: draft (setup, solution, check and cleanup ran locally with Python 3.13 and PyYAML 6.0; jq and yamllint were replaced by small Python stand-ins there, so the real jq/yamllint steps are not yet verified on the course VMs or in CI)

## Objective

Ten Brewbase configuration files either fail to load or load with the wrong values. Each comes with the message a tool printed. Make the smallest fix to each so it passes its validator and loads with the values its author intended.

## Environment and cost

ubu1 or rocky1. Free. `setup.sh` installs `jq`, `yamllint` and PyYAML (`python3-yaml`; on Rocky `python3-pyyaml` and yamllint from EPEL). Work directory `~/c06-lab14`.

## Prerequisites

C06-L14 sections 4, 5.2 and 7. An editor that shows whitespace.

## Tools and versions

| Tool | Version written against |
|---|---|
| jq | 1.7.1 (Ubuntu 24.04) |
| yamllint | 1.33 (Ubuntu 24.04) |
| PyYAML | 6.0 (a YAML 1.1 loader) |

## What you start with

```text
~/c06-lab14/
├── configs/   01-compose.yaml  02-ci.yml  03-cloud-init.yaml  04-deployment.yaml  05-package.json
│              06-settings.json 07-stores.yaml 08-versions.yaml 09-motd.yaml 10-menu.json
└── errors/    01-compose.txt ... 10-menu.txt   (what a loader printed for each file)
```

The messages were produced with Python 3.13's `json` module and PyYAML. Python 3.12 (Ubuntu 24.04) words some JSON errors differently - for example a trailing comma is reported as `Expecting property name enclosed in double quotes`; the line and column are what matter.

What the authors intended:

| File | Intended |
|---|---|
| 01 | `orders` service, image `brewbase/orders-api:1.4.2`, one port `"8080:8080"`, `LOG_LEVEL: info` |
| 02 | a workflow whose top-level key is the **string** `on` |
| 03 | user `deploy` in group `sudo` with shell `/bin/bash`; `package_update: true` |
| 04 | two containers, each with `name` and `image` |
| 05, 06, 10 | the same keys and values, as valid JSON (no comments, no trailing commas, double quotes) |
| 07 | `country` values are the strings `NO` and `PT` |
| 08 | `python` is the string `3.10`, `node` the number 22, `api_version` the string `1.10` |
| 09 | `motd` is three lines, each ending in a newline |

## Steps

1. `bash setup.sh`, then `bash check.sh` - everything fails. *Why:* confirms the starting state.
2. For each file: read `errors/NN-*.txt`, open the file with whitespace visible (`cat -A configs/01-compose.yaml` shows TABs as `^I`), find the cause - often on the line *before* the reported one - and fix it.
3. Re-check one file at a time: `python3 -c 'import yaml,sys; print(yaml.safe_load(open(sys.argv[1])))' configs/07-stores.yaml` or `jq . configs/05-package.json`.
4. Make the smallest change; do not rewrite files or reorder keys.
5. `bash check.sh` until everything passes.

## Validation

`check.sh` runs `jq empty` on each JSON file, `yamllint` with the `relaxed` preset (line length disabled) on each YAML file and fails on TABs; then `files/intended.py` loads all ten with Python's `json` and PyYAML and compares them with the intended data above.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `found character '\t'` | TAB in indentation | Replace with spaces |
| `expected <block end>` | One key at a different column from its siblings | Align with the key above |
| `mapping values are not allowed here` | A key indented deeper than the key it belongs beside | Align `image` with `name` |
| Loads, but checker says `False` | Unquoted `NO`/`on` | Quote it |
| Loads, but `3.1` / `1.1` | Unquoted version | Quote it |
| `motd` is one line | Plain scalar folded | `motd: |` and indent the lines |
| jq error near a `}` | Trailing comma before it | Remove the comma |

## Cleanup

`bash cleanup.sh`; `bash check.sh --cleaned`.

## Stretch goals

- Write a `.yamllint` that extends `default` and fix every warning it reports on the ten files.
- Paste each fixed YAML file into the CHK-YAML checker on the lesson page and compare its YAML 1.2 interpretation with PyYAML's - which unquoted values would differ?
- Convert every YAML file to JSON with Python and back, and see which features (comments, the anchor-free layout) survive.
