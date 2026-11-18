# C13-L05 Diagnosing failed plans and applies: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: a cycle with local_file</summary>

Two `local_file` resources whose `content` reads the other's `content` (for example `content = "a:${local_file.b.content}"` and the reverse) form a cycle. `terraform plan` reports `Cycle:`; `terraform validate` may also report it depending on the version, so run plan to be sure.
</details>

<details>
<summary>Hint 2: unknown keys with random_pet</summary>

`for_each = toset([random_pet.p.id])` fails because the pet name exists only after apply. Fix: literal keys and put `random_pet.p.id` in a value.
</details>

<details>
<summary>Hint 3: a type error in a map(number)</summary>

Declare `variable "ports" { type = map(number) }` and give it `{ web = 80, api = "eighty" }` in a tfvars file. Read the message: it names the key that failed.
</details>

<details>
<summary>Hint 4: the debug log</summary>

Pick the fault that reaches the provider (only fault types that pass validation do). Run `TF_LOG_PROVIDER=DEBUG TF_LOG_PATH=./tf.log terraform plan`, then `grep -n -i "error" tf.log | head`. Quote two lines, and delete the log if it holds anything sensitive.
</details>

<details>
<summary>Hint 5: the runbook phases</summary>

init: constraints and lock file; validate: types and references; plan: cycles and unknown keys; apply: partial applies, API errors. Put each fault in exactly one row.
</details>
