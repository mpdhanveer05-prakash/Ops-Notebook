---
id: C13-L13
course: C13
module: C13-M4
title: Building machine images with Packer
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C13-L11, C12-L04]
environment: local-containers
cost: "Free. Packer with the Docker builder; no cloud accounts required for the core lab."
tools: ["Ubuntu 24.04 (VM, WSL2 or native)", "Docker Engine", "Packer 1.11+", "Ansible 10+ (optional, for provisioner section)", "Terraform 1.11+ or OpenTofu 1.9+"]
diagrams: []
labs: [C13-LAB13]
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Building machine images with Packer

## 1. Lesson introduction

A virtual machine or container that installs its software at boot time is slow, inconsistent, and fragile: a broken package mirror at 3 AM takes the deployment down. The alternative is **image baking**: build a fully configured, tested image once; deploy many identical instances from it. HashiCorp Packer is the standard open-source tool for this. It reads an HCL2 template, starts a temporary builder (a Docker container, an AWS EC2 instance, a QEMU VM), runs provisioners (shell scripts, Ansible playbooks), and saves the finished image.

This lesson teaches Packer's HCL2 template structure, the builders relevant to a local workflow (Docker) and to cloud workflows (amazon-ebs, azure-arm, googlecompute), how to combine Packer with Ansible, how to consume a baked image from Terraform, and how to version and retire images safely.

**The problem this lesson solves:** Brewbase's Python worker installs its dependencies at container start time. A new team member notices the container fails to start when PyPI is slow. Baking the dependencies into the image removes the runtime dependency on PyPI.

## 2. Prerequisites

- [C13-L11](L11_Provisioning_A_Cloud_Network_And_Compute.md): data sources for images (AMI data source is the cloud equivalent of a local image ID).
- C12-L04 (Dockerfile best practices): understanding what goes into a container image.

**Self-check:**

1. What is the difference between a VM image and a container image? (VM images include the OS kernel; container images share the host kernel.)
2. What does `packer validate` do? (Checks the template for syntax and configuration errors without building.)
3. What is Ansible's role in image building? (It runs tasks on the temporary builder to install software and configure the image.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write a Packer HCL2 template with `packer`, `source`, `build`, `variables` and `locals` blocks.
2. Build a golden image locally with the Docker builder and describe the equivalent cloud builders (amazon-ebs, azure-arm, googlecompute).
3. Combine Packer with shell and Ansible provisioners to bake a production-ready image.
4. Version, test and retire images in a golden-image pipeline and consume them from Terraform via data sources.

## 4. Conceptual explanation

### 4.1 Image baking vs boot-time configuration

| Approach | When software is installed | Speed | Consistency |
|---|---|---|---|
| Boot-time (cloud-init, user-data) | At every instance start | Slow (minutes) | Varies with mirror availability |
| Baked image (Packer) | Once, during image build | Fast (seconds) | Identical for all instances |
| Hybrid | Shared base baked; app layer at boot | Medium | Good |

For the Brewbase worker, baking `pip install -r requirements.txt` into the image means every container starts from a known-good dependency set.

### 4.2 Packer HCL2 template structure

```hcl
# versions.pkr.hcl
packer {
  required_version = ">= 1.11.0"
  required_plugins {
    docker = {
      version = ">= 1.0.0"
      source  = "github.com/hashicorp/docker"
    }
  }
}

# variables.pkr.hcl
variable "worker_version" {
  type    = string
  default = "1.0.0"
}

locals {
  image_tag = "brewbase-worker:${var.worker_version}"
}

# worker.pkr.hcl
source "docker" "worker" {
  image  = "python:3.12-slim"
  commit = true
  changes = [
    "LABEL version=${var.worker_version}",
    "WORKDIR /app",
    "CMD [\"python\", \"-m\", \"worker\"]"
  ]
}

build {
  name    = "brewbase-worker"
  sources = ["source.docker.worker"]

  provisioner "file" {
    source      = "app/"
    destination = "/app/"
  }

  provisioner "shell" {
    inline = [
      "pip install --no-cache-dir -r /app/requirements.txt",
      "python -m py_compile /app/worker.py"
    ]
  }

  post-processor "docker-tag" {
    repository = "brewbase-worker"
    tags       = [var.worker_version, "latest"]
  }

  post-processor "manifest" {
    output     = "manifest.json"
    strip_path = true
  }
}
```

### 4.3 Cloud builders

| Builder | Cloud | What it launches |
|---|---|---|
| `docker` | Local | Docker container |
| `amazon-ebs` | AWS | EC2 instance; saves AMI |
| `azure-arm` | Azure | Azure VM; saves Managed Image or Gallery image |
| `googlecompute` | GCP | Compute Engine VM; saves Custom Image |
| `qemu` | Local | QEMU VM; produces raw/qcow2/vmdk |

Cloud builders require cloud credentials and incur compute costs during the build.

### 4.4 Provisioners

| Provisioner | Use case |
|---|---|
| `shell` | Inline commands or a script file |
| `file` | Upload files or directories |
| `ansible` | Run an Ansible playbook against the temporary builder |
| `ansible-local` | Copy the playbook to the builder and run it there |
| `shell-local` | Run a command on the **machine running Packer** (not the builder) |

### 4.5 Post-processors

| Post-processor | Effect |
|---|---|
| `docker-tag` | Tags the committed image |
| `docker-push` | Pushes to a registry |
| `manifest` | Writes build metadata to a JSON file |
| `checksum` | Computes a checksum of the artifact |

### 4.6 HCP Packer registry

HCP Packer (HashiCorp Cloud Platform) tracks image lineage: which images were built from which template version, which Terraform workspaces use them, and which images are revoked. It is an optional paid service; this course uses local metadata files instead.

### Key terms

| Term | Meaning |
|---|---|
| Image baking | Building a fully configured image before deployment, rather than at boot time |
| Builder | The Packer component that starts the temporary environment and saves the image |
| Provisioner | Code that runs inside the temporary environment to configure the image |
| Post-processor | Code that runs after the build to tag, push, or record the artifact |
| Golden image | A versioned, tested, approved image used as the deployment unit |
| `packer init` | Downloads the required plugins declared in `required_plugins` |
| Manifest | A JSON file written by the `manifest` post-processor recording the artifact ID and metadata |

## 5. Architecture and working principles

```mermaid
%% C13-D10
sequenceDiagram
    participant Dev as Developer / CI
    participant Packer as Packer
    participant Builder as Temporary container (Docker)
    participant Registry as Local Docker / ECR / ACR

    Dev->>Packer: packer build -var-file=1.0.0.pkrvars.hcl .
    Packer->>Builder: Start python:3.12-slim container
    Packer->>Builder: file: upload app/
    Packer->>Builder: shell: pip install -r requirements.txt
    Packer->>Builder: shell: python -m py_compile worker.py
    Packer->>Builder: Commit container as image
    Packer->>Registry: docker-tag: brewbase-worker:1.0.0, latest
    Packer->>Dev: manifest.json { artifact_id: brewbase-worker:1.0.0 }

    Note over Dev,Registry: Terraform reads manifest.json or a data source to get image ID
```

## 6. Real-world engineering examples

**E-commerce platform:** a CI pipeline runs `packer build` on every merge to `main` in the worker repository. The resulting AMI ID is written to a JSON file published to S3. A Terraform data source reads that file to find the latest approved AMI for each service.

**Financial services firm:** a golden-image pipeline produces quarterly base images with all security patches applied. Application teams layer their software on top with a second Packer template that uses the golden base. When a CVE requires an emergency patch, only the base template is rebuilt; all application images inherit the fix on their next build.

**SaaS startup using containers:** the team bakes production images in CI and tags them with the Git commit SHA and semantic version. The `latest` tag is only applied to images that passed integration tests. Terraform reads the `manifest.json` artifact to pass the exact image tag to the Helm release.

## 7. Technical demonstration

### 7.1 Install and initialize Packer

```bash
# Install Packer (Ubuntu)
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install packer

packer version
# Packer v1.11.x

# Initialize plugins
packer init .
```

### 7.2 Build the worker image

```bash
# Validate before building
packer fmt -check .
packer validate -var="worker_version=1.0.0" .

# Build
packer build -var="worker_version=1.0.0" .
```

Expected output:
```
==> brewbase-worker.docker.worker: Starting docker pull for python:3.12-slim
==> brewbase-worker.docker.worker: Running provisioner: file
==> brewbase-worker.docker.worker: Running provisioner: shell (inline commands)
==> brewbase-worker.docker.worker: docker-tag: Tagging image brewbase-worker:1.0.0
==> brewbase-worker.docker.worker: docker-tag: Tagging image brewbase-worker:latest
Build 'brewbase-worker.docker.worker' finished after 45 seconds.
==> Builds finished. The artifacts of successful builds are:
--> brewbase-worker.docker.worker: Imported Docker image: sha256:abc123...
```

```bash
# Verify
docker images | grep brewbase-worker
# brewbase-worker   1.0.0   sha256:abc123   About a minute ago   180MB
# brewbase-worker   latest  sha256:abc123   About a minute ago   180MB
```

### 7.3 Add an Ansible provisioner

```hcl
# Replace the shell provisioner with:
provisioner "ansible" {
  playbook_file = "playbooks/worker-harden.yml"
  extra_arguments = ["--extra-vars", "worker_version=${var.worker_version}"]
}
```

```yaml
# playbooks/worker-harden.yml
---
- hosts: default
  become: true
  tasks:
    - name: Remove setuid/setgid binaries
      shell: find / -perm /6000 -type f -exec chmod a-s {} \; 2>/dev/null || true
    - name: Install pip dependencies
      pip:
        requirements: /app/requirements.txt
        extra_args: --no-cache-dir
```

### 7.4 Consume the image from Terraform

```hcl
# After the Packer build, manifest.json contains:
# { "builds": [{ "artifact_id": "brewbase-worker:1.0.0", ... }] }

locals {
  worker_image = jsondecode(file("${path.module}/../packer/manifest.json")).builds[0].artifact_id
}

resource "docker_container" "worker" {
  name  = "brewbase-worker"
  image = local.worker_image   # "brewbase-worker:1.0.0"
}
```

## 8. Hands-on lab

**Lab C13-LAB13:** "A golden image for the Brewbase worker"

Write a Packer template that builds a hardened Ubuntu-based image for the Python worker with a shell and an Ansible provisioner, tag it with a semantic version, run a smoke test against the resulting container, and consume the image ID from Terraform.

Follow the instructions in [labs/LAB13_Golden_Image_Brewbase_Worker/README.md](../labs/LAB13_Golden_Image_Brewbase_Worker/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Error: Failed to initialize plugins` | `packer init` not run after adding a plugin | Run `packer init .` in the template directory |
| `Error: Docker not found or not running` | Docker daemon is not running | Start Docker with `sudo systemctl start docker` |
| Build succeeds but `docker images` shows nothing | Missing `commit = true` on the Docker source | Add `commit = true` to the `source "docker"` block |
| `packer validate` passes but build fails at provisioner | Script has a bug only visible at runtime | Test the script manually in a container first |
| `Error: could not find playbook file` | Packer is run from the wrong directory | Always run `packer build` from the directory containing the template |
| Image size unexpectedly large | Apt/pip cache not cleaned after install | Add `apt-get clean && rm -rf /var/lib/apt/lists/*` after package installs |
| `manifest.json` missing after build | `manifest` post-processor not configured | Add a `post-processor "manifest" {}` block |
| Old image still used by Terraform | `manifest.json` not updated after rebuild | Packer overwrites `manifest.json`; ensure Terraform re-reads it (`terraform init` or `terraform plan`) |

## 10. Best practices

1. **Always version images with semantic versioning.** A `latest` tag is not a version; it hides what is deployed.
2. **Run `packer validate` and `packer fmt` in CI before building.** Catch template errors before spending build time.
3. **Clean package caches in the same `RUN`/shell layer.** Docker caches intermediate layers; cleaning in a separate step does not reduce image size.
4. **Write a smoke test after every build.** Start the image and assert that the application starts; a build that cannot start is not golden.
5. **Keep base images and application images separate.** Rebuild the base on a schedule (security patches); rebuild the application image on every commit.
6. **Record the manifest artifact in your CI system.** Attach `manifest.json` as a CI artefact so you can trace which build produced which image.
7. **Revoke deprecated images.** Tag old images with a `deprecated` label and remove them from the data source or manifest after a rotation window.
8. **Be aware of Packer's BSL licence.** Packer 1.9+ is under the Business Source Licence. OpenTofu does not ship an alternative; consider community forks like `pkr` only after evaluating compliance requirements.

## 11. Knowledge check

1. What is the main advantage of image baking over boot-time configuration?
   - a) It is cheaper on cloud providers
   - b) It produces identical instances that start faster and do not depend on external package mirrors ✓
   - c) It supports more provisioners
   - d) It is required by all cloud providers

2. Which Packer block defines the temporary environment that runs provisioners?
   - a) `build`
   - b) `source` ✓
   - c) `provisioner`
   - d) `packer`

3. What does `commit = true` do in a Docker source block?
   - a) Pushes the image to a registry
   - b) Saves the running container as a Docker image ✓
   - c) Tags the image with `latest`
   - d) Deletes the temporary container after the build

4. Which post-processor writes a JSON file recording the artifact ID and build metadata?
   - a) `docker-tag`
   - b) `manifest` ✓
   - c) `checksum`
   - d) `shell-local`

5. How does Terraform consume the image ID produced by Packer in the local workflow shown in this lesson?
   - a) Via a Terraform data source querying the Docker API
   - b) Via `jsondecode(file(...))` reading the manifest.json produced by the manifest post-processor ✓
   - c) Via a hardcoded image tag in the resource block
   - d) Via an HCP Packer data source

6. You run `packer build` and the Docker builder exits with `Error: container exited with non-zero status`. What do you check?
   - a) The Packer version
   - b) The shell provisioner commands — one of them returned a non-zero exit code ✓
   - c) The Docker registry credentials
   - d) The `commit` flag

7. What is the equivalent of Packer's `amazon-ebs` builder for Azure?
   - a) `azure-vm`
   - b) `azure-arm` ✓
   - c) `azure-compute`
   - d) `azure-image`

## 12. Practical assignment

1. Write a Packer template that uses the Docker builder to bake a Python 3.12-slim base image for the Brewbase worker.
2. Add a `shell` provisioner that installs `flask`, `pika` and `psycopg2-binary` via pip, and a `file` provisioner that copies a stub `worker.py`.
3. Add a `docker-tag` post-processor tagging the image `brewbase-worker:1.0.0` and a `manifest` post-processor.
4. Write a smoke-test script that starts the built image and asserts `python -c "import flask, pika, psycopg2"` exits 0.
5. Add a Terraform `docker_container` resource that reads the image tag from `manifest.json` using `jsondecode`.

## 13. Lesson summary

Packer bakes machine images by running provisioners (shell, Ansible, file) inside a temporary builder and saving the result. HCL2 templates use `packer`, `source`, `build`, `variables` and `locals` blocks. The Docker builder works locally without cloud credentials; `amazon-ebs`, `azure-arm` and `googlecompute` produce cloud-native images. The `manifest` post-processor records the artifact ID so Terraform can consume it. Golden images must be versioned, smoke-tested and retired on a schedule. Packer is under the Business Source Licence from version 1.9 onwards.

## 14. Further learning

- Packer documentation: [HCL2 templates](https://developer.hashicorp.com/packer/docs/templates/hcl_templates)
- Packer documentation: [Docker builder](https://developer.hashicorp.com/packer/integrations/hashicorp/docker/latest/components/builder/docker)
- HashiCorp blog: [Immutable infrastructure with Packer and Terraform](https://www.hashicorp.com/resources/packer-and-terraform-immutable-infrastructure)
- Ansible documentation: [Using Ansible with Packer](https://docs.ansible.com/ansible/latest/collections/community/general/index.html)
- Next lesson: [L14 - Testing infrastructure code](L14_Testing_Infrastructure_Code.md)
