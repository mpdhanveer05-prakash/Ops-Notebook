terraform {
  required_version = ">= 1.6.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }
}

provider "docker" {}

locals {
  prefix = "c13-lab04-${var.environment}"

  labels = {
    project     = "brewbase"
    environment = var.environment
    lab         = "c13-lab04"
  }

  # One entry per container: "web-1", "web-2", ... Only the first replica publishes the host port.
  instances = merge([
    for name, s in var.services : {
      for i in range(s.replicas) : "${name}-${i + 1}" => {
        service = name
        image   = s.image
        env     = s.env
        port    = i == 0 ? s.port : null
      }
    }
  ]...)
}

resource "docker_network" "net" {
  name = "${local.prefix}-net"
}

resource "docker_image" "img" {
  for_each     = toset([for s in var.services : s.image])
  name         = each.value
  keep_locally = true
}

resource "docker_container" "svc" {
  for_each = local.instances
  name     = "${local.prefix}-${each.key}"
  image    = docker_image.img[each.value.image].image_id

  env = concat(
    [for k, v in merge(each.value.env, { ENVIRONMENT = var.environment }) : "${k}=${v}"],
    each.value.service == "db" ? ["POSTGRES_USER=brewbase", "POSTGRES_DB=brewbase", "POSTGRES_PASSWORD=${var.db_password}"] : []
  )

  networks_advanced {
    name = docker_network.net.name
  }

  dynamic "ports" {
    for_each = each.value.port == null ? [] : [each.value.port]
    content {
      internal = 80
      external = ports.value
    }
  }

  dynamic "labels" {
    for_each = merge(local.labels, { service = each.value.service })
    content {
      label = labels.key
      value = labels.value
    }
  }
}

resource "local_file" "env" {
  filename = "${path.module}/rendered/${var.environment}.env"
  content = templatefile("${path.module}/templates/orders.env.tftpl", {
    environment = var.environment
    db_host     = "${local.prefix}-db-1"
    cache_host  = "${local.prefix}-cache-1"
    services    = var.services
  })
}
