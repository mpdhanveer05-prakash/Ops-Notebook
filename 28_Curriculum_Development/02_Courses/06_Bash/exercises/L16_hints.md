# C06-L16 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: merging two files</summary>

`yq eval-all '. as $f ireduce ({}; . * $f)' base.yaml prod.yaml` merges left to right. Replace `*` with `*+` to append lists instead of replacing them. In a Bash script, the `$f` inside single quotes is a yq variable; tell ShellCheck with `# shellcheck disable=SC2016`.
</details>

<details><summary>Hint 2: refusing unknown environments</summary>

A `case` statement with `staging|prod)` and a `*)` branch that prints usage and exits 2 keeps the environment name from ever reaching a file path unchecked.
</details>

<details><summary>Hint 3: checking that a flag exists</summary>

`yq '.features | has(strenv(FLAG))' base.yaml` prints `true` or `false`. Export `FLAG` first; compare the output with `[[ ... == true ]]`.
</details>

<details><summary>Hint 4: setting a boolean, not a string</summary>

`yq -i '.features[strenv(FLAG)] = env(VALUE)' staging.yaml` - `env()` parses `true` as a boolean. Check the type with `yq '.features.loyalty_points | tag'` (`!!bool`).
</details>

<details><summary>Hint 5: proving comments survive</summary>

Put a comment in `staging.yaml`, run `set-flag.sh`, and `grep` for the comment. yq keeps comments on nodes it does not delete.
</details>
