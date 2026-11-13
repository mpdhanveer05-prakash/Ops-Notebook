# C05-L11 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: two outputs, two techniques</summary>

The targets file is JSON, so build a Python list of dicts and `json.dumps(groups, indent=2, sort_keys=True) + "\n"`. Only the hosts file needs a template. Load the template from the script's own folder: `FileSystemLoader(Path(__file__).resolve().parent)`.
</details>

<details><summary>Hint 2: services in name order in the template</summary>

Jinja2's `dictsort` filter iterates a mapping as sorted `(key, value)` pairs: `{% for name, svc in services | dictsort %}`. For column alignment, `{{ "%-15s" | format(h.ip) }}` pads the IP to 15 characters.
</details>

<details><summary>Hint 3: validation that catches quoted ports</summary>

`isinstance(port, int)` is false for `"8000"`, which is what you want. Remember that `True` is an `int` in Python, so exclude `bool` explicitly. For addresses, `ipaddress.ip_address(str(value))` raises `ValueError` for `10.20.0.321`. Collect all messages in a list and print them all before exiting 2.
</details>

<details><summary>Hint 4: reuse the lesson's helpers</summary>

`write_if_changed` from section 7.7 and the `difflib.unified_diff` call from section 7.8 are exactly what steps 4 and 5 need. In `--check` mode, read the current file if it exists (otherwise compare with an empty list) and set a flag when any diff is non-empty.
</details>
