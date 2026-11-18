# C13-LAB13 A golden image for the Brewbase worker

> Lesson: [C13-L13 Building machine images with Packer](../../lessons/L13_Building_Machine_Images_With_Packer.md) · Tier: `local-containers` · Cost: free · About 25 minutes · Status: draft, not yet run end to end

## Objective

Write a Packer HCL2 template that builds a Docker image for the Python worker with shell and optional Ansible provisioners, tag it with a version, run a smoke test, and consume it from Terraform. Optional stretch: the same template with a cloud builder. Success: Terraform runs the new image and the worker passes its health check.

## Environment and cost

Ubuntu 24.04 (VM, WSL2 or native) with Docker Engine. Packer 1.11+. Terraform 1.9+ or OpenTofu 1.9+. Ansible 10+ (optional, for the Ansible provisioner section). No cloud account needed for the core lab.

## Prerequisites

Sections 1 to 7 of C13-L13 and a basic familiarity with Dockerfile concepts (images, layers, tags).

## Tools and versions

```
packer version     # 1.11+
terraform version  # or: tofu version
docker version
```

## What you will start with

```
files/
  app/
    worker.py          Python worker script
    requirements.txt   pip dependencies
  skeleton/
    brewbase-worker.pkr.hcl   Packer template skeleton (you complete it)
    1.0.0.pkrvars.hcl          version and base image variables
```

## What you will build

```
~/c13-lab13/
  brewbase-worker.pkr.hcl   complete Packer template
  1.0.0.pkrvars.hcl          version: 1.0.0
  manifest.json              produced by packer build
  infra/
    main.tf                  Terraform configuration consuming the image
```

## Steps

1. Set up the lab.
   ```bash
   bash setup.sh
   cd ~/c13-lab13
   ```
2. Complete `brewbase-worker.pkr.hcl`: add the `packer` block (required_plugins), `source "docker" "worker"` block, and a `build` block with `file`, `shell` and `manifest` post-processor.
3. Validate and build.
   ```bash
   packer init .
   packer fmt .
   packer validate -var-file=1.0.0.pkrvars.hcl .
   packer build -var-file=1.0.0.pkrvars.hcl .
   ```
   Expected: `brewbase-worker:1.0.0` image in Docker and `manifest.json` written.
4. Write `infra/main.tf` to read `manifest.json` and run the worker container.
   ```bash
   cd infra && terraform init && terraform apply -auto-approve
   docker ps --filter name=c13-lab13-worker
   ```
5. Verify the worker health check passes.
   ```bash
   docker inspect c13-lab13-worker --format '{{.State.Health.Status}}'
   ```
   Expected: `healthy`.
6. Build version `1.1.0` with an updated `requirements.txt` (or a changed env variable). Verify the new image ID is different from `1.0.0`.

## Validation

```bash
bash check.sh
```

It verifies: `manifest.json` exists with a valid artifact ID, the Docker image is tagged `brewbase-worker:1.0.0`, the Terraform plan exits 0, and the worker container is healthy.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `packer init` fails | Plugin source or version wrong | Check `required_plugins` block; `source = "github.com/hashicorp/docker"` |
| `packer build` exits with `connection refused` | Docker daemon not running | Start Docker |
| `pip install` fails inside container | No internet access in the build context | Allow outbound internet or use a local PyPI mirror |
| `manifest.json` missing | `manifest` post-processor not declared | Add `post-processor "manifest" { output = "manifest.json" }` |
| Terraform fails with `manifest.json not found` | Packer not run before Terraform | Run `packer build` first |

## Cleanup

```bash
bash cleanup.sh
```

Destroys the Terraform-managed container, removes the built Docker images, and deletes the working directory.

## Stretch goals

- Add an Ansible provisioner between the `file` and final `shell` steps. Run the same Ansible role used in C14 against the image.
- Write a second `1.1.0.pkrvars.hcl` with a newer base image. Build it and verify Terraform plans a container replacement when you update the image reference.
- Add a `docker-tag` post-processor that also tags the image as `latest` and explain why you should not use `latest` in the Terraform reference.
