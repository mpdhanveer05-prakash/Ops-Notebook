# C13-L01 Why infrastructure as code: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: where to start</summary>

Run `bash setup.sh` from LAB01, then read both `script/brewbase.sh` and `decl/main.tf` before running anything. Predict what the second run of each will do and write the prediction down. A comparison is only convincing if the prediction came first.
</details>

<details>
<summary>Hint 2: the manual-change experiment</summary>

Delete exactly one managed file (`site/conf/brewbase.conf`) in each version and run each approach again. For the declaration use `plan` first and read which symbol is used for the resource (`+` means create). For the script, note what it prints and what the config file looks like afterwards.
</details>

<details>
<summary>Hint 3: the four-jobs paragraph</summary>

For each tool write one sentence of the form "X does ... for Brewbase, and hands ... to Y". For instance: Packer builds the web image and hands its ID to Terraform. Check that every tool appears exactly once.
</details>

<details>
<summary>Hint 4: the tool-choice paragraph</summary>

Name two licence facts (BSL since August 2023 for Terraform after 1.5.x; OpenTofu is MPL 2.0 under the Linux Foundation and CNCF) and one practical fact (the configurations in this lab run on both tools). Then decide. There is no single right answer; an unreasoned answer loses marks.
</details>

<details>
<summary>Hint 5: the repository</summary>

Create `.gitignore` containing `.terraform/`, `*.tfstate`, `*.tfstate.backup` before the first `git add`. Commit `main.tf` and `.terraform.lock.hcl` first (the lock file is created by `init`), then `comparison.md`. Check with `git ls-files`.
</details>
