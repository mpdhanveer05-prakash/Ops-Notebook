# C07-L11 Remove the secrets from the nightly job: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Run the scanner on the starting script first and read the two hits. Your fix must remove *both*: the bare token and the `token = '...'` assignment. Writing the token into a variable with a different name does not help; it is still a literal in the file.
</details>

<details>
<summary>Hint 2: getting the value without a prompt</summary>

Put the lookup in a function called `Get-BrewToken`. Test `$env:BREWOPS_TOKEN` first (a non-empty string is truthy in an `if`). Then check `Get-Command Get-Secret -ErrorAction SilentlyContinue` before calling `Get-Secret`, so the script works on machines that do not have the module.
</details>

<details>
<summary>Hint 3: the failure message</summary>

End the function with `throw 'No token: ...'`. The check looks for the words `No token`. A vault on your machine may supply the token, so to test the failure path unset `BREWOPS_TOKEN` and remove the vault secret, or test on a machine without the module.
</details>

<details>
<summary>Hint 4: the scanner function</summary>

Read the file line by line with `Get-Content`, keep a line counter, and emit a `[pscustomobject]@{ Line = $n; Match = $m.Value }` for every `[regex]::Matches($line, $pattern)` result. Two patterns are enough: the `brew-` token shape and a `password|token|secret|apikey` assignment of a quoted literal with eight or more characters. Inside a single-quoted PowerShell string, write a single quote as two.
</details>

<details>
<summary>Hint 5: NOTES.md</summary>

Cover four points in your own words: the scheduled-task source and why; the CI source and why; what `Authentication None` gives up; and "rotate the old token because it sat in a file other people could read". One short paragraph each is enough.
</details>
