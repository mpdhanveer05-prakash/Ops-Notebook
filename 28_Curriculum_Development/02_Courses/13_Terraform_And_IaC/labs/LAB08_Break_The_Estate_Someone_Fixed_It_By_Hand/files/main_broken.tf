# The code a teammate left behind (version 2). It disagrees with the state and with the real estate in several ways.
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

# "Tidy-up": the resource was renamed from app to web.
resource "docker_container" "web" {
  name  = "c13-lab08-web"
  image = docker_image.web.image_id

  networks_advanced {
    name = docker_network.app.name
  }
}

# The legacy network block was deleted from this file, because "we do not use it any more".
# A cache volume was created by hand on the host and is not in this file at all.
