# C05-L10 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: one reader and one writer per format</summary>

Write `read(path, types)` and `write(data, path)`, each a chain of `if kind == "json": ...` branches, with the kind taken from `path.suffix.lower()` (map `.yml` to `yaml`). `main()` just calls one then the other.
</details>

<details><summary>Hint 2: CSV types</summary>

Keep a dictionary of conversion functions: `{"int": int, "float": float, "str": str, "bool": ...}`. Parse `--types` with `dict(item.split("=", 1) for item in text.split(",") if item)`, reject unknown type names, and convert each row's cell after `csv.DictReader`. Leave empty cells alone.
</details>

<details><summary>Hint 3: dates to JSON</summary>

`json.dumps(data, indent=2, default=fn)` where `fn` returns `o.isoformat()` for `datetime.date` and `datetime.datetime` (a `datetime` is a subclass of `date`, but check both for clarity) and raises `TypeError` otherwise.
</details>

<details><summary>Hint 4: what CSV can hold</summary>

CSV output needs a `list` of `dict`s whose values are not `dict` or `list`. Check that before opening the output file, so a failed conversion does not leave an empty file behind. Header: `list(dict.fromkeys(k for row in data for k in row))` keeps first-seen order without duplicates.
</details>

<details><summary>Hint 5: exit codes without tracebacks</summary>

Wrap reading in `try` and catch `OSError, ValueError, KeyError, yaml.YAMLError, tomllib.TOMLDecodeError` and your own error class → exit 2. Wrap writing separately → exit 1. `json.JSONDecodeError` is a subclass of `ValueError`, so it is already covered.
</details>
