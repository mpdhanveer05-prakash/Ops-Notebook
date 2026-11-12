# C06-L07 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: validate everything before deleting anything</summary>

Order matters: parse `--dry-run`, check the argument count, check `DIR`, resolve it, refuse dangerous targets, check `KEEP`. Only after all of that, list the archives. A `die STATUS MESSAGE` helper keeps each check to one line.
</details>

<details><summary>Hint 2: refusing / and home</summary>

Resolve the real path with `real=$(cd "$dir" && pwd -P)` (this also follows symbolic links), and compare with `/` and `$(cd ~ && pwd -P)`. Note that `${1%/}` turns `/` into an empty string, which your "not a directory" check then catches.
</details>

<details><summary>Hint 3: the list of archives</summary>

With `shopt -s nullglob`, `archives=("$real"/menu-*.tar.gz)` is an array sorted by name, oldest first, and empty if nothing matches. The ones to delete are the first `count - keep` elements: `"${archives[@]:0:count-keep}"`.
</details>

<details><summary>Hint 4: continuing after a failed deletion</summary>

Use `if rm -f -- "${f:?}"; then echo "deleted ..."; else echo "cannot delete ..." >&2; status=1; fi` inside the loop. The `if` keeps `set -e` from stopping the loop at the first failure, and `status` carries the result to the end.
</details>

<details><summary>Hint 5: the KEEP check without the && || trap</summary>

`[[ $keep =~ ^[0-9]+$ ]] && ((keep >= 1)) || die ...` works but ShellCheck warns (SC2015). Write it as `if [[ ! $keep =~ ^[0-9]+$ ]] || ((keep < 1)); then die ...; fi`.
</details>
