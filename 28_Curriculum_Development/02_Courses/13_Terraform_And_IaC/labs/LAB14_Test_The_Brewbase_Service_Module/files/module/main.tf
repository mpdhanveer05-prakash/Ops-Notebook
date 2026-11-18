locals {
  name = "brewbase-web-${var.environment}"
  labels = {
    "app"         = "brewbase"
    "environment" = var.environment
    "managed-by"  = "terraform"
  }
}

resource "docker_image" "web" {
  name         = var.image
  keep_locally = true
}

resource "docker_container" "web" {
  name  = local.name
  image = docker_image.web.image_id

  ports {
    internal = 80
    external = var.host_port
  }

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

check "port_is_not_privileged" {
  assert {
    condition     = docker_container.web.ports[0].external >= 1024
    error_message = "Published port is privileged."
  }
}
