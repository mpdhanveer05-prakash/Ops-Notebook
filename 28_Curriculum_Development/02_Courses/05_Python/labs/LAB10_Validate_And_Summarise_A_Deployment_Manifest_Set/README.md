# C05-LAB10: Validate and summarise a deployment manifest set

## Objective

Write `summarise.py`, which reads a folder of Brewbase Compose and Kubernetes-style YAML files, validates every document against the JSON Schemas provided, and emits a JSON summary of images, tags, ports and environment variables per service, flagging images tagged `latest` (or with no tag, which means `latest`).

**Success:** your output matches the expected JSON, and all four planted schema errors are reported with file and path.

## Environment and cost

Ubuntu 24.04 (native, VM or WSL2), or any OS with Python 3.12+ and Bash. Free. About 75 minutes. Needs internet access once, for `pip install` from PyPI. Work directory `~/c05-lab10`.

## Prerequisites

C05-L10 (this lesson); C05-L06 (pathlib); C06-L14 (YAML syntax).

## Tools and versions

Python 3.12 (Ubuntu 24.04), PyYAML 6.0.2, jsonschema 4.23.0 - pinned in `files/requirements.txt` and installed into `~/c05-lab10/.venv` by `setup.sh`.

## What you will build

```text
~/c05-lab10/
├── manifests/
│   ├── compose.yaml            5 services (one has a planted error)
│   └── k8s/
│       ├── inventory-api.yaml  Deployment + Service (two documents)
│       ├── orders-api.yaml     Deployment (two planted errors)
│       └── payments.yaml       Deployment with an untagged image
├── schemas/                    compose, deployment and service JSON Schemas
└── summarise.py                you write this
```

```bash
.venv/bin/python summarise.py manifests --schemas schemas --output summary.json
```

Summary shape (sorted keys; one entry per Compose service and per Deployment container):

```json
{
  "errors": [{"document": 0, "file": "compose.yaml", "message": "...", "path": "services.worker"}],
  "latest_tagged": ["compose/orders-api", "k8s/payments/payments"],
  "services": {
    "compose/web": {"env": ["ORDERS_API_URL"], "file": "compose.yaml",
                    "image": "ghcr.io/brewbase/web", "ports": [80], "tag": "1.4.2"},
    "k8s/orders-api/orders-api": {"...": "..."}
  }
}
```

Rules: keys are `compose/<service>` and `k8s/<deployment>/<container>`; `ports` are the **container** ports as sorted integers (`"8080:80"` → `80`); `env` is the sorted list of variable **names** (Compose allows a mapping or a list of `NAME=value` strings); `image` is the repository without the tag; a service with no image has `image` and `tag` `null`. Exit 0 if every document is valid, 1 if there are schema errors.

## Steps

### 1. Set up and look around

```bash
cd ~/path/to/labs/LAB10_Validate_And_Summarise_A_Deployment_Manifest_Set
bash setup.sh
cd ~/c05-lab10 && source .venv/bin/activate
python -c 'import yaml, pprint; pprint.pprint(list(yaml.safe_load_all(open("manifests/k8s/inventory-api.yaml"))))' | head -n 20
```

```text
PyYAML 6.0.2 | jsonschema ready
Ready: source /home/learner/c05-lab10/.venv/bin/activate, then edit /home/learner/c05-lab10/summarise.py
```

Read the three schemas. Which keys are required? Which are integers?

### 2. Load every document

Loop over `sorted(manifests.rglob("*.yaml"))`, read each with `yaml.safe_load_all`, number the documents with `enumerate`, and skip `None`. Use paths relative to the manifest folder in reports (`k8s/orders-api.yaml`) with `.relative_to(...).as_posix()`.

### 3. Validate with the right schema

Load the three schemas with `json.loads`, create `Draft202012Validator` objects, and choose one per document: `services` key → compose; `kind: Deployment` → deployment; `kind: Service` → service. Collect `iter_errors(doc)` into a list of dicts with `file`, `document`, `path` and `message`, where `path` is built from `error.absolute_path`: keys joined with `.`, list indexes as `[n]` - for example `spec.template.spec.containers[0].env[1].value`.

### 4. Extract the summary

For Compose services and Deployment containers, extract image, ports and variable names with `.get()` chains (the documents may be invalid!). Split images carefully:

| Image | Repository | Tag |
|---|---|---|
| `postgres:16.4` | `postgres` | `16.4` |
| `ghcr.io/brewbase/payments` | `ghcr.io/brewbase/payments` | `latest` |
| `registry.brewbase.internal:5000/brewbase/orders-api:2.7.0` | `registry.brewbase.internal:5000/brewbase/orders-api` | `2.7.0` |

A `:` counts as a tag separator only in the part after the last `/`.

### 5. Output and exit code

Print `json.dumps(summary, indent=2, sort_keys=True)` (or write it to `--output`), print one `file#document: path: message` line per error to stderr, and return 1 if there were errors.

```bash
python summarise.py manifests --schemas schemas --output summary.json; echo "exit=$?"
```

```text
compose.yaml#0: services.worker: 'image' is a required property
k8s/inventory-api.yaml#0: spec.replicas: '2' is not of type 'integer'
k8s/orders-api.yaml#0: spec.template.spec.containers[0].env[1].value: 3000 is not of type 'string'
k8s/orders-api.yaml#0: spec.template.spec.containers[0].ports[0].containerPort: 70000 is greater than the maximum of 65535
exit=1
```

Compare your file with `files/expected-summary.json` in the lab folder (`diff <(python -m json.tool summary.json) <(python -m json.tool .../expected-summary.json)`).

## Validation

```bash
bash check.sh
```

`check.sh` runs your script on a fresh copy of the manifests and checks: exit 1; each of the eight services matches the expected entry exactly; `latest_tagged`; each of the four planted errors by file, document and path, and no extra errors; stderr lines naming each file and path; exit 0 for a manifest set containing only the valid `payments.yaml`; and no use of `yaml.load`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `expected a single document in the stream` | `safe_load` on `inventory-api.yaml` | `safe_load_all` |
| Tag `5000/brewbase/orders-api:2.7.0` | Split at the first `:` | Split the last path segment only |
| Only one error per file | `validate()` instead of `iter_errors()` | Collect all errors |
| `check.sh` says service differs only in `ports` | Published port kept instead of container port, or strings | `int(p.split(":")[-1])`, sorted |
| `KeyError: 'image'` for `worker` | Indexing instead of `.get()` | `svc.get("image")` |
| `ModuleNotFoundError: No module named 'yaml'` | Running the system `python3` | `source .venv/bin/activate` or `.venv/bin/python` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add a check that every Deployment's `selector.matchLabels` is a subset of its template labels, and report it like a schema error.
- Accept `--format table` and print an aligned table instead of JSON.
- Read the schemas' `title` and include it in each error line.
