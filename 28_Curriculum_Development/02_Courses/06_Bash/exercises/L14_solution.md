# C06-L14 Practical assignment: reference solution

Open only after you have a complete answer of your own.

The YAML file and the equality check were run with Python 3.13 and PyYAML 6.0. `check-stores.sh` passed ShellCheck; its `yamllint` and `jq` steps were not run on the authoring machine (neither tool was installed) - run it on ubu1.

## stores.yaml

```yaml
---
# Brewbase stores (C06-L14 assignment)
hours: &standard
  opens: "07:00"
  closes: "19:00"
stores:
  - city: Oslo
    country: "NO"
    <<: *standard
    seats: 40
    wifi: true
    menu_version: "2.10"
    features: [drive-through, oat-milk]
    notes: |
      Closed on 17 May (national day).
      Card payments only.
  - city: Lisbon
    country: "PT"
    <<: *standard
    seats: 28
    wifi: false
    menu_version: "2.10"
    features: [terrace]
    notes: |
      Terrace opens April to October.
  - city: Dublin
    country: "IE"
    opens: "06:30"
    closes: "20:00"
    seats: 55
    wifi: true
    menu_version: "2.10"
    features: [oat-milk, quiet-room]
    notes: |
      Busiest store; two baristas before 09:00.
      Deliveries at 05:45.
```

## stores.json (first store; the other two follow the same shape)

Note that JSON has no anchors: the shared hours are written out in each store, and `notes` uses `\n` escapes.

```json
{
  "hours": {
    "opens": "07:00",
    "closes": "19:00"
  },
  "stores": [
    {
      "opens": "07:00",
      "closes": "19:00",
      "city": "Oslo",
      "country": "NO",
      "seats": 40,
      "wifi": true,
      "menu_version": "2.10",
      "features": [
        "drive-through",
        "oat-milk"
      ],
      "notes": "Closed on 17 May (national day).\nCard payments only.\n"
    },
    "..."
  ]
}
```

## Equality check

```bash
python3 -c 'import json, yaml; print(json.load(open("stores.json")) == yaml.safe_load(open("stores.yaml")))'
```

```text
True
```

## .yamllint

```yaml
extends: default
rules:
  line-length: {max: 120}
```

The file starts with `---` because the default configuration expects a document start marker.

## check-stores.sh

```bash
#!/usr/bin/env bash
# check-stores.sh - validate stores.yaml and stores.json (syntax, then key values)
# Usage: check-stores.sh [DIR]     Exit: 0 all good, 1 a check failed
set -euo pipefail
cd "${1:-.}"
yamllint stores.yaml
jq empty stores.json
python3 -c 'import json, yaml, sys; sys.exit(json.load(open("stores.json")) != yaml.safe_load(open("stores.yaml")))' \
  || { echo "stores.json and stores.yaml differ" >&2; exit 1; }
# every country is a two-letter string, every menu_version is the string "2.10"
jq -e 'all(.stores[]; (.country | type == "string" and test("^[A-Z]{2}$")) and .menu_version == "2.10")' \
  stores.json > /dev/null || { echo "a store has a bad country or menu_version" >&2; exit 1; }
echo "stores: OK"
```

## Marking notes

- `country: NO` unquoted fails the task even if the learner's own loader is YAML 1.2.
- The anchor/merge (`<<: *standard`) must produce the same keys as writing them out; the JSON must contain them explicitly.
- `notes` must use `|` (newlines kept); `>` fails the criterion.
- Accept `jq` filters written differently, as long as a missing quote around `NO` makes the script exit non-zero.
