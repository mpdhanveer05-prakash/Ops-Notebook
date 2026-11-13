# C05-LAB11: The config generator that broke staging

## Objective

A provided generator, `gen.py`, renders the Brewbase NGINX upstream block and `orders-api` settings from YAML values files for `dev`, `staging` and `prod`. After the last change, **staging NGINX refuses to start and `orders-api` in staging reads the wrong feature flag.** Find and fix the three faults, then make the generator safe: `StrictUndefined`, value validation, idempotent atomic writes and a `--diff` mode.

**Success:** all three environments render, the shipped validator (standing in for `nginx -t`) accepts the NGINX files, and re-running reports no changes.

## Environment and cost

Ubuntu 24.04 (native, VM or WSL2), or any OS with Python 3.12+ and Bash. Free. About 60 minutes. Needs internet access once, for `pip install`. Work directory `~/c05-lab11`.

## Prerequisites

C05-L11 (this lesson), C05-L10 (YAML in Python).

## Tools and versions

Python 3.12, PyYAML 6.0.2, Jinja2 3.1.6 (MarkupSafe 3.0.2), pinned in `requirements.txt`. `nginx_check.py` is a small offline checker for these generated files; if you have NGINX installed, `nginx -t -c` on a full configuration is the real test.

## What you will build

```text
~/c05-lab11/
├── gen.py                     the generator (you fix and extend it)
├── nginx_check.py             offline stand-in for nginx -t (do not change)
├── templates/
│   ├── nginx-upstream.conf.j2
│   └── orders-api.env.j2
├── values/  base.yaml dev.yaml staging.yaml prod.yaml
└── out/<env>/nginx-upstream.conf, out/<env>/orders-api.env
```

Target behaviour of the fixed generator:

```text
$ .venv/bin/python gen.py staging
unchanged: out/staging/nginx-upstream.conf
unchanged: out/staging/orders-api.env
$ .venv/bin/python gen.py staging --diff; echo "exit=$?"
exit=0
```

Exit codes: 0 rendered (or `--diff` found no differences), 1 `--diff` found differences, 2 invalid values or a missing template variable.

## Steps

### 1. Reproduce the symptoms

```bash
cd ~/path/to/labs/LAB11_The_Config_Generator_That_Broke_Staging
bash setup.sh
```

```text
nginx_check: [emerg] out/staging/nginx-upstream.conf:16: "proxy_read_timeout" directive invalid value "s"
nginx_check: configuration file test failed
COUNTRY=False
API_VERSION=1.1
FEATURE_NORDIC_PRICING=off
Ready: the staging output above is wrong. Work in /home/learner/c05-lab11
```

Before reading further, write down a hypothesis for each of the three wrong lines.

### 2. Look at the data the template receives

```bash
cd ~/c05-lab11
.venv/bin/python -c 'import yaml; print(yaml.safe_load(open("values/staging.yaml")))'
grep -n proxy_read_timeout values/*.yaml templates/*
```

Compare the printed types with what `values/staging.yaml` *looks* like. Which values are not strings? Which key exists for dev and prod but not for staging? Why did rendering not fail?

### 3. Fix the values

Quote what YAML 1.1 would misread (`country: "NO"`, `api_version: "1.10"`), and decide where `proxy_read_timeout` belongs (staging's file, or `base.yaml` as a shared default). Quote the other environments' country and version too: they work today by luck.

### 4. Make the generator fail loudly

- Create the Jinja2 `Environment` with `undefined=StrictUndefined` (and `keep_trailing_newline=True`). Catch `jinja2.UndefinedError` and exit 2 with the environment and variable name.
- After merging values, check types and formats of the keys you now know are dangerous: `country` must be a two-letter upper-case `str`, `api_version` a `str` like `1.10`. Report every problem and exit 2 **before** writing any file.

Re-introduce each fault in a copy (`cp -r values /tmp/v && sed -i 's/^country:.*/country: NO/' /tmp/v/staging.yaml`, then `gen.py staging --values /tmp/v --out /tmp/o`) and confirm the generator refuses.

### 5. Idempotent, atomic writes

Replace the unconditional `write_text` with a function that compares content, writes a temporary file in the same directory and `os.replace`s it, and print `changed: PATH` or `unchanged: PATH`. Run the generator twice; the second run must say `unchanged` for every file.

### 6. Add `--diff`

With `--diff`, render as usual, compare each file with `difflib.unified_diff` (lines with `keepends=True`), print the diff, **write nothing**, and exit 1 if any file differs.

```bash
sed -i 's/^DB_POOL_SIZE=.*/DB_POOL_SIZE=25/' out/staging/orders-api.env
.venv/bin/python gen.py staging --diff; echo "exit=$?"
```

```text
--- out/staging/orders-api.env (current)
+++ out/staging/orders-api.env (desired)
@@ -4,4 +4,4 @@
 API_VERSION=1.10
 LOG_LEVEL=INFO
 FEATURE_NORDIC_PRICING=on
-DB_POOL_SIZE=25
+DB_POOL_SIZE=20
exit=1
```

### 7. Render everything and validate

```bash
for e in dev staging prod; do .venv/bin/python gen.py "$e"; done
.venv/bin/python nginx_check.py out/*/nginx-upstream.conf
```

```text
nginx_check: the configuration file out/dev/nginx-upstream.conf syntax is ok
nginx_check: the configuration file out/prod/nginx-upstream.conf syntax is ok
nginx_check: the configuration file out/staging/nginx-upstream.conf syntax is ok
```

## Validation

```bash
bash check.sh
```

Right after `setup.sh`, `check.sh` fails (that proves the faults are real). It renders into a temporary folder and checks: all three environments render; `nginx_check.py` accepts all NGINX files; staging has `COUNTRY=NO`, `API_VERSION=1.10`, `FEATURE_NORDIC_PRICING=on` and the `X-Api-Version 1.10` header; a second run reports `unchanged` and rewrites no file; `--diff` prints a unified diff, exits 1 and writes nothing, and is silent with exit 0 when up to date; removing `proxy_read_timeout`, or writing `country: NO` or `api_version: 1.10` unquoted, makes `gen.py` fail.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `UndefinedError: 'dict object' has no attribute 'weight'` after adding `StrictUndefined` | The template reads an optional key | It already uses `is defined`; check you did not edit that line |
| Second run still says `changed` | Template lost its final newline, or you compare with different line endings | `keep_trailing_newline=True`; read and write with the same encoding |
| `check.sh` says a file was rewritten although content is equal | Writing first and comparing afterwards | Compare before opening for writing |
| `Invalid cross-device link` | Temporary file created in `/tmp` | `tempfile.mkstemp(dir=path.parent)` |
| Validation rejects `api_version: "2.4"` | Pattern too strict | Accept `^\d+\.\d+(\.\d+)?$` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Run `yamllint` (`pip install yamllint`) over `values/` and enable its `truthy` and `key-duplicates` rules.
- If Docker is available (C12), validate with the real thing: mount the generated file into `nginx:1.27` inside an `http {}` block and run `nginx -t`.
- Add `--all` to render the three environments in one run with a single exit code.
