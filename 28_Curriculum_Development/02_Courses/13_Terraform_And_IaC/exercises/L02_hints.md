# C13-L02 First configuration with Terraform and OpenTofu: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the lab</summary>

Copy the solution of LAB02 (or your own `main.tf`) into `terraform/`. Add two variables: `web_image` with `type = string` and default `"nginx:1.27-alpine"`, and `page_title` with `type = string` and a default such as `"Brewbase web"`. Use `var.web_image` as the `name` of `docker_image.web`.
</details>

<details>
<summary>Hint 2: use the title in the page</summary>

In `local_file.index`, set `content = "<h1>${var.page_title}</h1>\n"`. A change to the variable changes the content, which forces the file to be replaced.
</details>

<details>
<summary>Hint 3: two directories</summary>

`mkdir terraform opentofu`, put `main.tf` in `terraform/`, copy it to `opentofu/`, then run `terraform init` in the first and `tofu init` in the second. Run only one stack at a time because both use the same container name and port, or give the second a different `host_port` and `name`.
</details>

<details>
<summary>Hint 4: .gitignore and commits</summary>

`.gitignore` content: `.terraform/`, `*.tfstate`, `*.tfstate.*`, `site/`. Commit the lock files, which `init` creates. Check with `git ls-files`.
</details>

<details>
<summary>Hint 5: the three differences</summary>

Look at the first lines of `init` output, the provider address inside each lock file, and the final line of `version` output. A fourth thing to compare: the exact wording of the `Apply complete` line.
</details>
