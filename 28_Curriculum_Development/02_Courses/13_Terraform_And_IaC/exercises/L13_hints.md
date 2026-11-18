# C13-L13 Building machine images with Packer: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: template structure</summary>

Your `brewbase-worker.pkr.hcl` needs at least: a `packer` block with `required_plugins { docker = { source = "github.com/hashicorp/docker", version = "~> 1" } }`, a `source "docker" "worker"` block with `image = "python:3.12-slim"` and `commit = true`, and a `build` block referencing that source with `file`, `shell`, and `docker-tag` provisioner/post-processor blocks. Put versioned values in a `.pkrvars.hcl` file.
</details>

<details>
<summary>Hint 2: provisioner order</summary>

Packer runs provisioners in declaration order. Upload application files with `file` before running `shell` to install them, otherwise `pip install` cannot find `requirements.txt`. The smoke-test command (`python -m py_compile worker.py`) goes at the end of the shell provisioner after the install.
</details>

<details>
<summary>Hint 3: tagging and the manifest</summary>

The `docker-tag` post-processor tags the committed image:
```hcl
post-processor "docker-tag" {
  repository = "brewbase-worker"
  tags       = [var.version, "latest"]
}
```
Add a `manifest` post-processor after `docker-tag` to write `manifest.json`. Terraform then reads it with `jsondecode(file("${path.module}/manifest.json")).builds[0].artifact_id`.
</details>

<details>
<summary>Hint 4: consuming the image in Terraform</summary>

Pass the image reference from `manifest.json` to the Docker container resource:
```hcl
locals {
  worker_image = jsondecode(file("${path.module}/manifest.json")).builds[0].artifact_id
}
resource "docker_container" "worker" {
  image = local.worker_image
  ...
}
```
Run `packer build` before `terraform apply` in your CI pipeline so the manifest is always present.
</details>

<details>
<summary>Hint 5: using packer validate and fmt</summary>

Always run `packer fmt .` to normalise the template, then `packer validate -var-file=1.0.0.pkrvars.hcl .` before building. `validate` catches missing variables, unknown provisioner types, and HCL syntax errors without spending time building. Add both to your CI pipeline before `packer build`.
</details>
