# The count-based starting version (given). Removing a name from the middle of the list shifts every later index.
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

variable "names" {
  type    = list(string)
  default = ["db", "cache", "orders"]
}

locals {
  images = {
    db     = "postgres:17-alpine"
    cache  = "valkey/valkey:8-alpine"
    orders = "nginx:1.27-alpine"
  }
}

resource "docker_network" "net" {
  name = "c13-lab03-count-net"
}

resource "docker_image" "svc" {
  count        = length(var.names)
  name         = local.images[var.names[count.index]]
  keep_locally = true
}

resource "docker_container" "svc" {
  count = length(var.names)
  name  = "c13-lab03-c-${var.names[count.index]}"
  image = docker_image.svc[count.index].image_id
  env   = var.names[count.index] == "db" ? ["POSTGRES_PASSWORD=lab-only-password"] : []

  networks_advanced {
    name = docker_network.net.name
  }
}
