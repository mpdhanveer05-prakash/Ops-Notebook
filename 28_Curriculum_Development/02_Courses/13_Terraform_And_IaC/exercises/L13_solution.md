# C13-L13 Building machine images with Packer: reference solution and marking notes

The reference code is in `labs/LAB13_A_Golden_Image_For_The_Brewbase_Worker/`; `solution.sh` builds and applies. This solution covers the broader practical assignment.

## Packer template (brewbase-worker.pkr.hcl)

```hcl
packer {
  required_plugins {
    docker = {
      source  = "github.com/hashicorp/docker"
      version = "~> 1"
    }
  }
}

variable "version"    { type = string }
variable "base_image" { type = string; default = "python:3.12-slim" }

source "docker" "worker" {
  image  = var.base_image
  commit = true
  changes = [
    "LABEL version=${var.version}",
    "WORKDIR /app",
    "CMD [\"python\", \"worker.py\"]"
  ]
}

build {
  name    = "brewbase-worker"
  sources = ["source.docker.worker"]

  provisioner "file" {
    source      = "app/"
    destination = "/app"
  }

  provisioner "shell" {
    inline = [
      "pip install --no-cache-dir -r /app/requirements.txt",
      "python -m py_compile /app/worker.py",
      "echo 'smoke test passed'"
    ]
  }

  post-processor "docker-tag" {
    repository = "brewbase-worker"
    tags       = [var.version, "latest"]
  }

  post-processor "manifest" {
    output = "manifest.json"
    strip_path = true
  }
}
```

## 1.0.0.pkrvars.hcl

```hcl
version    = "1.0.0"
base_image = "python:3.12-slim"
```

## Terraform consumption

```hcl
locals {
  worker_image = jsondecode(file("${path.module}/manifest.json")).builds[0].artifact_id
}

resource "docker_container" "worker" {
  image = local.worker_image
  name  = "c13-lab13-worker"
  ...
}
```

## Pipeline sequence

```
packer fmt . && packer validate -var-file=1.0.0.pkrvars.hcl .
packer build -var-file=1.0.0.pkrvars.hcl .
terraform init && terraform apply -auto-approve
```

## Marking notes

| Criterion | Evidence |
|---|---|
| Template has file, shell, docker-tag in order | Provisioner list in template |
| Smoke test passes | Shell provisioner ends with py_compile |
| `manifest.json` written | File exists after build |
| Terraform reads manifest | `local.worker_image` or `jsondecode(file(...))` in configuration |
| Container starts and passes health check | `docker ps` shows container running |
| Version pinned (not `:latest`) | Tag argument uses `var.version`, not `"latest"` only |

Common errors: running provisioners in wrong order (shell before file); forgetting `packer init` before first build; Terraform `apply` before `packer build` (manifest absent); using `:latest` tag only and losing reproducibility.
