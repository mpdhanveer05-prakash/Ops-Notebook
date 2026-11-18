# Reconciled code: every difference between code, state and the real estate has been decided and recorded.
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "app" {
  name = "c13-lab08-net"
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

# Rename: tell the tool that the old address and the new one are the same object.
moved {
  from = docker_container.app
  to   = docker_container.web
}

# The restart policy was changed to "always" by hand. Decision: revert, because the code is the source of truth,
# so the code states the policy explicitly and apply restores it.
resource "docker_container" "web" {
  name    = "c13-lab08-web"
  image   = docker_image.web.image_id
  restart = "no"

  networks_advanced {
    name = docker_network.app.name
  }
}

# The legacy network is now owned by another team: stop managing it but do not destroy it.
removed {
  from = docker_network.legacy

  lifecycle {
    destroy = false
  }
}

# The hand-made cache volume is adopted: an import block plus a matching resource block.
import {
  to = docker_volume.cache
  id = "c13-lab08-cache"
}

resource "docker_volume" "cache" {
  name = "c13-lab08-cache"
}
