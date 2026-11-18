terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

provider "docker" {}

resource "docker_network" "net" {
  name = "c13-lab06-net"
}

resource "docker_volume" "data" {
  name = "c13-lab06-data"
}

resource "docker_image" "db" {
  name         = "postgres:17-alpine"
  keep_locally = true
}

resource "docker_container" "db" {
  name  = "c13-lab06-db"
  image = docker_image.db.image_id
  env   = ["POSTGRES_PASSWORD=lab-only-password"]

  networks_advanced {
    name = docker_network.net.name
  }

  volumes {
    volume_name    = docker_volume.data.name
    container_path = "/var/lib/postgresql/data"
  }
}
