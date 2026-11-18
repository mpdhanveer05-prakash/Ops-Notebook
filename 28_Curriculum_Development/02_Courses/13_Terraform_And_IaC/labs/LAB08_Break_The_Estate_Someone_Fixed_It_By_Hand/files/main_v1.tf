# The estate as it was applied by the team (version 1 of the code).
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

# Created long ago for a service that another team now operates.
resource "docker_network" "legacy" {
  name = "c13-lab08-legacy"
}

resource "docker_image" "web" {
  name         = "nginx:1.27-alpine"
  keep_locally = true
}

resource "docker_container" "app" {
  name  = "c13-lab08-web"
  image = docker_image.web.image_id

  networks_advanced {
    name = docker_network.app.name
  }
}
