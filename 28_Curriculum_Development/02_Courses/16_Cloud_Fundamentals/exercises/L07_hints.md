# C16-L07 Troubleshooting: the VM that never came up: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: shape of the runbook</summary>

Use three headings, one per symptom class. Under each, number the steps in the order you would run them, and after each step write in brackets where the evidence comes from (for example "[provider console output]" or "[/var/log/cloud-init-output.log]"). Keep it to one page: if a step needs a paragraph, it is two steps.
</details>

<details>
<summary>Hint 2: choosing your own fault</summary>

Pick a fault that cloud-init or YAML really treats differently from what you meant. Good candidates: `permissions: 0644` written without quotes (YAML reads it as a number); a `runcmd` entry as one string with a quote error; indentation of a list item under `packages`; two `listen` lines that conflict. Avoid faults that only change wording.
</details>

<details>
<summary>Hint 3: detecting the unquoted permissions fault</summary>

After `yaml.safe_load`, the `permissions` value of a file entry is an `int` (YAML 1.1 reads `0644` as an octal number, 420). Loop over `write_files`, and call the check `bad(...)` if `permissions` exists and is not a `str`.
</details>

<details>
<summary>Hint 4: the incident note</summary>

Symptom is what you saw, with exact words. Cause includes why it was hard to see (for example "the YAML was valid, so the parser raised nothing; the value was the wrong type"). Fix is the exact edit. Prevention names controls: a validator step in CI, a rule in review, a test from outside.
</details>

<details>
<summary>Hint 5: self-review checklist</summary>

Does every runbook step name an evidence source? Did you mark the provider commands "check current documentation"? Does the validator still pass on the original fixed file after your extension? Is there any private key or secret in your files?
</details>
