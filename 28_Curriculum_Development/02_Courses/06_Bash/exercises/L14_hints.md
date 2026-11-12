# C06-L14 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: quoting checklist</summary>

Before you save, look at every value: country codes, times (`07:00`), versions (`2.10`) and anything with a leading zero get double quotes. `true`/`false` stay unquoted for the `wifi` boolean.
</details>

<details><summary>Hint 2: sharing the hours with an anchor</summary>

Define the hours once under a top-level key with an anchor (`hours: &standard` and two keys below it), then inside a store write `<<: *standard`. The merge copies `opens` and `closes` into that store's mapping.
</details>

<details><summary>Hint 3: notes with line breaks</summary>

`notes: |` followed by lines indented two spaces more than `notes`. In JSON the same value is one string with `\n` between the lines and at the end.
</details>

<details><summary>Hint 4: the equality test</summary>

`python3 -c 'import json, yaml; print(json.load(open("stores.json")) == yaml.safe_load(open("stores.yaml")))'`. If it prints `False`, print both objects and compare - the merged hours and the final newline of `notes` are the usual differences.
</details>

<details><summary>Hint 5: checking values with jq</summary>

`jq -e 'all(.stores[]; .menu_version == "2.10")' stores.json` exits 0 only if the expression is true. `type == "string"` and `test("^[A-Z]{2}$")` check the country.
</details>
