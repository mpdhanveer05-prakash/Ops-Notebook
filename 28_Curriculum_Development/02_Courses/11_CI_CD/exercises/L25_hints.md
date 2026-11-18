# C11-L25 Practical assignment: hints

<details><summary>Hint 1: the threat model table</summary>

One row per workflow. Columns: trigger, token permissions, secrets, runner, untrusted input it touches, code it executes, OWASP ids. The row to worry about is the one with untrusted input and privileges together.
</details>

<details><summary>Hint 2: pins</summary>

For each action open its releases page, find the version, and follow the tag to its commit. Use the full 40-character SHA and put the version in a comment. Check that the repository owner is the real publisher.
</details>

<details><summary>Hint 3: secrets</summary>

Move any secret out of workflows that run on pull requests. If a deploy needs it, put the deploy in a separate workflow triggered by pushes to `main` or tags, with an environment that requires approval, and give the secret to the single step that needs it.
</details>

<details><summary>Hint 4: the analyser job</summary>

A job on `ubuntu-24.04` that installs the two tools from their official releases (pin the versions) and runs `actionlint` and `zizmor --min-severity=high .github/workflows`. Check zizmor's documented exit codes: a high-severity finding gives a non-zero status.
</details>

<details><summary>Hint 5: the demonstration</summary>

Open an issue titled `x"; echo INJECTED; echo "` and show the log prints it as text. Open a PR that adds `echo "token is: $NPM_TOKEN"` to a test; show that the value is empty.
</details>
