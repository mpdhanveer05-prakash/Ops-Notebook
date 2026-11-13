# C05-L10 Knowledge check: answers

1. (a) **`json.loads(text)`** - parse from a string. (b) **`json.dump(obj, f)`** - write to an open file. (c) **`json.dumps(obj)`** - produce a string. Memory aid: the **s** functions work with **s**trings.

2. The unsafe loader honours tags such as `!!python/object/apply:os.system`, which call Python functions while parsing. Anyone who can send a request body can then run commands on the server, before your code has even looked at the data. Use `yaml.safe_load(request_body)`, which builds only plain data and raises `ConstructorError` on such tags.

3. PyYAML (YAML 1.1 rules): `country` → `False`, `version` → `1.1` (float), `debug` → `False`, `port` → `8080` (int). Quoted, all four are strings:
   ```yaml
   country: "NO"
   version: "1.10"
   debug: "off"
   port: "8080"
   ```
   (Whether `port` *should* be a string depends on the consumer; the point is that quoting makes the type explicit.)

4. ```python
   with open("k8s/all.yaml", encoding="utf-8") as f:
       for index, doc in enumerate(yaml.safe_load_all(f)):
           if doc is None:          # the trailing --- produces an empty document
               continue
           print(index, doc["kind"], doc["metadata"]["name"])
   ```

5. ```python
   containers = ((deploy.get("spec") or {}).get("template") or {}).get("spec") or {}
   images = [c.get("image") for c in (containers.get("containers") or [])]
   ```
   Using `or {}` / `or []` instead of `.get(key, {})` also covers keys that exist with the value `null`. A clearer alternative for anything bigger is to validate the shape with a schema first and then index directly.

6. Use a validator object and **`iter_errors(doc)`** to collect **all** errors in one run instead of stopping at the first. Each reported error should include the **file**, the **document number** for multi-document files, the **path** to the bad value (`spec.template.spec.containers[0].image`, built from `error.absolute_path`) and the **message**. Exit non-zero if there was at least one.

7. **JSON:** `json.dump` raises `TypeError: Object of type date is not JSON serializable` for `last_counted`; pass `default=` that returns `isoformat()` (or convert the field first). Nested `locations` lists are fine in JSON. **CSV:** every value becomes text, the date is written as `2026-11-01` (fine) but the nested `locations` list would be written as its Python representation `['A1', 'B2']`, which no one can read back correctly. Flatten it deliberately: one row per item-location pair, or join with a separator into a single column and document it. Record column types for converting back.

8. **pydantic** fits inside an application: you get typed objects, defaults and editor completion, and lenient conversion (`"3"` → `3`) is handy for user input or environment variables. **JSON Schema** is better as a language-neutral contract for files checked in CI: the same schema works in editors and other tools, and its strictness is the point - `replicas: "3"` is invalid for the Kubernetes API, so a CI check that silently accepted it would let a broken manifest through to `kubectl apply`.
