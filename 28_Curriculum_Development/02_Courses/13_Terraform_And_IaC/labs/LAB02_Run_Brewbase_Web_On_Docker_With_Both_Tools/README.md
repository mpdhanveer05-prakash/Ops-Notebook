# C13-LAB02 Run Brewbase web on Docker with both tools

> Lesson: [C13-L02 First configuration with Terraform and OpenTofu](../../lessons/L02_First_Configuration_With_Terraform_And_OpenTofu.md) · Tier: `local-containers` · Cost: free · About 60 to 75 minutes · Status: draft, not yet run end to end

## Objective

Write one configuration that runs the Brewbase web front end on Docker with a published port, apply it with Terraform, destroy it, then apply the **identical** file with OpenTofu. Success means: `curl` returns the page after each apply, a second `plan` reports no changes, and `destroy` leaves no container.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine and internet access. Free: local container, public image `nginx:1.27-alpine`, no accounts. The real Brewbase web image is not published yet, so an nginx container serving a one-page stand-in site plays its role. Port 8082 on the host must be free.

## Prerequisites

C13-L01 and sections 1 to 8 of C13-L02; Docker basics from C12-L04.

## Tools and versions

Terraform 1.16.7 and OpenTofu 1.12.12 (the versions the automation pins), provider `kreuzwerker/docker` `~> 4.0`, provider `hashicorp/local` `~> 2.5`. Record `terraform version`, `tofu version` and `docker version`. Install the tools as shown in section 7.1 of the lesson (CI machines set `INSTALL_TOOLS=1` and `setup.sh` downloads the pinned zips into `~/.local/bin`).

## What you will build

```text
~/c13-lab02/
  terraform/main.tf    YOU WRITE THIS (a skeleton is given)
  opentofu/main.tf     an identical copy
```

## Steps

1. Prepare the folders.
   ```bash
   bash setup.sh
   cd ~/c13-lab02/terraform
   ```
2. Replace the skeleton `main.tf`. It needs:
   - a `terraform` block with `required_version = ">= 1.6.0"` and `required_providers` for `kreuzwerker/docker` (`~> 4.0`) and `hashicorp/local` (`~> 2.5`);
   - an empty `provider "docker" {}` block;
   - a variable `host_port` (number, default 8082);
   - a `local_file` named `index` that writes `site/index.html` containing a heading with the words `Brewbase web`;
   - a `docker_image` named `web` for `nginx:1.27-alpine` with `keep_locally = true`;
   - a `docker_container` named `web` called `c13-lab02-web` that uses the image's `image_id`, publishes container port 80 on `var.host_port`, and bind-mounts the `site` folder (absolute path, via `abspath`) read-only at `/usr/share/nginx/html`;
   - an output `url`.
3. Run the workflow with Terraform.
   ```bash
   terraform init
   terraform fmt
   terraform validate
   terraform plan
   terraform apply
   curl -s localhost:8082
   terraform plan -detailed-exitcode; echo "exit=$?"
   ```
   Expected: `Plan: 3 to add, 0 to change, 0 to destroy.`, then `Apply complete! Resources: 3 added, 0 changed, 0 destroyed.`, curl prints the heading, and the last plan prints `No changes. Your infrastructure matches the configuration.` with `exit=0`.
4. Open `.terraform.lock.hcl` and find the `provider "registry.terraform.io/kreuzwerker/docker"` entry. Note the `version`, `constraints` and `hashes` lines.
5. Destroy and confirm nothing is left.
   ```bash
   terraform destroy
   docker ps -a --filter name=c13-lab02-web
   ```
6. Copy the file and repeat with OpenTofu.
   ```bash
   cp main.tf ../opentofu/main.tf
   cd ../opentofu
   tofu init && tofu apply
   curl -s localhost:8082
   tofu plan -detailed-exitcode; echo "exit=$?"
   tofu destroy
   ```
   Compare the two lock files: which registry address does each use?

## Validation

```bash
bash check.sh
```

For each installed tool the script runs init, `fmt -check`, validate, apply, a `curl` loop, a second plan (must exit 0) and destroy (no container may remain), and checks that the two `main.tf` files are identical. It prints `PASS ...` or `FAIL ...` and exits non-zero on any failure.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `Bind for 0.0.0.0:8082 failed: port is already allocated` | Another program or an earlier container uses 8082 | `docker rm -f c13-lab02-web`; or set `-var host_port=8083` and `HOST_PORT=8083` for `check.sh` |
| `Error: Inconsistent dependency lock file` | You changed a provider constraint after `init` | `terraform init -upgrade` |
| `Error: Unsupported Terraform Core version` | `required_version` does not match the binary | Compare `terraform version` with the constraint |
| curl prints `403 Forbidden` or the nginx default page | The bind mount is missing or empty | Check `depends_on = [local_file.index]` and that `site/index.html` exists |
| `Cannot connect to the Docker daemon` | Docker not running or no permission | Start Docker; add your user to the `docker` group and log in again |
| `terraform fmt -check` fails in `check.sh` | Misaligned `=` signs | Run `terraform fmt` |

## Cleanup

```bash
bash cleanup.sh
```

Destroys anything still applied with either tool, removes the container and deletes `~/c13-lab02`. The `nginx` image stays in Docker's cache (`docker image rm nginx:1.27-alpine` removes it).

## Stretch goals

- Run `terraform apply -var host_port=8090` and read the plan: is the container updated in place or replaced? Which line in the plan tells you?
- Add `required_providers` constraint `= 4.7.0`, run `init -upgrade`, then relax it again and observe the lock file.
- Rename the file `main.tf` to `main.tofu` in the OpenTofu folder and note what OpenTofu does when both files exist (lesson section 4.8).
