# C13-L09 Designing reusable modules: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: designing the interface</summary>

Write the example caller first. If calling the module for the `orders-api` service takes more than eight lines of `key = value`, the interface is too wide. Use an `object` type for grouped settings (image, port, env) rather than individual top-level variables for each attribute.
</details>

<details>
<summary>Hint 2: validation</summary>

Use a `validation` block inside the variable definition. For the `name` check, `regex("^[a-z0-9-]+$", var.name) == var.name` rejects uppercase and spaces. For the image, `!endswith(var.image, ":latest")` rejects the `:latest` tag. Write the error message as a direction, not a complaint: "Pin the image tag: ':latest' is not reproducible."
</details>

<details>
<summary>Hint 3: provider handling</summary>

Do not add a `provider` block inside the module. In `versions.tf`, declare the minimum provider version:
```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = ">= 3.0"
    }
  }
}
```
The root module configures and passes the provider; the module just inherits it.
</details>

<details>
<summary>Hint 4: versioning and the upgrade</summary>

`v1.0.0` is your initial release. For `v1.1.0`, add the new optional input with a `null` default and test that `terraform plan` in the root shows no changes after `terraform init -upgrade`. For `v2.0.0`, make one breaking change (such as renaming an input or removing a default), update the CHANGELOG with an upgrade note, and show the caller errors before and the fix after.
</details>

<details>
<summary>Hint 5: consuming from a Git tag</summary>

Use the full HTTPS URL with `?ref=`: `source = "git::https://github.com/example/brewbase-module.git?ref=v1.0.0"`. For a local path version (without pushing to GitHub), use a `file://` URL: `source = "git::file:///absolute/path/to/module-repo?ref=v1.0.0"`. Run `terraform init` after each version change; use `-upgrade` to fetch a newer tag.
</details>
