locals {
  labels = merge(var.labels, { managed-by = "brewbase-service" })
}

resource "docker_image" "this" {
  name         = var.image
  keep_locally = true
}

resource "docker_container" "this" {
  name   = var.name
  image  = docker_image.this.image_id
  env    = var.env
  memory = var.memory_mb

  networks_advanced {
    name = var.network
  }

  dynamic "ports" {
    for_each = var.port == null ? [] : [var.port]
    content {
      internal = 80
      external = ports.value
    }
  }

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }

  dynamic "healthcheck" {
    for_each = var.health_test == null ? [] : [var.health_test]
    content {
      test     = healthcheck.value
      interval = "5s"
      timeout  = "3s"
      retries  = 3
    }
  }
}
