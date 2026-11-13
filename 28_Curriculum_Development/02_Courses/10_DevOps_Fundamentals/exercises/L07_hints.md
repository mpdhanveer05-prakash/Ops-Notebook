# C10-L07 Infrastructure automation and everything as code: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: scoring pain and risk</summary>

Pain reflects the effort and tedium (minutes each, how error-prone the notes say it is). Risk reflects the damage if it goes wrong (an outage, a security exposure, silent data loss). Use the Notes column: "caused an outage" is a high risk, "wrong version copied" is moderate to high. A 5 should be rare. Write one sentence for each score.
</details>

<details>
<summary>Hint 2: the arithmetic</summary>

Frequency × pain × risk, using the frequency as given (0.33 and 0.25 are fractions of a month). Keep the arithmetic visible: `16 × 2 × 4 = 128`. Sort from highest to lowest and check that the sort order matches the numbers.
</details>

<details>
<summary>Hint 3: choosing three</summary>

Start with the top of the ranking, then ask what else matters: does this step build snowflakes, does another step depend on it, is it a security obligation, would a small script remove most of the risk? Say which factor besides the score you used.
</details>

<details>
<summary>Hint 4: redesign, remove and rehearse</summary>

Some steps should vanish instead of being scripted: if packages are installed on every new VM by hand, the real fix is an image that already contains them. Some steps have a low score but a huge cost when wrong the first time: a restore that has never been tested.
</details>

<details>
<summary>Hint 5: making a script idempotent</summary>

Pattern: compute the desired content or line; compare it with what is there; change only if different; print `changed` or `unchanged`. For a whole file, compare `"$(cat file)"` with the desired string. For a line in a file, use `grep -qxF "$line" file`. Use `set -euo pipefail`. Run the script twice and run `cat` of the file after each run.
</details>

<details>
<summary>Hint 6: the ladder</summary>

Rung 1 is a person following a document, rung 2 a script run by a person, rung 3 a declarative description applied by a tool, rung 4 a controller that keeps comparing and correcting. Most of the steps in this runbook start on rung 1. A realistic target for a step is the next rung, not rung 4.
</details>
