# Reference solution: the same stack with for_each over a map, so every instance is addressed by a stable key.
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

variable "services" {
  type        = map(string)
  description = "Service name to image reference."
  default = {
    db     = "postgres:17-alpine"
    cache  = "valkey/valkey:8-alpine"
    orders = "nginx:1.27-alpine"
  }
}

locals {
  db_env = ["POSTGRES_PASSWORD=lab-only-password"]
}

# A check block reports a problem without stopping the run (a warning, not an error).
check "db_present" {
  assert {
    condition     = contains(keys(var.services), "db")
    error_message = "The services map should contain a db entry."
  }
}

resource "docker_network" "net" {
  name = "c13-lab03-net"
}

resource "docker_volume" "db" {
  name = "c13-lab03-dbdata"
}

resource "docker_image" "svc" {
  for_each     = var.services
  name         = each.value
  keep_locally = true

  lifecycle {
    precondition {
      condition     = !endswith(each.value, ":latest")
      error_message = "Pin the image tag: ':latest' is not reproducible."
    }
  }
}

resource "docker_container" "svc" {
  for_each = var.services
  name     = "c13-lab03-${each.key}"
  image    = docker_image.svc[each.key].image_id
  env      = each.key == "db" ? local.db_env : []

  networks_advanced {
    name = docker_network.net.name
  }

  # dynamic blocks are taught in lesson C13-L04; here they attach the volume to db only and publish a port for orders only
  dynamic "volumes" {
    for_each = each.key == "db" ? [1] : []
    content {
      volume_name    = docker_volume.db.name
      container_path = "/var/lib/postgresql/data"
    }
  }

  dynamic "ports" {
    for_each = each.key == "orders" ? [1] : []
    content {
      internal = 80
      external = 8083
    }
  }
}

output "container_names" {
  value = [for c in docker_container.svc : c.name]
}
